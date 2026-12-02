/**
 * FlashCam G7 Web Filter & Beauty Engine
 * 完整對應原生 iOS FilterEngine.swift 6 組林襄／G7x2 預設配方、
 * 邊緣保護分層人像美肌、高光奶油柔光、清晰銳化與復古 CCD 日期戳記。
 */

export const BUILTIN_PRESETS = [
  {
    id: 'linxiangFull',
    name: '林襄完整版',
    params: {
      intensity: 0.30,
      effectiveScale: 1.95,
      exposure: 0.24,
      shadowLift: 0.42,
      highlightProtect: 0.82,
      coolTemp: 5950,
      pinkTint: 16,
      contrast: 1.05,
      saturation: 0.94,
      bloom: 0.16,
      sharpen: 0.30,
      skinSmooth: 0.32,
    },
  },
  {
    id: 'linxiang20',
    name: '林襄 20%',
    params: {
      intensity: 0.20,
      effectiveScale: 2.15,
      exposure: 0.20,
      shadowLift: 0.36,
      highlightProtect: 0.84,
      coolTemp: 6050,
      pinkTint: 14,
      contrast: 1.03,
      saturation: 0.95,
      bloom: 0.14,
      sharpen: 0.15,
      skinSmooth: 0.25,
    },
  },
  {
    id: 'g12',
    name: '閃光 G12',
    params: {
      intensity: 0.50,
      effectiveScale: 1.50,
      exposure: 0.30,
      shadowLift: 0.48,
      highlightProtect: 0.86,
      coolTemp: 5800,
      pinkTint: 11,
      contrast: 1.04,
      saturation: 0.92,
      bloom: 0.22,
      sharpen: 0.20,
      skinSmooth: 0.28,
    },
  },
  {
    id: 'classic',
    name: '冷白 F2',
    params: {
      intensity: 0.85,
      effectiveScale: 1.0,
      exposure: 0.18,
      shadowLift: 0.22,
      highlightProtect: 0.90,
      coolTemp: 6150,
      pinkTint: 15,
      contrast: 0.96,
      saturation: 0.93,
      bloom: 0.18,
      sharpen: 0.12,
      skinSmooth: 0.22,
    },
  },
  {
    id: 'pink',
    name: '粉嫩 P1',
    params: {
      intensity: 0.90,
      effectiveScale: 1.0,
      exposure: 0.22,
      shadowLift: 0.26,
      highlightProtect: 0.88,
      coolTemp: 6250,
      pinkTint: 24,
      contrast: 0.95,
      saturation: 0.96,
      bloom: 0.22,
      sharpen: 0.10,
      skinSmooth: 0.30,
    },
  },
  {
    id: 'original',
    name: '原圖',
    params: {
      intensity: 0.0,
      effectiveScale: 1.0,
      exposure: 0.0,
      shadowLift: 0.0,
      highlightProtect: 1.0,
      coolTemp: 6500,
      pinkTint: 0,
      contrast: 1.0,
      saturation: 1.0,
      bloom: 0.0,
      sharpen: 0.0,
      skinSmooth: 0.0,
    },
  },
];

const CUSTOM_STORAGE_KEY = 'flashcam_g7_custom_presets_v1';

export class CustomPresetManager {
  constructor() {
    this.presets = this.load();
  }

  load() {
    try {
      const raw = localStorage.getItem(CUSTOM_STORAGE_KEY);
      if (!raw) return [];
      const parsed = JSON.parse(raw);
      return Array.isArray(parsed) ? parsed : [];
    } catch {
      return [];
    }
  }

  save(name, params) {
    const trimmed = (name || '').trim();
    const entry = {
      id: `custom_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`,
      name: trimmed || `我的配方 ${this.presets.length + 1}`,
      params: { ...params },
      isCustom: true,
    };
    this.presets.unshift(entry);
    this.persist();
    return entry;
  }

  remove(id) {
    this.presets = this.presets.filter((p) => p.id !== id);
    this.persist();
  }

  persist() {
    try {
      localStorage.setItem(CUSTOM_STORAGE_KEY, JSON.stringify(this.presets));
    } catch {
      // Ignore storage quota errors
    }
  }
}

