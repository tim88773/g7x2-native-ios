/**
 * FlashCam G7 Neural AI Background Removal Engine (Web)
 *
 * 支援三種純前端離線推論引擎（照片絕不上傳伺服器）：
 * 1. `isnet`：@imgly/background-removal (ISNet ONNX 深度神經網路，髮絲／人像／商品通用高精度去背)
 * 2. `mediapipe`：Google MediaPipe Multiclass Selfie Segmenter (ViT 人像專用：分離背景與頭髮／臉部／膚色／服裝，載入極快)
 * 3. `fast`：純前端邊緣感知色域備援（零下載、無網路純色背景即時去背）
 */

import { computeHeuristicSubjectMask } from './editorEngine.js';

const MEDIAPIPE_BUNDLE_URL = 'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.18/vision_bundle.mjs';
const MEDIAPIPE_WASM_URL = 'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.18/wasm';
const MEDIAPIPE_MULTICLASS_MODEL =
  'https://storage.googleapis.com/mediapipe-models/image_segmenter/selfie_multiclass_256x256/float32/latest/selfie_multiclass_256x256.tflite';
const MEDIAPIPE_SELFIE_FALLBACK =
  'https://storage.googleapis.com/mediapipe-models/image_segmenter/selfie_segmenter/float16/latest/selfie_segmenter.tflite';

const IMGLY_ESM_URL = 'https://cdn.jsdelivr.net/npm/@imgly/background-removal@1.5.5/+esm';

export const BG_AI_ENGINES = [
  { id: 'isnet', label: '✨ 髮絲級 AI (ISNet)', desc: '深度神經網路，人像髮絲與商品最精準（首次需下載模型並快取）' },
  { id: 'mediapipe', label: '⚡ 極速人像 AI (MediaPipe)', desc: 'Google ViT 人像專用分割，載入快、秒出圖' },
  { id: 'fast', label: '🎨 離線色域', desc: '免下載，適合純色或棚拍背景' },
];

export class NeuralBgRemovalEngine {
  constructor() {
    this.mpSegmenter = null;
    this.mpModelType = null; // 'multiclass' | 'binary'
    this.imglyRemoveFn = null;
  }

  /**
   * 執行 AI 主體去背並回傳全解析度 Alpha Mask Canvas（白色 + alpha 0..255）
   * @param {HTMLCanvasElement} sourceCanvas
   * @param {'isnet'|'mediapipe'|'fast'} engineId
   * @param {(pct: number, msg: string) => void} onProgress
   * @returns {Promise<{ maskCanvas: HTMLCanvasElement, usedEngine: string }>}
   */
  async computeMask(sourceCanvas, engineId = 'mediapipe', onProgress = () => {}) {
    if (engineId === 'isnet') {
      try {
        const maskCanvas = await this.runImglyISNet(sourceCanvas, onProgress);
        return { maskCanvas, usedEngine: 'isnet' };
      } catch (err) {
        console.warn('[BgAI] ISNet failed, falling back to MediaPipe:', err);
        onProgress(0.25, 'ISNet 載入受限，自動切換 Google MediaPipe 人像 AI...');
        try {
          const maskCanvas = await this.runMediaPipe(sourceCanvas, onProgress);
          return { maskCanvas, usedEngine: 'mediapipe' };
        } catch (err2) {
          console.warn('[BgAI] MediaPipe fallback also failed:', err2);
          return { maskCanvas: computeHeuristicSubjectMask(sourceCanvas, 0.5), usedEngine: 'fast' };
        }
      }
    }

    if (engineId === 'mediapipe') {
      try {
        const maskCanvas = await this.runMediaPipe(sourceCanvas, onProgress);
        return { maskCanvas, usedEngine: 'mediapipe' };
      } catch (err) {
        console.warn('[BgAI] MediaPipe failed, falling back to heuristic:', err);
        return { maskCanvas: computeHeuristicSubjectMask(sourceCanvas, 0.5), usedEngine: 'fast' };
      }
    }

    onProgress(0.5, '執行離線色域去背...');
    const maskCanvas = computeHeuristicSubjectMask(sourceCanvas, 0.5);
    onProgress(1, '去背完成');
    return { maskCanvas, usedEngine: 'fast' };
  }

