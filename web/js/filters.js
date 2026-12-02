/**
 * FlashCam G7 Web Filter, Color, HSL & Portrait Beauty Engine
 * 完整對應原生 iOS FilterEngine.swift：
 * - 10 組風格濾鏡預設（6 組林襄／G7x2 經典 + 4 組進階風格：日系清透、復古底片、電影青橙、高對比黑白）
 * - 光影：曝光、亮度、對比、高光、陰影、銳利化、低光降噪
 * - 色彩：白平衡（色溫與色調）、膚色保護自然飽和度（Vibrance）、飽和度、8 色獨立 HSL 混色器
 * - 人像美顏：邊緣保護柔焦磨皮、膚色提亮、氣色紅潤
 * - 復古 CCD 發光日期戳記
 */

export const HSL_CHANNELS = [
  { id: 'red', label: '紅', center: 0, color: '#ff5252' },
  { id: 'orange', label: '橙', center: 30, color: '#ff9800' },
  { id: 'yellow', label: '黃', center: 60, color: '#ffd740' },
  { id: 'green', label: '綠', center: 120, color: '#4caf50' },
  { id: 'cyan', label: '青', center: 180, color: '#00bcd4' },
  { id: 'blue', label: '藍', center: 230, color: '#448aff' },
  { id: 'purple', label: '紫', center: 275, color: '#ab47bc' },
  { id: 'magenta', label: '洋紅', center: 325, color: '#f06292' },
];

export function createDefaultHSL() {
  const hsl = {};
  for (const ch of HSL_CHANNELS) {
    hsl[ch.id] = { h: 0, s: 0, l: 0 };
  }
  return hsl;
}

export function cloneHSL(hsl) {
  const out = createDefaultHSL();
  if (!hsl || typeof hsl !== 'object') return out;
  for (const ch of HSL_CHANNELS) {
    const src = hsl[ch.id];
    if (src && typeof src === 'object') {
      out[ch.id] = {
        h: Number(src.h) || 0,
        s: Number(src.s) || 0,
        l: Number(src.l) || 0,
      };
    }
  }
  return out;
}

export function hasHSLAdjustments(hsl) {
  if (!hsl) return false;
  for (const ch of HSL_CHANNELS) {
    const c = hsl[ch.id];
    if (c && (Math.abs(c.h) > 0.001 || Math.abs(c.s) > 0.001 || Math.abs(c.l) > 0.001)) {
      return true;
    }
  }
  return false;
}

export function normalizeParams(raw = {}) {
  return {
    intensity: raw.intensity ?? 0.30,
    effectiveScale: raw.effectiveScale ?? 1.0,
    exposure: raw.exposure ?? 0.0,
    brightness: raw.brightness ?? 0.0,
    shadowLift: raw.shadowLift ?? 0.0,
    highlightProtect: raw.highlightProtect ?? 1.0,
    shadows: raw.shadows ?? 0.0,       // -1.0 ~ +1.0
    highlights: raw.highlights ?? 0.0, // -1.0 ~ +1.0
    coolTemp: raw.coolTemp ?? 6500,    // 3500K (冷) ~ 9500K (暖), 6500 中性
    pinkTint: raw.pinkTint ?? 0,       // -50 (綠) ~ +50 (洋紅)
    contrast: raw.contrast ?? 1.0,
    saturation: raw.saturation ?? 1.0,
    vibrance: raw.vibrance ?? 0.0,     // -1.0 ~ +1.0（保護膚色）
    bloom: raw.bloom ?? 0.0,
    sharpen: raw.sharpen ?? 0.0,
    denoise: raw.denoise ?? 0.0,       // 0.0 ~ 1.0
    skinSmooth: raw.skinSmooth ?? 0.0,
    skinBrighten: raw.skinBrighten ?? 0.0, // 0.0 ~ 1.0
    rosyTone: raw.rosyTone ?? 0.0,         // 0.0 ~ 1.0
    faceSlim: raw.faceSlim ?? 0.0,         // 0.0 ~ 1.0
    eyeEnlarge: raw.eyeEnlarge ?? 0.0,     // 0.0 ~ 1.0
    hsl: cloneHSL(raw.hsl),
  };
}

