/**
 * Real-ESRGAN (xinntao/Real-ESRGAN realesr-general-x4v3) Web Client Engine
 *
 * 使用 ONNX Runtime Web（優先 WebGPU，自動降級 WASM）在瀏覽器本機離線執行
 * 128×128 分塊 + 16px 重疊去接縫推論（Tiled Inference），完全不需要後端伺服器！
 * 若本機測試尚未放置 ONNX 模型檔，會自動降級至多層清晰重建演算法並明確標示狀態。
 */

const MODEL_URL = './models/realesr-general-x4v3.onnx';
const TILE_SIZE = 128;
const TILE_PAD = 16;
const MODEL_SCALE = 4;
const MAX_OUTPUT_DIM = 3072; // 安全瀏覽器 Canvas 上限，防止手機 Safari 爆記憶體

export class RealESRGANWebEngine {
  constructor() {
    this.session = null;
    this.backend = 'idle'; // 'webgpu' | 'wasm' | 'fallback' | 'idle'
    this.isCancelled = false;
  }

  cancel() {
    this.isCancelled = true;
  }

  getBackendStatus() {
    switch (this.backend) {
      case 'webgpu':
        return { state: 'ready', label: 'Real-ESRGAN v3 · WebGPU 加速' };
      case 'wasm':
        return { state: 'ready', label: 'Real-ESRGAN v3 · WASM 離線推論' };
      case 'fallback':
        return { state: 'fallback', label: 'Canvas 清晰增強（待部署 ONNX 模型）' };
      default:
        return { state: 'idle', label: 'Real-ESRGAN v3 · 待命' };
    }
  }

  async ensureSession(onProgress) {
    if (this.session) return true;
    if (typeof window.ort === 'undefined') {
      this.backend = 'fallback';
      return false;
    }

    // 檢查模型檔是否存在（GitHub Actions 部署時會自動產生 web/models/realesr-general-x4v3.onnx）
    try {
      onProgress?.(0.02, '載入 Real-ESRGAN v3 模型權重...');
      const headResp = await fetch(MODEL_URL, { method: 'HEAD' });
      if (!headResp.ok) {
        this.backend = 'fallback';
        return false;
      }
    } catch {
      this.backend = 'fallback';
      return false;
    }

    window.ort.env.wasm.wasmPaths = 'https://cdn.jsdelivr.net/npm/onnxruntime-web@1.20.1/dist/';
    window.ort.env.wasm.numThreads = 1; // 兼容 GitHub Pages（不需 COOP/COEP Header）

    // 1. 優先嘗試 WebGPU
    if (typeof navigator !== 'undefined' && navigator.gpu) {
      try {
        this.session = await window.ort.InferenceSession.create(MODEL_URL, {
          executionProviders: ['webgpu'],
        });
        this.backend = 'webgpu';
        return true;
      } catch (err) {
        console.warn('[Real-ESRGAN] WebGPU unavailable, falling back to WASM:', err);
      }
    }

    // 2. 降級至單執行緒 WASM（相容所有手機與桌面瀏覽器）
    try {
      this.session = await window.ort.InferenceSession.create(MODEL_URL, {
        executionProviders: ['wasm'],
      });
      this.backend = 'wasm';
      return true;
    } catch (err) {
      console.warn('[Real-ESRGAN] WASM session failed, using Canvas fallback:', err);
      this.backend = 'fallback';
      return false;
    }
  }