  // ==================== 引擎 1：IMG.LY ISNet 髮絲級深度去背 ====================
  async runImglyISNet(sourceCanvas, onProgress) {
    onProgress(0.05, '載入 ISNet 深度去背引擎...');
    if (!this.imglyRemoveFn) {
      const mod = await import(IMGLY_ESM_URL);
      this.imglyRemoveFn = mod.removeBackground || mod.default;
      if (typeof this.imglyRemoveFn !== 'function') {
        throw new Error('removeBackground export not found');
      }
    }

    // 限制輸入最長邊 1600 以維持手機瀏覽器速度與記憶體安全
    const workCanvas = this.fitMaxEdge(sourceCanvas, 1600);
    const inputBlob = await new Promise((resolve, reject) =>
      workCanvas.toBlob((b) => (b ? resolve(b) : reject(new Error('Blob conversion failed'))), 'image/png')
    );

    onProgress(0.12, '初始化 ISNet 髮絲去背模型（首次載入會自動快取）...');
    const resultBlob = await this.imglyRemoveFn(inputBlob, {
      model: 'isnet_quint8',
      output: { format: 'image/png' },
      progress: (key, current, total) => {
        if (total > 0) {
          const ratio = Math.min(1, current / total);
          const isFetch = String(key).includes('fetch');
          const pct = isFetch ? 0.12 + ratio * 0.52 : 0.65 + ratio * 0.30;
          const label = isFetch
            ? `下載 ISNet 模型快取（${Math.round(ratio * 100)}%）...`
            : `ISNet 髮絲級去背運算中（${Math.round(ratio * 100)}%）...`;
          onProgress(pct, label);
        }
      },
    });

    onProgress(0.96, '提取高精度 Alpha 遮罩...');
    const url = URL.createObjectURL(resultBlob);
    try {
      const img = await new Promise((resolve, reject) => {
        const el = new Image();
        el.onload = () => resolve(el);
        el.onerror = reject;
        el.src = url;
      });

      const w = sourceCanvas.width;
      const h = sourceCanvas.height;
      const maskCanvas = document.createElement('canvas');
      maskCanvas.width = w;
      maskCanvas.height = h;
      const ctx = maskCanvas.getContext('2d', { willReadFrequently: true });
      ctx.imageSmoothingEnabled = true;
      ctx.imageSmoothingQuality = 'high';
      ctx.drawImage(img, 0, 0, w, h);

      // 轉成純白 + Alpha 通道遮罩，便於後續筆刷自由保留／擦除與柔邊處理
      const imgData = ctx.getImageData(0, 0, w, h);
      const px = imgData.data;
      for (let i = 0; i < px.length; i += 4) {
        px[i] = 255;
        px[i + 1] = 255;
        px[i + 2] = 255;
        // 保留原神經網路精準 Alpha
      }
      ctx.putImageData(imgData, 0, 0);
      onProgress(1, 'ISNet 髮絲級去背完成！');
      return maskCanvas;
    } finally {
      URL.revokeObjectURL(url);
    }
  }

  // ==================== 引擎 2：Google MediaPipe Multiclass 人像 AI ====================
  async ensureMediaPipe(onProgress) {
    if (this.mpSegmenter) return;
    onProgress(0.12, '載入 Google MediaPipe Vision WASM...');
    const mp = await import(MEDIAPIPE_BUNDLE_URL);
    const { FilesetResolver, ImageSegmenter } = mp;
    const vision = await FilesetResolver.forVisionTasks(MEDIAPIPE_WASM_URL);

    onProgress(0.45, '載入人像多分類神經網路模型（頭髮／臉部／服裝）...');
    const tryCreate = async (modelPath, delegate) =>
      ImageSegmenter.createFromOptions(vision, {
        baseOptions: { modelAssetPath: modelPath, delegate },
        runningMode: 'IMAGE',
        outputConfidenceMasks: true,
        outputCategoryMask: false,
      });

    try {
      this.mpSegmenter = await tryCreate(MEDIAPIPE_MULTICLASS_MODEL, 'GPU');
      this.mpModelType = 'multiclass';
      return;
    } catch {
      try {
        this.mpSegmenter = await tryCreate(MEDIAPIPE_MULTICLASS_MODEL, 'CPU');
        this.mpModelType = 'multiclass';
        return;
      } catch {
        // Fallback to lighter binary selfie segmenter
        this.mpSegmenter = await tryCreate(MEDIAPIPE_SELFIE_FALLBACK, 'CPU');
        this.mpModelType = 'binary';
      }
    }
  }