export const BUILTIN_PRESETS = [
  {
    id: 'linxiangFull',
    name: '林襄完整版',
    params: normalizeParams({
      intensity: 0.30,
      effectiveScale: 1.95,
      exposure: 0.24,
      shadowLift: 0.42,
      highlightProtect: 0.82,
      coolTemp: 5950,
      pinkTint: 16,
      contrast: 1.05,
      saturation: 0.94,
      vibrance: 0.12,
      bloom: 0.16,
      sharpen: 0.30,
      skinSmooth: 0.32,
      skinBrighten: 0.14,
    }),
  },
  {
    id: 'linxiang20',
    name: '林襄 20%',
    params: normalizeParams({
      intensity: 0.20,
      effectiveScale: 2.15,
      exposure: 0.20,
      shadowLift: 0.36,
      highlightProtect: 0.84,
      coolTemp: 6050,
      pinkTint: 14,
      contrast: 1.03,
      saturation: 0.95,
      vibrance: 0.08,
      bloom: 0.14,
      sharpen: 0.15,
      skinSmooth: 0.25,
      skinBrighten: 0.10,
    }),
  },
  {
    id: 'g12',
    name: '閃光 G12',
    params: normalizeParams({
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
    }),
  },
  {
    id: 'classic',
    name: '冷白 F2',
    params: normalizeParams({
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
    }),
  },
  {
    id: 'pink',
    name: '粉嫩 P1',
    params: normalizeParams({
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
      rosyTone: 0.16,
    }),
  },
  {
    id: 'japaneseClean',
    name: '日系清透',
    params: normalizeParams({
      intensity: 0.85,
      effectiveScale: 1.0,
      exposure: 0.18,
      brightness: 0.04,
      shadows: 0.32,
      highlights: -0.22,
      coolTemp: 5900,
      pinkTint: 4,
      contrast: 0.94,
      saturation: 0.90,
      vibrance: 0.24,
      bloom: 0.10,
      sharpen: 0.14,
      hsl: {
        blue: { h: -8, s: 18, l: 10 },
        cyan: { h: -6, s: 20, l: 8 },
        green: { h: 10, s: -18, l: 6 },
      },
    }),
  },
  {
    id: 'vintageFilm',
    name: '復古底片',
    params: normalizeParams({
      intensity: 0.88,
      effectiveScale: 1.0,
      exposure: 0.06,
      shadows: 0.24,
      highlights: -0.28,
      coolTemp: 7250,
      pinkTint: -4,
      contrast: 1.08,
      saturation: 0.88,
      vibrance: 0.12,
      bloom: 0.12,
      sharpen: 0.10,
      hsl: {
        orange: { h: -6, s: 12, l: 4 },
        yellow: { h: -10, s: 15, l: -4 },
        green: { h: -14, s: -22, l: -8 },
      },
    }),
  },
  {
    id: 'tealOrange',
    name: '電影青橙',
    params: normalizeParams({
      intensity: 0.85,
      effectiveScale: 1.0,
      exposure: 0.04,
      shadows: 0.15,
      highlights: -0.20,
      coolTemp: 6350,
      pinkTint: 2,
      contrast: 1.14,
      saturation: 1.02,
      vibrance: 0.22,
      sharpen: 0.18,
      hsl: {
        orange: { h: -6, s: 26, l: 6 },
        yellow: { h: -15, s: 14, l: 0 },
        cyan: { h: 6, s: 28, l: -6 },
        blue: { h: -14, s: 22, l: -12 },
      },
    }),
  },
  {
    id: 'highContrastBW',
    name: '高對比黑白',
    params: normalizeParams({
      intensity: 1.0,
      effectiveScale: 1.0,
      exposure: 0.05,
      shadows: -0.12,
      highlights: 0.10,
      coolTemp: 6500,
      pinkTint: 0,
      contrast: 1.28,
      saturation: 0.0,
      vibrance: 0.0,
      sharpen: 0.24,
    }),
  },
  {
    id: 'original',
    name: '原圖',
    params: normalizeParams({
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
    }),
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
      if (!Array.isArray(parsed)) return [];
      return parsed.map((entry) => ({
        ...entry,
        params: normalizeParams(entry.params),
      }));
    } catch {
      return [];
    }
  }

  save(name, params) {
    const trimmed = (name || '').trim();
    const entry = {
      id: `custom_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`,
      name: trimmed || `我的配方 ${this.presets.length + 1}`,
      params: normalizeParams(params),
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
    params: rawParams,
    evBias = 0,
    bypass = false,
    mirror = false,
    zoom = 1.0,
  } = options;

  const params = normalizeParams(rawParams);
  const vw = video.videoWidth;
  const vh = video.videoHeight;
  if (!vw || !vh) return;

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
  const totalExposure = (bypass ? 0 : (params.exposure + params.brightness * 0.9) * eff) + evBias * 0.22;
  const brightness = Math.max(0.45, Math.min(1.75, Math.pow(2, totalExposure * 0.65)));
  const contrast = 1 + (bypass ? 0 : (params.contrast - 1) * eff);
  const saturate = Math.max(0, 1 + (bypass ? 0 : (params.saturation - 1 + params.vibrance * 0.35) * eff));

  ctx.save();
  if (mirror) {
    ctx.translate(width, 0);
    ctx.scale(-1, 1);
  }

  ctx.filter = `brightness(${brightness.toFixed(3)}) contrast(${contrast.toFixed(3)}) saturate(${saturate.toFixed(3)})`;
  ctx.drawImage(video, srcX, srcY, srcW, srcH, 0, 0, width, height);
  ctx.filter = 'none';

  if (!bypass && eff > 0.01) {
    const softAmount = Math.min(0.32, params.bloom * eff * 0.85 + params.skinSmooth * 0.14);
    if (softAmount > 0.02) {
      ctx.save();
      ctx.globalCompositeOperation = 'screen';
      ctx.globalAlpha = softAmount;
      ctx.filter = 'blur(7px) brightness(1.06)';
      ctx.drawImage(video, srcX, srcY, srcW, srcH, 0, 0, width, height);
      ctx.restore();
    }

    const tempDelta = (params.coolTemp - 6500) / 1800 * eff; // 負值偏冷，正值偏暖
    const pinkRatio = (params.pinkTint / 40) * eff;
    if (Math.abs(tempDelta) > 0.01 || Math.abs(pinkRatio) > 0.01) {
      ctx.save();
      ctx.globalCompositeOperation = 'soft-light';
      ctx.globalAlpha = Math.min(0.38, 0.14 + (Math.abs(tempDelta) + Math.abs(pinkRatio)) * 0.18);
      const r = Math.max(0, Math.min(255, Math.round(230 + tempDelta * 36 + pinkRatio * 22)));
      const g = Math.max(0, Math.min(255, Math.round(228 + tempDelta * 6 - pinkRatio * 18)));
      const b = Math.max(0, Math.min(255, Math.round(232 - tempDelta * 36 + pinkRatio * 10)));
      ctx.fillStyle = `rgb(${r}, ${g}, ${b})`;
      ctx.fillRect(0, 0, width, height);
      ctx.restore();
    }
  }

  ctx.restore();
}