  /**
   * 執行 Real-ESRGAN 畫質修復 / 超解析
   * @param {HTMLCanvasElement} sourceCanvas
   * @param {'restore1x'|'upscale2x'|'upscale4x'} mode
   * @param {(progress: number, message: string) => void} onProgress
   * @returns {Promise<HTMLCanvasElement|null>}
   */
  async enhance(sourceCanvas, mode = 'upscale2x', onProgress = () => {}) {
    this.isCancelled = false;

    const origW = sourceCanvas.width;
    const origH = sourceCanvas.height;
    const targetScale = mode === 'restore1x' ? 1 : mode === 'upscale2x' ? 2 : 4;

    const desiredW = origW * targetScale;
    const desiredH = origH * targetScale;
    const capRatio = Math.min(1, MAX_OUTPUT_DIM / Math.max(desiredW, desiredH));
    const finalW = Math.max(1, Math.round(desiredW * capRatio));
    const finalH = Math.max(1, Math.round(desiredH * capRatio));

    let workW;
    let workH;
    if (mode === 'restore1x' && Math.max(origW, origH) > 768) {
      const s = 768 / Math.max(origW, origH);
      workW = Math.max(64, Math.round(origW * s));
      workH = Math.max(64, Math.round(origH * s));
    } else {
      workW = Math.max(64, Math.round(Math.min(origW, Math.max(128, finalW / MODEL_SCALE))));
      workH = Math.max(64, Math.round(Math.min(origH, Math.max(128, finalH / MODEL_SCALE))));
    }

    const hasONNX = await this.ensureSession(onProgress);
    if (this.isCancelled) return null;

    if (hasONNX && this.session) {
      return await this.runTiledONNX(sourceCanvas, workW, workH, finalW, finalH, onProgress);
    }

    return await this.runFallbackEnhancement(sourceCanvas, finalW, finalH, onProgress);
  }

  async runTiledONNX(sourceCanvas, workW, workH, finalW, finalH, onProgress) {
    // 準備工作尺寸輸入圖
    const workCanvas = document.createElement('canvas');
    workCanvas.width = workW;
    workCanvas.height = workH;
    const workCtx = workCanvas.getContext('2d', { willReadFrequently: true });
    workCtx.imageSmoothingEnabled = true;
    workCtx.imageSmoothingQuality = 'high';
    workCtx.drawImage(sourceCanvas, 0, 0, workW, workH);
    const workImg = workCtx.getImageData(0, 0, workW, workH);

    const step = TILE_SIZE - 2 * TILE_PAD; // 96x96 無接縫核心區
    const cols = Math.max(1, Math.ceil(workW / step));
    const rows = Math.max(1, Math.ceil(workH / step));
    const totalTiles = cols * rows;

    const srW = workW * MODEL_SCALE;
    const srH = workH * MODEL_SCALE;
    const srCanvas = document.createElement('canvas');
    srCanvas.width = srW;
    srCanvas.height = srH;
    const srCtx = srCanvas.getContext('2d');

    const tileCanvas = document.createElement('canvas');
    tileCanvas.width = TILE_SIZE * MODEL_SCALE;
    tileCanvas.height = TILE_SIZE * MODEL_SCALE;
    const tileCtx = tileCanvas.getContext('2d');

    const inputName = this.session.inputNames[0] || 'input';
    const outputName = this.session.outputNames[0] || 'output';
    const tileBuffer = new Float32Array(1 * 3 * TILE_SIZE * TILE_SIZE);
    const area = TILE_SIZE * TILE_SIZE;

    let done = 0;
    const labelPrefix = this.backend === 'webgpu' ? 'Real-ESRGAN WebGPU' : 'Real-ESRGAN WASM';

    for (let row = 0; row < rows; row++) {
      for (let col = 0; col < cols; col++) {
        if (this.isCancelled) return null;

        const contentX = col * step;
        const contentY = row * step;
        const contentW = Math.min(step, workW - contentX);
        const contentH = Math.min(step, workH - contentY);

        const patchX = contentX - TILE_PAD;
        const patchY = contentY - TILE_PAD;

        // 填入 NCHW [0..1] 張量（超出邊緣時自動複製邊緣像素避免黑邊接縫）
        const srcData = workImg.data;
        for (let ty = 0; ty < TILE_SIZE; ty++) {
          const sy = Math.max(0, Math.min(workH - 1, patchY + ty));
          const rowOff = sy * workW;
          const tileRowOff = ty * TILE_SIZE;
          for (let tx = 0; tx < TILE_SIZE; tx++) {
            const sx = Math.max(0, Math.min(workW - 1, patchX + tx));
            const pIdx = (rowOff + sx) * 4;
            const tIdx = tileRowOff + tx;
            tileBuffer[tIdx] = srcData[pIdx] / 255;
            tileBuffer[area + tIdx] = srcData[pIdx + 1] / 255;
            tileBuffer[2 * area + tIdx] = srcData[pIdx + 2] / 255;
          }
        }

        const inputTensor = new window.ort.Tensor('float32', new Float32Array(tileBuffer), [
          1,
          3,
          TILE_SIZE,
          TILE_SIZE,
        ]);
        const outputs = await this.session.run({ [inputName]: inputTensor });
        const outTensor = outputs[outputName];
        const outData = typeof outTensor.getData === 'function' ? await outTensor.getData() : outTensor.data;

        const outTileSize = TILE_SIZE * MODEL_SCALE;
        const outArea = outTileSize * outTileSize;
        const tileImgData = tileCtx.createImageData(outTileSize, outTileSize);
        const dst = tileImgData.data;

        for (let i = 0; i < outArea; i++) {
          const dIdx = i * 4;
          dst[dIdx] = Math.max(0, Math.min(255, Math.round(outData[i] * 255)));
          dst[dIdx + 1] = Math.max(0, Math.min(255, Math.round(outData[outArea + i] * 255)));
          dst[dIdx + 2] = Math.max(0, Math.min(255, Math.round(outData[2 * outArea + i] * 255)));
          dst[dIdx + 3] = 255;
        }
        if (typeof inputTensor.dispose === 'function') inputTensor.dispose();
        if (typeof outTensor.dispose === 'function') outTensor.dispose();
        tileCtx.putImageData(tileImgData, 0, 0);

        // 僅將去除重疊區的核心高畫質塊貼入最終畫布
        srCtx.drawImage(
          tileCanvas,
          TILE_PAD * MODEL_SCALE,
          TILE_PAD * MODEL_SCALE,
          contentW * MODEL_SCALE,
          contentH * MODEL_SCALE,
          contentX * MODEL_SCALE,
          contentY * MODEL_SCALE,
          contentW * MODEL_SCALE,
          contentH * MODEL_SCALE
        );

        done++;
        const pct = 0.06 + 0.88 * (done / totalTiles);
        onProgress(pct, `${labelPrefix} 運算中（${done}/${totalTiles}）`);

        // 讓瀏覽器更新進度條並響應取消按鈕
        await new Promise((r) => setTimeout(r, 0));
      }
    }

    if (this.isCancelled) return null;
    onProgress(0.97, '合成最終高解析度輸出...');

    if (srW === finalW && srH === finalH) {
      onProgress(1, 'Real-ESRGAN 修復完成');
      return srCanvas;
    }

    const finalCanvas = document.createElement('canvas');
    finalCanvas.width = finalW;
    finalCanvas.height = finalH;
    const fCtx = finalCanvas.getContext('2d');
    fCtx.imageSmoothingEnabled = true;
    fCtx.imageSmoothingQuality = 'high';
    fCtx.drawImage(srCanvas, 0, 0, finalW, finalH);
    onProgress(1, 'Real-ESRGAN 修復完成');
    return finalCanvas;
  }

