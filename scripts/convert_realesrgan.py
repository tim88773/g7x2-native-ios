#!/usr/bin/env python3
"""
Real-ESRGAN (realesr-general-x4v3) Official Weights -> Core ML (.mlpackage) & ONNX (.onnx) Converter

Downloads official lightweight SRVGGNetCompact weights from xinntao/Real-ESRGAN:
  https://github.com/xinntao/Real-ESRGAN/releases/tag/v0.2.5.0

Supports official Deep Network Interpolation (DNI) blending between:
  - realesr-general-x4v3.pth     (sharp restoration)
  - realesr-general-wdn-x4v3.pth (denoising restoration)

Usage:
  python3 scripts/convert_realesrgan.py --format coreml --coreml-output Sources/Resources/RealESRGAN_x4v3.mlpackage
  python3 scripts/convert_realesrgan.py --format onnx   --onnx-output web/models/realesr-general-x4v3.onnx
"""

import argparse
import shutil
import sys
import urllib.request
from pathlib import Path

import torch
import torch.nn as nn
import torch.nn.functional as F

OFFICIAL_X4V3_URL = (
    "https://github.com/xinntao/Real-ESRGAN/releases/download/v0.2.5.0/realesr-general-x4v3.pth"
)
OFFICIAL_WDN_URL = (
    "https://github.com/xinntao/Real-ESRGAN/releases/download/v0.2.5.0/realesr-general-wdn-x4v3.pth"
)


class SRVGGNetCompact(nn.Module):
    """Exact SRVGGNetCompact architecture from xinntao/Real-ESRGAN (realesrgan/archs/srvgg_arch.py)."""

    def __init__(
        self,
        num_in_ch: int = 3,
        num_out_ch: int = 3,
        num_feat: int = 64,
        num_conv: int = 32,
        upscale: int = 4,
        act_type: str = "prelu",
    ):
        super().__init__()
        self.num_in_ch = num_in_ch
        self.num_out_ch = num_out_ch
        self.num_feat = num_feat
        self.num_conv = num_conv
        self.upscale = upscale
        self.act_type = act_type

        self.body = nn.ModuleList()
        self.body.append(nn.Conv2d(num_in_ch, num_feat, 3, 1, 1))
        self.body.append(self._make_act(act_type, num_feat))

        for _ in range(num_conv):
            self.body.append(nn.Conv2d(num_feat, num_feat, 3, 1, 1))
            self.body.append(self._make_act(act_type, num_feat))

        self.body.append(nn.Conv2d(num_feat, num_out_ch * upscale * upscale, 3, 1, 1))
        self.upsampler = nn.PixelShuffle(upscale)

    @staticmethod
    def _make_act(act_type: str, num_feat: int) -> nn.Module:
        if act_type == "relu":
            return nn.ReLU(inplace=True)
        if act_type == "prelu":
            return nn.PReLU(num_parameters=num_feat)
        if act_type == "leakyrelu":
            return nn.LeakyReLU(negative_slope=0.1, inplace=True)
        raise ValueError(f"Unsupported activation type: {act_type}")

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        out = x
        for layer in self.body:
            out = layer(out)
        out = self.upsampler(out)
        base = F.interpolate(x, scale_factor=self.upscale, mode="nearest")
        out = out + base
        return out


class ClampedSRWrapper(nn.Module):
    """Wraps SRVGGNetCompact with [0, 1] clamping and optional 255x scaling for Core ML ImageType output."""

    def __init__(self, core: nn.Module, output_scale: float = 1.0):
        super().__init__()
        self.core = core
        self.output_scale = output_scale

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        out = self.core(x)
        out = torch.clamp(out, 0.0, 1.0)
        if self.output_scale != 1.0:
            out = out * self.output_scale
        return out


def download_file(url: str, dest: Path) -> Path:
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.exists() and dest.stat().st_size > 1_000_000:
        print(f"[cache] Using existing weights: {dest}")
        return dest
    print(f"[download] Fetching {url} -> {dest}")
    req = urllib.request.Request(url, headers={"User-Agent": "FlashCam-G7-Builder/2.0"})
    with urllib.request.urlopen(req, timeout=120) as resp, open(dest, "wb") as f:
        while True:
            chunk = resp.read(1024 * 256)
            if not chunk:
                break
            f.write(chunk)
    print(f"[download] Done ({dest.stat().st_size / (1024 * 1024):.2f} MB)")
    return dest


def extract_state_dict(ckpt: dict) -> dict:
    if isinstance(ckpt, dict):
        if "params_ema" in ckpt:
            return ckpt["params_ema"]
        if "params" in ckpt:
            return ckpt["params"]
    return ckpt