// RGB [0..1] <-> HSL ([0..360], [0..1], [0..1])
function rgbToHsl(r, g, b) {
  const max = Math.max(r, g, b);
  const min = Math.min(r, g, b);
  const l = (max + min) * 0.5;
  const d = max - min;
  if (d < 1e-5) return [0, 0, l];
  const s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
  let h;
  if (max === r) h = ((g - b) / d + (g < b ? 6 : 0)) * 60;
  else if (max === g) h = ((b - r) / d + 2) * 60;
  else h = ((r - g) / d + 4) * 60;
  return [h, s, l];
}

function hueToRgb(p, q, t) {
  let tt = t;
  if (tt < 0) tt += 1;
  if (tt > 1) tt -= 1;
  if (tt < 1 / 6) return p + (q - p) * 6 * tt;
  if (tt < 0.5) return q;
  if (tt < 2 / 3) return p + (q - p) * (2 / 3 - tt) * 6;
  return p;
}

function hslToRgb(h, s, l) {
  const hh = (((h % 360) + 360) % 360) / 360;
  if (s <= 1e-5) return [l, l, l];
  const q = l < 0.5 ? l * (1 + s) : l + s - l * s;
  const p = 2 * l - q;
  return [
    hueToRgb(p, q, hh + 1 / 3),
    hueToRgb(p, q, hh),
    hueToRgb(p, q, hh - 1 / 3),
  ];
}