export function formatCCDDate(date = new Date()) {
  const yy = String(date.getFullYear()).slice(-2);
  const mm = String(date.getMonth() + 1).padStart(2, '0');
  const dd = String(date.getDate()).padStart(2, '0');
  return `'${yy}  ${mm}  ${dd}`;
}

/**
 * 即時取景快速 GPU 預覽渲染（維持手機 30fps 流暢度）
 */
export function renderLivePreviewFrame(ctx, video, width, height, options) {
  const {
    params,
    evBias = 0,
    bypass = false,
    mirror = false,
    zoom = 1.0,
  } = options;

  const vw = video.videoWidth;
  const vh = video.videoHeight;
  if (!vw || !vh) return;

  // 計算置中裁切與變焦區域
  const targetRatio = width / height;
  const videoRatio = vw / vh;
  let srcW = vw;
  let srcH = vh;
  if (videoRatio > targetRatio) {
    srcW = vh * targetRatio;
  } else {
    srcH = vw / targetRatio;
  }

  srcW /= zoom;
  srcH /= zoom;
  const srcX = (vw - srcW) * 0.5;
  const srcY = (vh - srcH) * 0.5;

  const eff = bypass ? 0 : Math.min(1, Math.max(0, params.intensity * params.effectiveScale));
  const totalExposure = (bypass ? 0 : params.exposure * eff) + evBias * 0.22;
  const brightness = Math.max(0.55, Math.min(1.65, Math.pow(2, totalExposure * 0.65)));
  const contrast = 1 + (bypass ? 0 : (params.contrast - 1) * eff);
  const saturate = 1 + (bypass ? 0 : (params.saturation - 1) * eff);

  ctx.save();
  if (mirror) {
    ctx.translate(width, 0);
    ctx.scale(-1, 1);
  }

  ctx.filter = `brightness(${brightness.toFixed(3)}) contrast(${contrast.toFixed(3)}) saturate(${saturate.toFixed(3)})`;
  ctx.drawImage(video, srcX, srcY, srcW, srcH, 0, 0, width, height);
  ctx.filter = 'none';

  if (!bypass && eff > 0.01) {
    // 透亮美肌 + 奶油柔光柔和疊加（使用極輕量 screen / soft-light 模擬即時預覽）
    const softAmount = Math.min(0.32, params.bloom * eff * 0.85 + params.skinSmooth * 0.14);
    if (softAmount > 0.02) {
      ctx.save();
      ctx.globalCompositeOperation = 'screen';
      ctx.globalAlpha = softAmount;
      ctx.filter = 'blur(7px) brightness(1.06)';
      ctx.drawImage(video, srcX, srcY, srcW, srcH, 0, 0, width, height);
      ctx.restore();
    }

    // 去黃冷白 + 粉嫩洋紅微調層
    const coolRatio = Math.max(0, (6500 - params.coolTemp) / 1200) * eff;
    const pinkRatio = Math.max(0, params.pinkTint / 35) * eff;
    if (coolRatio > 0.01 || pinkRatio > 0.01) {
      ctx.save();
      ctx.globalCompositeOperation = 'soft-light';
      ctx.globalAlpha = Math.min(0.38, 0.14 + (coolRatio + pinkRatio) * 0.16);
      const r = Math.round(230 + pinkRatio * 25 - coolRatio * 18);
      const g = Math.round(226 - pinkRatio * 12);
      const b = Math.round(240 + coolRatio * 15 + pinkRatio * 10);
      ctx.fillStyle = `rgb(${r}, ${g}, ${b})`;
      ctx.fillRect(0, 0, width, height);
      ctx.restore();
    }
  }

  ctx.restore();
}

/**
 * 靜態照片完整高精度濾鏡與分層美肌管線（用於拍照直出與 AI 修復工作坊）
 */