  async runMediaPipe(sourceCanvas, onProgress) {
    await this.ensureMediaPipe(onProgress);
    onProgress(0.72, 'MediaPipe AI 偵測人像輪廓與髮絲...');

    const workCanvas = this.fitMaxEdge(sourceCanvas, 1024);
    const result = this.mpSegmenter.segment(workCanvas);

    try {
      const masks = result.confidenceMasks;
      if (!masks || masks.length === 0) {
        throw new Error('No confidence masks returned');
      }

      // multiclass: index 0 是背景機率 -> 人像 = 1 - bgProb
      // binary selfie: 若有 2 通道則 index 1 是人像；若只有 1 通道則依模型輸出取前景機率
      let fgFloat;
      let mw;
      let mh;
      if (this.mpModelType === 'multiclass') {
        const bgMask = masks[0];
        mw = bgMask.width;
        mh = bgMask.height;
        const bgArr = bgMask.getAsFloat32Array();
        fgFloat = new Float32Array(bgArr.length);
        for (let i = 0; i < bgArr.length; i++) {
          fgFloat[i] = 1.0 - bgArr[i];
        }
      } else if (masks.length >= 2) {
        const pMask = masks[1];
        mw = pMask.width;
        mh = pMask.height;
        fgFloat = new Float32Array(pMask.getAsFloat32Array());
      } else {
        const pMask = masks[0];
        mw = pMask.width;
        mh = pMask.height;
        fgFloat = new Float32Array(pMask.getAsFloat32Array());
      }

      onProgress(0.90, '精細平滑人像邊緣...');
      const rawMaskCanvas = document.createElement('canvas');
      rawMaskCanvas.width = mw;
      rawMaskCanvas.height = mh;
      const rCtx = rawMaskCanvas.getContext('2d');
      const rImg = rCtx.createImageData(mw, mh);
      const dst = rImg.data;

      for (let i = 0; i < fgFloat.length; i++) {
        // 輕微 S-curve 強化前景實心度與背景乾淨度，同時保留中間半透明髮絲過渡
        let p = Math.max(0, Math.min(1, fgFloat[i]));
        if (p < 0.14) p = 0;
        else if (p > 0.86) p = 1;
        else {
          const t = (p - 0.14) / 0.72;
          p = t * t * (3 - 2 * t);
        }
        const idx = i * 4;
        dst[idx] = 255;
        dst[idx + 1] = 255;
        dst[idx + 2] = 255;
        dst[idx + 3] = Math.round(p * 255);
      }
      rCtx.putImageData(rImg, 0, 0);

      // 雙線性高品質放大回原圖尺寸並輕微抗鋸齒
      const w = sourceCanvas.width;
      const h = sourceCanvas.height;
      const fullMask = document.createElement('canvas');
      fullMask.width = w;
      fullMask.height = h;
      const fCtx = fullMask.getContext('2d');
      fCtx.imageSmoothingEnabled = true;
      fCtx.imageSmoothingQuality = 'high';
      fCtx.drawImage(rawMaskCanvas, 0, 0, w, h);

      onProgress(1, 'MediaPipe 人像 AI 去背完成！');
      return fullMask;
    } finally {
      if (typeof result.close === 'function') result.close();
    }
  }

  fitMaxEdge(canvas, maxEdge) {
    const scale = Math.min(1, maxEdge / Math.max(canvas.width, canvas.height));
    if (scale >= 0.999) return canvas;
    const c = document.createElement('canvas');
    c.width = Math.max(1, Math.round(canvas.width * scale));
    c.height = Math.max(1, Math.round(canvas.height * scale));
    const ctx = c.getContext('2d');
    ctx.imageSmoothingEnabled = true;
    ctx.imageSmoothingQuality = 'high';
    ctx.drawImage(canvas, 0, 0, c.width, c.height);
    return c;
  }
}