  /**
   * 備援清晰增強（未載入 ONNX 檔時使用多層細節重建）
   */
  async runFallbackEnhancement(sourceCanvas, finalW, finalH, onProgress) {
    onProgress(0.25, '高品質縮放與細節重建...');
    await new Promise((r) => setTimeout(r, 30));
    if (this.isCancelled) return null;

    const out = document.createElement('canvas');
    out.width = finalW;
    out.height = finalH;
    const ctx = out.getContext('2d', { willReadFrequently: true });
    ctx.imageSmoothingEnabled = true;
    ctx.imageSmoothingQuality = 'high';
    ctx.drawImage(sourceCanvas, 0, 0, finalW, finalH);

    onProgress(0.65, '套用邊緣細節銳化...');
    await new Promise((r) => setTimeout(r, 30));
    if (this.isCancelled) return null;

    const img = ctx.getImageData(0, 0, finalW, finalH);
    const src = img.data;
    const dst = new Uint8ClampedArray(src);
    const amount = 0.85;

    for (let y = 1; y < finalH - 1; y++) {
      for (let x = 1; x < finalW - 1; x++) {
        const i = (y * finalW + x) * 4;
        for (let c = 0; c < 3; c++) {
          const avg =
            (src[i - finalW * 4 + c] + src[i + finalW * 4 + c] + src[i - 4 + c] + src[i + 4 + c]) * 0.25;
          dst[i + c] = Math.max(0, Math.min(255, Math.round(src[i + c] + (src[i + c] - avg) * amount)));
        }
      }
    }
    ctx.putImageData(new ImageData(dst, finalW, finalH), 0, 0);
    onProgress(1, '畫質強化完成');
    return out;
  }
}