function applyHSLBands(r, g, b, activeBands) {
  const [h, s, l] = rgbToHsl(
    Math.min(1, Math.max(0, r)),
    Math.min(1, Math.max(0, g)),
    Math.min(1, Math.max(0, b))
  );
  if (s < 0.025) return [r, g, b];

  let dH = 0;
  let dS = 0;
  let dL = 0;
  const halfWidth = 42; // 平滑重疊頻寬（度）

  for (let i = 0; i < activeBands.length; i++) {
    const band = activeBands[i];
    let dist = Math.abs(h - band.center);
    if (dist > 180) dist = 360 - dist;
    if (dist < halfWidth) {
      const w = 0.5 * (1 + Math.cos((Math.PI * dist) / halfWidth));
      dH += band.h * w;
      dS += band.s * w;
      dL += band.l * w;
    }
  }

  if (Math.abs(dH) < 1e-4 && Math.abs(dS) < 1e-4 && Math.abs(dL) < 1e-4) {
    return [r, g, b];
  }

  // 飽和度保護權重：避免近灰階色產生突兀色偏
  const chromaWeight = Math.min(1, s * 4.5);
  const nextH = (h + dH * chromaWeight + 360) % 360;
  const nextS = Math.min(1, Math.max(0, s * (1 + dS / 100)));
  const nextL = Math.min(1, Math.max(0, l + (dL / 100) * 0.42 * chromaWeight * (1 - Math.abs(2 * l - 1) * 0.55)));
  return hslToRgb(nextH, nextS, nextL);
}

/**
 * 靜態照片完整高精度光影、色彩、HSL、降噪、銳化與人像美顏管線
 */