def load_realesrgan_model(cache_dir: Path, denoise_strength: float) -> SRVGGNetCompact:
    x4v3_path = download_file(OFFICIAL_X4V3_URL, cache_dir / "realesr-general-x4v3.pth")
    sd_main = extract_state_dict(torch.load(x4v3_path, map_location="cpu", weights_only=True))

    if 0.0 < denoise_strength < 1.0:
        wdn_path = download_file(OFFICIAL_WDN_URL, cache_dir / "realesr-general-wdn-x4v3.pth")
        sd_wdn = extract_state_dict(torch.load(wdn_path, map_location="cpu", weights_only=True))
        w_wdn = denoise_strength
        w_main = 1.0 - denoise_strength
        state_dict = {k: w_main * sd_main[k] + w_wdn * sd_wdn[k] for k in sd_main.keys()}
        print(f"[dni] Blended {w_main:.2f} x4v3 + {w_wdn:.2f} wdn-x4v3")
    elif denoise_strength >= 1.0:
        wdn_path = download_file(OFFICIAL_WDN_URL, cache_dir / "realesr-general-wdn-x4v3.pth")
        state_dict = extract_state_dict(torch.load(wdn_path, map_location="cpu", weights_only=True))
        print("[dni] Using 100% wdn-x4v3")
    else:
        state_dict = sd_main
        print("[dni] Using 100% x4v3")

    model = SRVGGNetCompact(
        num_in_ch=3,
        num_out_ch=3,
        num_feat=64,
        num_conv=32,
        upscale=4,
        act_type="prelu",
    )
    model.load_state_dict(state_dict, strict=True)
    model.eval()
    return model


def export_coreml(model: SRVGGNetCompact, output_path: Path, tile_size: int) -> None:
    import coremltools as ct

    wrapped = ClampedSRWrapper(model, output_scale=255.0).eval()
    example = torch.rand(1, 3, tile_size, tile_size)
    with torch.no_grad():
        traced = torch.jit.trace(wrapped, example)

    mlmodel = ct.convert(
        traced,
        convert_to="mlprogram",
        inputs=[
            ct.ImageType(
                name="input",
                shape=(1, 3, tile_size, tile_size),
                scale=1.0 / 255.0,
                bias=[0.0, 0.0, 0.0],
                color_layout=ct.colorlayout.RGB,
            )
        ],
        outputs=[
            ct.ImageType(
                name="output",
                color_layout=ct.colorlayout.RGB,
            )
        ],
        compute_precision=ct.precision.FLOAT16,
        compute_units=ct.ComputeUnit.ALL,
        minimum_deployment_target=ct.target.iOS16,
    )

    mlmodel.author = "xinntao/Real-ESRGAN (packaged for FlashCam G7)"
    mlmodel.license = "BSD-3-Clause"
    mlmodel.short_description = (
        f"Real-ESRGAN realesr-general-x4v3 (SRVGGNetCompact 4x super-resolution, {tile_size}x{tile_size} tile)"
    )

    output_path.parent.mkdir(parents=True, exist_ok=True)
    if output_path.exists():
        shutil.rmtree(output_path)
    mlmodel.save(str(output_path))
    print(f"[coreml] Saved {output_path}")


def export_onnx(model: SRVGGNetCompact, output_path: Path, tile_size: int, fp16: bool) -> None:
    import onnx

    wrapped = ClampedSRWrapper(model, output_scale=1.0).eval()
    example = torch.rand(1, 3, tile_size, tile_size)
    output_path.parent.mkdir(parents=True, exist_ok=True)

    export_kwargs = dict(
        export_params=True,
        opset_version=17,
        do_constant_folding=True,
        input_names=["input"],
        output_names=["output"],
    )
    # PyTorch 2.5+ defaults to dynamo exporter unless dynamo=False is passed
    try:
        torch.onnx.export(wrapped, example, str(output_path), dynamo=False, **export_kwargs)
    except TypeError:
        torch.onnx.export(wrapped, example, str(output_path), **export_kwargs)

    onnx_model = onnx.load(str(output_path))
    onnx.checker.check_model(onnx_model)

    if fp16:
        try:
            from onnxconverter_common import float16

            onnx_fp16 = float16.convert_float_to_float16(onnx_model, keep_io_types=True)
            onnx.save(onnx_fp16, str(output_path))
            print("[onnx] Converted internal weights to FP16 (kept FP32 I/O)")
        except ImportError:
            print("[onnx] onnxconverter-common not installed; keeping FP32 ONNX (~4.7 MB)")

    size_mb = output_path.stat().st_size / (1024 * 1024)
    print(f"[onnx] Saved {output_path} ({size_mb:.2f} MB)")


def main() -> int:
    parser = argparse.ArgumentParser(description="Convert official Real-ESRGAN realesr-general-x4v3 weights.")
    parser.add_argument("--format", choices=["coreml", "onnx", "both"], required=True)
    parser.add_argument("--tile-size", type=int, default=128, help="Square input tile size (default: 128 -> 512 out)")
    parser.add_argument(
        "--denoise",
        type=float,
        default=0.35,
        help="Portrait-friendly DNI denoise blend 0.0 (sharpest) .. 1.0 (strongest denoise)",
    )
    parser.add_argument("--coreml-output", type=Path, default=Path("Sources/Resources/RealESRGAN_x4v3.mlpackage"))
    parser.add_argument("--onnx-output", type=Path, default=Path("web/models/realesr-general-x4v3.onnx"))
    parser.add_argument("--cache-dir", type=Path, default=Path(".cache/realesrgan"))
    parser.add_argument("--fp16-onnx", action="store_true", help="Quantize ONNX internal weights to FP16")
    args = parser.parse_args()

    model = load_realesrgan_model(args.cache_dir, args.denoise)

    if args.format in ("coreml", "both"):
        export_coreml(model, args.coreml_output, args.tile_size)
    if args.format in ("onnx", "both"):
        export_onnx(model, args.onnx_output, args.tile_size, args.fp16_onnx)

    return 0


if __name__ == "__main__":
    sys.exit(main())