export function applyHighResFilterPipeline(sourceCanvas, params, options = {}) {
  const { evBias = 0, dateStamp = false } = options;
  const w = sourceCanvas.width;
  const h = sourceCanvas.height;

  const outCanvas = document.createElement('canvas');
  outCanvas.width = w;
  outCanvas.height = h;
  const ctx = outCanvas.getContext('2d', { willReadFrequently: true });
  ctx.drawImage(sourceCanvas, 0, 0);

  const eff = Math.min(1, Math.max(0, params.intensity * params.effectiveScale));
  const needProcess = eff > 0.001 || params.skinSmooth > 0.01 || params.sharpen > 0.005 || Math.abs(evBias) > 0.01;

  if (needProcess) {
    const origData = ctx.getImageData(0, 0, w, h);

    // 1. 建立低頻柔膚層（供邊緣保護美肌與奶油柔光使用）
    let blurData = null;
    if (params.skinSmooth > 0.01 || params.bloom > 0.01) {
      const blurCanvas = document.createElement('canvas');
      blurCanvas.width = w;
      blurCanvas.height = h;
      const bCtx = blurCanvas.getContext('2d', { willReadFrequently: true });
      const radius = Math.max(2, Math.round(Math.min(w, h) * 0.0055));
      bCtx.filter = `blur(${radius}px)`;
      bCtx.drawImage(sourceCanvas, 0, 0);
      blurData = bCtx.getImageData(0, 0, w, h).data;
    }

    const src = origData.data;
    const work = new Uint8ClampedArray(src.length);

    // 預先計算色彩參數
    const expGain = Math.pow(2, params.exposure + evBias * 0.35);
    const shadowAmt = params.shadowLift;
    const hlProtect = params.highlightProtect;
    const coolDelta = (6500 - params.coolTemp) / 6500; // 正值代表偏冷白
    const pinkDelta = params.pinkTint / 100;
    const rWB = 1.0 - coolDelta * 0.24 + pinkDelta * 0.16;
    const gWB = 1.0 - pinkDelta * 0.10;
    const bWB = 1.0 + coolDelta * 0.34 + pinkDelta * 0.08;

    const contrast = params.contrast;
    const sat = params.saturation;
    const skinStrength = Math.min(0.85, params.skinSmooth * 0.78);
    const bloomStrength = params.bloom;

    for (let i = 0; i < src.length; i += 4) {
      let r = src[i] / 255;
      let g = src[i + 1] / 255;
      let b = src[i + 2] / 255;

      // 步驟 0：邊緣保護分層人像美肌（利用與柔化層的亮度差異判斷是否為五官邊緣，保留睫毛／眼睛／髮絲清晰）
      if (blurData && skinStrength > 0.01) {
        const br = blurData[i] / 255;
        const bg = blurData[i + 1] / 255;
        const bb = blurData[i + 2] / 255;
        const diff = Math.abs(r - br) + Math.abs(g - bg) + Math.abs(b - bb);
        // diff 小 -> 皮膚平滑區；diff 大 -> 邊緣細節區（保護不模糊）
        const edgeProtect = Math.exp(-diff * diff * 42.0);
        // 偵測接近膚色區增加自然權重
        const isSkinTone = r > 0.25 && r > g * 0.92 && g > b * 0.78 ? 1.0 : 0.45;
        const mixAmt = skinStrength * edgeProtect * isSkinTone;
        r = r * (1 - mixAmt) + br * mixAmt;
        g = g * (1 - mixAmt) + bg * mixAmt;
        b = b * (1 - mixAmt) + bb * mixAmt;
      }

      // 步驟 1：曝光補光
      r *= expGain;
      g *= expGain;
      b *= expGain;

      // 步驟 2：暗部背光救援 + 高光油光壓制
      const lum = 0.299 * r + 0.587 * g + 0.114 * b;
      if (shadowAmt > 0.001 && lum < 0.55) {
        const lift = shadowAmt * Math.pow(1 - lum / 0.55, 1.7) * 0.34;
        r += lift;
        g += lift;
        b += lift;
      }
      if (hlProtect < 0.999 && lum > 0.65) {
        const compress = (1 - hlProtect) * ((lum - 0.65) / 0.35) * 0.42;
        r -= compress * r;
        g -= compress * g;
        b -= compress * b;
      }

      // 步驟 3：去黃冷白平衡 + 粉嫩洋紅 Tint
      r *= rWB;
      g *= gWB;
      b *= bWB;

      // 步驟 4：柔和對比與清透飽和度
      r = (r - 0.5) * contrast + 0.5;
      g = (g - 0.5) * contrast + 0.5;
      b = (b - 0.5) * contrast + 0.5;

      const l2 = 0.299 * r + 0.587 * g + 0.114 * b;
      r = l2 + (r - l2) * sat;
      g = l2 + (g - l2) * sat;
      b = l2 + (b - l2) * sat;

      // 步驟 5：高光奶油柔光 Bloom
      if (blurData && bloomStrength > 0.01) {
        const br = blurData[i] / 255;
        const bg = blurData[i + 1] / 255;
        const bb = blurData[i + 2] / 255;
        const bLum = 0.299 * br + 0.587 * bg + 0.114 * bb;
        if (bLum > 0.45) {
          const glow = bloomStrength * ((bLum - 0.45) / 0.55) * 0.55;
          r = 1 - (1 - Math.min(1, Math.max(0, r))) * (1 - br * glow);
          g = 1 - (1 - Math.min(1, Math.max(0, g))) * (1 - bg * glow);
          b = 1 - (1 - Math.min(1, Math.max(0, b))) * (1 - bb * glow);
        }
      }

      // 步驟 6：依濾鏡強度與原圖混合
      const oR = src[i] / 255;
      const oG = src[i + 1] / 255;
      const oB = src[i + 2] / 255;
      const mix = eff;

      work[i] = Math.round(Math.min(1, Math.max(0, oR * (1 - mix) + r * mix)) * 255);
      work[i + 1] = Math.round(Math.min(1, Math.max(0, oG * (1 - mix) + g * mix)) * 255);
      work[i + 2] = Math.round(Math.min(1, Math.max(0, oB * (1 - mix) + b * mix)) * 255);
      work[i + 3] = 255;
    }

    // 步驟 7：高清細節亮度銳化（3x3 Unsharp Mask）
    if (params.sharpen > 0.005) {
      const amount = params.sharpen * 1.15;
      const finalPixels = new Uint8ClampedArray(work);
      for (let y = 1; y < h - 1; y++) {
        for (let x = 1; x < w - 1; x++) {
          const idx = (y * w + x) * 4;
          const up = idx - w * 4;
          const dn = idx + w * 4;
          const lt = idx - 4;
          const rt = idx + 4;
          for (let c = 0; c < 3; c++) {
            const center = work[idx + c];
            const blurAvg = (work[up + c] + work[dn + c] + work[lt + c] + work[rt + c]) * 0.25;
            const sharpened = center + (center - blurAvg) * amount;
            finalPixels[idx + c] = Math.max(0, Math.min(255, Math.round(sharpened)));
          }
        }
      }
      ctx.putImageData(new ImageData(finalPixels, w, h), 0, 0);
    } else {
      ctx.putImageData(new ImageData(work, w, h), 0, 0);
    }
  }

  // 疊加復古 CCD 日期戳記
  if (dateStamp) {
    drawCCDDateStampOnCanvas(outCanvas);
  }

  return outCanvas;
}

export function drawCCDDateStampOnCanvas(canvas, date = new Date()) {
  const ctx = canvas.getContext('2d');
  const w = canvas.width;
  const h = canvas.height;
  const shortEdge = Math.min(w, h);
  const fontSize = Math.max(18, Math.round(shortEdge * 0.036));
  const text = formatCCDDate(date);

  ctx.save();
  ctx.font = `800 ${fontSize}px ui-monospace, SFMono-Regular, Menlo, Consolas, monospace`;
  ctx.textAlign = 'right';
  ctx.textBaseline = 'bottom';
  ctx.shadowColor = 'rgba(255, 92, 20, 0.9)';
  ctx.shadowBlur = fontSize * 0.38;
  ctx.fillStyle = 'rgba(255, 160, 62, 0.95)';
  ctx.fillText(text, w - w * 0.055, h - h * 0.045);
  ctx.restore();
}