export function applyHighResFilterPipeline(sourceCanvas, rawParams, options = {}) {
  const { evBias = 0, dateStamp = false, directEdit = false } = options;
  const params = normalizeParams(rawParams);
  const w = sourceCanvas.width;
  const h = sourceCanvas.height;

  const outCanvas = document.createElement('canvas');
  outCanvas.width = w;
  outCanvas.height = h;
  const ctx = outCanvas.getContext('2d', { willReadFrequently: true });
  ctx.drawImage(sourceCanvas, 0, 0);

  // 在修圖工作坊中，即使選擇「原圖」(intensity=0)，使用者手動拉動光影/色彩/HSL/美顏滑桿也應立即生效
  const activeBands = [];
  for (const ch of HSL_CHANNELS) {
    const val = params.hsl[ch.id];
    if (val && (Math.abs(val.h) > 0.01 || Math.abs(val.s) > 0.01 || Math.abs(val.l) > 0.01)) {
      activeBands.push({ center: ch.center, h: val.h, s: val.s, l: val.l });
    }
  }

  const eff = directEdit ? 1.0 : Math.min(1, Math.max(0, params.intensity * params.effectiveScale));
  const hasManualTone =
    Math.abs(params.exposure) > 0.001 ||
    Math.abs(params.brightness) > 0.001 ||
    Math.abs(params.contrast - 1.0) > 0.001 ||
    Math.abs(params.highlights) > 0.001 ||
    Math.abs(params.shadows) > 0.001 ||
    params.shadowLift > 0.001 ||
    params.highlightProtect < 0.999 ||
    Math.abs(params.coolTemp - 6500) > 5 ||
    Math.abs(params.pinkTint) > 0.1 ||
    Math.abs(params.saturation - 1.0) > 0.001 ||
    Math.abs(params.vibrance) > 0.001 ||
    params.bloom > 0.005 ||
    params.denoise > 0.005 ||
    params.skinSmooth > 0.005 ||
    params.skinBrighten > 0.005 ||
    params.rosyTone > 0.005 ||
    params.sharpen > 0.005 ||
    activeBands.length > 0 ||
    Math.abs(evBias) > 0.01;

  const effectiveMix = directEdit
    ? 1.0
    : eff > 0.001
    ? eff
    : hasManualTone
    ? 1.0
    : 0.0;

  if (effectiveMix > 0.001 && hasManualTone) {
    const origData = ctx.getImageData(0, 0, w, h);

    // 1. 低頻柔膚 / 奶油柔光層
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

    // 2. 低光源降噪平滑層（較小半徑保留邊緣紋理）
    let denoiseData = null;
    if (params.denoise > 0.01) {
      const dnCanvas = document.createElement('canvas');
      dnCanvas.width = w;
      dnCanvas.height = h;
      const dCtx = dnCanvas.getContext('2d', { willReadFrequently: true });
      const dnRadius = Math.max(1.2, Math.min(w, h) * (0.0016 + params.denoise * 0.0032));
      dCtx.filter = `blur(${dnRadius.toFixed(2)}px)`;
      dCtx.drawImage(sourceCanvas, 0, 0);
      denoiseData = dCtx.getImageData(0, 0, w, h).data;
    }

    const src = origData.data;
    const work = new Uint8ClampedArray(src.length);

    const expGain = Math.pow(2, params.exposure + evBias * 0.35);
    const brightOffset = params.brightness * 0.35;
    const shadowAmt = params.shadowLift + Math.max(0, params.shadows) * 0.85;
    const shadowCrush = Math.max(0, -params.shadows) * 0.55;
    const hlCompress = (1 - params.highlightProtect) + Math.max(0, -params.highlights) * 0.68;
    const hlBoost = Math.max(0, params.highlights) * 0.42;

    // 白平衡色溫（3500K 冷 ~ 9500K 暖）與色調（-50 綠 ~ +50 洋紅）
    const tempDelta = (params.coolTemp - 6500) / 3000; // -1..+1
    const tintDelta = params.pinkTint / 50;           // -1..+1
    const rWB = 1.0 + tempDelta * 0.24 + tintDelta * 0.11;
    const gWB = 1.0 + tempDelta * 0.02 - tintDelta * 0.10;
    const bWB = 1.0 - tempDelta * 0.28 + tintDelta * 0.07;

    const contrast = params.contrast;
    const sat = params.saturation;
    const vibrance = params.vibrance;
    const skinStrength = Math.min(0.85, params.skinSmooth * 0.78);
    const skinBrighten = params.skinBrighten;
    const rosyTone = params.rosyTone;
    const bloomStrength = params.bloom;
    const denoiseStrength = params.denoise;
    const useHSL = activeBands.length > 0;

    for (let i = 0; i < src.length; i += 4) {
      let r = src[i] / 255;
      let g = src[i + 1] / 255;
      let b = src[i + 2] / 255;
      const a = src[i + 3];

      // 步驟 0A：邊緣保護降噪（壓低低光源雜訊顆粒，同時保護強邊緣清晰）
      if (denoiseData && denoiseStrength > 0.01) {
        const dr = denoiseData[i] / 255;
        const dg = denoiseData[i + 1] / 255;
        const db = denoiseData[i + 2] / 255;
        const diff = Math.abs(r - dr) + Math.abs(g - dg) + Math.abs(b - db);
        const edgeKeep = Math.exp(-diff * diff * (68 - denoiseStrength * 34));
        const dnMix = Math.min(0.88, denoiseStrength * 0.85) * edgeKeep;
        r = r * (1 - dnMix) + dr * dnMix;
        g = g * (1 - dnMix) + dg * dnMix;
        b = b * (1 - dnMix) + db * dnMix;
      }

      // 膚色機率（軟權重 0..1，用於磨皮、提亮膚色、自然飽和度膚色保護）
      const skinWeight =
        r > 0.22 && r > g * 0.94 && g > b * 0.76 && (r - b) > 0.04
          ? Math.min(1, Math.max(0, ((r - g) * 4.5 + 0.35) * (1 - Math.abs(r - 0.72) * 0.6)))
          : 0.0;

      // 步驟 0B：邊緣保護分層人像美肌
      if (blurData && skinStrength > 0.01) {
        const br = blurData[i] / 255;
        const bg = blurData[i + 1] / 255;
        const bb = blurData[i + 2] / 255;
        const diff = Math.abs(r - br) + Math.abs(g - bg) + Math.abs(b - bb);
        const edgeProtect = Math.exp(-diff * diff * 42.0);
        const toneMult = 0.42 + skinWeight * 0.58;
        const mixAmt = skinStrength * edgeProtect * toneMult;
        r = r * (1 - mixAmt) + br * mixAmt;
        g = g * (1 - mixAmt) + bg * mixAmt;
        b = b * (1 - mixAmt) + bb * mixAmt;
      }

      // 步驟 0C：人像膚色提亮 & 氣色紅潤（僅柔和作用於膚色區）
      if ((skinBrighten > 0.005 || rosyTone > 0.005) && skinWeight > 0.05) {
        if (skinBrighten > 0.005) {
          const lift = skinBrighten * skinWeight * 0.16;
          r += lift * (1 - r * 0.45);
          g += lift * (1 - g * 0.42);
          b += lift * (1 - b * 0.38);
        }
        if (rosyTone > 0.005) {
          const rosy = rosyTone * skinWeight * 0.10;
          r += rosy;
          g -= rosy * 0.24;
          b += rosy * 0.18;
        }
      }

      // 步驟 1：曝光與亮度
      r = r * expGain + brightOffset;
      g = g * expGain + brightOffset;
      b = b * expGain + brightOffset;

      // 步驟 2：高光與陰影
      const lum = 0.299 * r + 0.587 * g + 0.114 * b;
      if (shadowAmt > 0.001 && lum < 0.58) {
        const lift = shadowAmt * Math.pow(Math.max(0, 1 - lum / 0.58), 1.65) * 0.36;
        r += lift;
        g += lift;
        b += lift;
      }
      if (shadowCrush > 0.001 && lum < 0.52) {
        const drop = shadowCrush * Math.pow(Math.max(0, 1 - lum / 0.52), 1.6) * 0.34;
        r -= drop;
        g -= drop;
        b -= drop;
      }
      if (hlCompress > 0.001 && lum > 0.58) {
        const comp = hlCompress * Math.pow(Math.max(0, (lum - 0.58) / 0.42), 1.3) * 0.44;
        r -= comp * Math.max(0, r);
        g -= comp * Math.max(0, g);
        b -= comp * Math.max(0, b);
      }
      if (hlBoost > 0.001 && lum > 0.55) {
        const boost = hlBoost * ((lum - 0.55) / 0.45) * 0.28;
        r += boost;
        g += boost;
        b += boost;
      }

      // 步驟 3：白平衡（色溫與色調）
      r *= rWB;
      g *= gWB;
      b *= bWB;

      // 步驟 4：對比度
      r = (r - 0.5) * contrast + 0.5;
      g = (g - 0.5) * contrast + 0.5;
      b = (b - 0.5) * contrast + 0.5;

      // 步驟 5：自然飽和度（Vibrance，優先拉高低飽和色彩且保護人像膚色）與鮮豔度（Saturation）
      const l2 = 0.299 * r + 0.587 * g + 0.114 * b;
      if (Math.abs(vibrance) > 0.001) {
        const maxC = Math.max(r, g, b);
        const minC = Math.min(r, g, b);
        const curSat = maxC - minC;
        const skinGuard = 1.0 - skinWeight * 0.62;
        const vibGain = 1.0 + vibrance * (1.0 - Math.min(1, curSat * 1.15)) * skinGuard * 0.85;
        r = l2 + (r - l2) * vibGain;
        g = l2 + (g - l2) * vibGain;
        b = l2 + (b - l2) * vibGain;
      }
      if (Math.abs(sat - 1.0) > 0.001) {
        const l3 = 0.299 * r + 0.587 * g + 0.114 * b;
        r = l3 + (r - l3) * sat;
        g = l3 + (g - l3) * sat;
        b = l3 + (b - l3) * sat;
      }

      // 步驟 6：8 色獨立 HSL 混色器
      if (useHSL) {
        [r, g, b] = applyHSLBands(r, g, b, activeBands);
      }

      // 步驟 7：高光奶油柔光 Bloom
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

      // 步驟 8：依濾鏡強度與原圖混合
      const oR = src[i] / 255;
      const oG = src[i + 1] / 255;
      const oB = src[i + 2] / 255;
      const mix = effectiveMix;

      work[i] = Math.round(Math.min(1, Math.max(0, oR * (1 - mix) + r * mix)) * 255);
      work[i + 1] = Math.round(Math.min(1, Math.max(0, oG * (1 - mix) + g * mix)) * 255);
      work[i + 2] = Math.round(Math.min(1, Math.max(0, oB * (1 - mix) + b * mix)) * 255);
      work[i + 3] = a;
    }

    // 步驟 9：高清細節銳化（3x3 Unsharp Mask）
    if (params.sharpen > 0.005) {
      const amount = params.sharpen * 1.25;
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
