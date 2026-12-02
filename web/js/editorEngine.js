/**
 * FlashCam G7 Pro Photo Editor & Practical AI Engine (Web)
 *
 * 涵蓋四大核心修圖引擎（純前端離線高速運行）：
 * 1. 基礎構圖：比例裁切、90°/自由旋轉拉正、翻轉、垂直/水平透視梯形校正（2D Homography）
 * 2. 局部微調與修復：污點／雜物移除（多尺度邊界擴散修補）、局部遮罩（天空／人臉／手繪／徑向／漸層）、人像五官微調（瘦臉／大眼）
 * 3. AI 一鍵去背與換背景：邊緣保護主體分離、手動筆刷修邊、透明 PNG / 電商純白 / 證件底色 / 漸層 / AI 景深虛化 / 自訂背景圖
 * 4. AI 擴圖（生成式邊緣延伸）：智慧比例外擴與方向性紋理融合填補
 */

export const CROP_RATIOS = [
  { id: 'original', label: '原比例', ratio: null },
  { id: '1:1', label: '1:1', ratio: 1 },
  { id: '3:4', label: '3:4', ratio: 3 / 4 },
  { id: '4:3', label: '4:3', ratio: 4 / 3 },
  { id: '4:5', label: '4:5', ratio: 4 / 5 },
  { id: '9:16', label: '9:16', ratio: 9 / 16 },
  { id: '16:9', label: '16:9', ratio: 16 / 9 },
];

export const BG_MODES = [
  { id: 'none', label: '原背景' },
  { id: 'transparent', label: '透明 PNG' },
  { id: 'white', label: '純白電商' },
  { id: 'idBlue', label: '證件藍' },
  { id: 'idRed', label: '證件紅' },
  { id: 'studioGray', label: '質感灰' },
  { id: 'gradientPink', label: '粉嫩漸層' },
  { id: 'bokeh', label: 'AI 景深虛化' },
  { id: 'custom', label: '自訂背景圖' },
];

export const OUTPAINT_PRESETS = [
  { id: 'none', label: '關閉' },
  { id: '1.2x', label: '外擴 1.2x' },
  { id: '1.35x', label: '外擴 1.35x' },
  { id: '1.5x', label: '外擴 1.5x' },
  { id: 'to1:1', label: '擴成 1:1' },
  { id: 'to3:4', label: '擴成 3:4' },
  { id: 'to4:5', label: '擴成 4:5' },
  { id: 'to9:16', label: '擴成 9:16' },
  { id: 'to16:9', label: '擴成 16:9' },
];

export function createDefaultEditorState() {
  return {
    geometry: {
      aspect: 'original',
      rotate90: 0,       // 0 | 90 | 180 | 270
      straighten: 0,     // -45 ~ +45 deg
      flipH: false,
      flipV: false,
      perspectiveV: 0,   // -40 ~ +40
      perspectiveH: 0,   // -40 ~ +40
    },
    heal: {
      brushSize: 0.045,  // normalized relative to min(w, h)
      strokes: [],       // [{ radius, points: [{x, y}] }]
    },
    localMask: {
      mode: 'none',      // 'none' | 'sky' | 'face' | 'brush' | 'radial' | 'linear'
      invert: false,
      showOverlay: false,
      feather: 0.5,      // 0.1 ~ 1.0
      brushSize: 0.08,
      strokes: [],       // [{ radius, points: [{x, y}] }]
      centerX: 0.5,      // radial / face override
      centerY: 0.42,
      radius: 0.34,
      linearSplit: 0.45, // linear top/bottom split
      exposure: 0.0,     // -1.5 ~ +1.5
      contrast: 0.0,     // -0.6 ~ +0.6
      temp: 0.0,         // -1.0 ~ +1.0
      saturation: 0.0,   // -1.0 ~ +1.0
      clarity: 0.0,      // 0.0 ~ +1.0
    },
    portraitAnchor: {
      customSet: false,
      x: 0.5,
      y: 0.36,
      size: 0.28,
    },
    bgRemoval: {
      enabled: false,
      engine: 'mediapipe', // 'isnet' | 'mediapipe' | 'fast'
      mode: 'transparent',
      sensitivity: 0.5,    // fast 引擎色彩靈敏度
      edgeShift: 0.0,      // -1.0 (內縮去白邊) ~ +1.0 (外擴補邊)
      feather: 0.25,       // 0 ~ 1 邊緣羽化
      bokehStrength: 0.65,
      showMaskOverlay: false, // 紅區遮罩檢視（方便放大修邊）
      customImage: null,
      aiMaskCanvas: null,  // 快取神經網路產出的主體 Alpha 遮罩
      aiMaskSig: '',       // 對應輸入圖尺寸與幾何簽名
      refineMode: 'none',  // 'none' | 'keep' | 'erase'
      refineBrushSize: 0.032,
      refineSoftness: 0.45,
      refineStrokes: [],   // [{ mode: 'keep'|'erase', radius, softness, points: [{x,y}] }]
      redoStrokes: [],     // 重做堆疊
    },
    outpaint: {
      preset: 'none',
    },
  };
}

export function hasGeometryChanges(geo) {
  if (!geo) return false;
  return (
    geo.aspect !== 'original' ||
    geo.rotate90 % 360 !== 0 ||
    Math.abs(geo.straighten) > 0.05 ||
    geo.flipH ||
    geo.flipV ||
    Math.abs(geo.perspectiveV) > 0.2 ||
    Math.abs(geo.perspectiveH) > 0.2
  );
}

export function hasLocalMaskEffect(lm) {
  if (!lm || lm.mode === 'none') return false;
  if (lm.showOverlay) return true;
  return (
    Math.abs(lm.exposure) > 0.01 ||
    Math.abs(lm.contrast) > 0.01 ||
    Math.abs(lm.temp) > 0.01 ||
    Math.abs(lm.saturation) > 0.01 ||
    Math.abs(lm.clarity) > 0.01
  );
}

// =========================================================================
// 1. 基礎構圖：裁切、旋轉、翻轉與透視校正 (2D Projective Homography)
// =========================================================================

function solveLinear8(A, b) {
  const n = 8;
  const M = A.map((row, i) => [...row, b[i]]);
  for (let col = 0; col < n; col++) {
    let pivot = col;
    for (let r = col + 1; r < n; r++) {
      if (Math.abs(M[r][col]) > Math.abs(M[pivot][col])) pivot = r;
    }
    if (Math.abs(M[pivot][col]) < 1e-10) return null;
    [M[col], M[pivot]] = [M[pivot], M[col]];
    const div = M[col][col];
    for (let j = col; j <= n; j++) M[col][j] /= div;
    for (let r = 0; r < n; r++) {
      if (r === col) continue;
      const factor = M[r][col];
      for (let j = col; j <= n; j++) M[r][j] -= factor * M[col][j];
    }
  }
  return M.map((row) => row[n]);
}

/**
 * 計算由目標四邊形 (dstPts) 映回來源四邊形 (srcPts) 的 3x3 單應矩陣
 */
function computeHomography(dstPts, srcPts) {
  const A = [];
  const b = [];
  for (let i = 0; i < 4; i++) {
    const [x, y] = dstPts[i];
    const [u, v] = srcPts[i];
    A.push([x, y, 1, 0, 0, 0, -u * x, -u * y]);
    b.push(u);
    A.push([0, 0, 0, x, y, 1, -v * x, -v * y]);
    b.push(v);
  }
  const h = solveLinear8(A, b);
  if (!h) return null;
  return [h[0], h[1], h[2], h[3], h[4], h[5], h[6], h[7], 1];
}

function applyPerspectiveWarp(canvas, perspV, perspH) {
  if (Math.abs(perspV) < 0.2 && Math.abs(perspH) < 0.2) return canvas;

  const w = canvas.width;
  const h = canvas.height;
  const srcCtx = canvas.getContext('2d', { willReadFrequently: true });
  const srcData = srcCtx.getImageData(0, 0, w, h).data;

  // 將 -40..+40 映射為安全的梯形內縮比例 (最大 0.24)
  const kv = (perspV / 40) * 0.22;
  const kh = (perspH / 40) * 0.22;

  // 在來源圖中選取梯形四個頂點，展開到目標矩形，確保輸出無黑邊！
  const topInset = kv > 0 ? kv : 0;
  const botInset = kv < 0 ? -kv : 0;
  const leftInset = kh > 0 ? kh : 0;
  const rightInset = kh < 0 ? -kh : 0;

  const srcPts = [
    [w * topInset, h * leftInset],                 // TL
    [w * (1 - topInset), h * rightInset],          // TR
    [w * (1 - botInset), h * (1 - rightInset)],    // BR
    [w * botInset, h * (1 - leftInset)],           // BL
  ];
  const dstPts = [
    [0, 0],
    [w - 1, 0],
    [w - 1, h - 1],
    [0, h - 1],
  ];

  const H = computeHomography(dstPts, srcPts);
  if (!H) return canvas;

  const out = document.createElement('canvas');
  out.width = w;
  out.height = h;
  const outCtx = out.getContext('2d');
  const outImg = outCtx.createImageData(w, h);
  const dst = outImg.data;

  const [h0, h1, h2, h3, h4, h5, h6, h7, h8] = H;
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const denom = h6 * x + h7 * y + h8;
      const sx = (h0 * x + h1 * y + h2) / denom;
      const sy = (h3 * x + h4 * y + h5) / denom;

      const x0 = Math.max(0, Math.min(w - 2, Math.floor(sx)));
      const y0 = Math.max(0, Math.min(h - 2, Math.floor(sy)));
      const fx = Math.max(0, Math.min(1, sx - x0));
      const fy = Math.max(0, Math.min(1, sy - y0));

      const i00 = (y0 * w + x0) * 4;
      const i10 = i00 + 4;
      const i01 = i00 + w * 4;
      const i11 = i01 + 4;

      const w00 = (1 - fx) * (1 - fy);
      const w10 = fx * (1 - fy);
      const w01 = (1 - fx) * fy;
      const w11 = fx * fy;

      const di = (y * w + x) * 4;
      dst[di] = srcData[i00] * w00 + srcData[i10] * w10 + srcData[i01] * w01 + srcData[i11] * w11;
      dst[di + 1] = srcData[i00 + 1] * w00 + srcData[i10 + 1] * w10 + srcData[i01 + 1] * w01 + srcData[i11 + 1] * w11;
      dst[di + 2] = srcData[i00 + 2] * w00 + srcData[i10 + 2] * w10 + srcData[i01 + 2] * w01 + srcData[i11 + 2] * w11;
      dst[di + 3] = srcData[i00 + 3] * w00 + srcData[i10 + 3] * w10 + srcData[i01 + 3] * w01 + srcData[i11 + 3] * w11;
    }
  }
  outCtx.putImageData(outImg, 0, 0);
  return out;
}

export function applyGeometryTransform(sourceCanvas, geo) {
  if (!hasGeometryChanges(geo)) return sourceCanvas;

  // 1. 90 度旋轉 + 水平/垂直翻轉
  const rot90 = ((geo.rotate90 % 360) + 360) % 360;
  const swap = rot90 === 90 || rot90 === 270;
  const step1 = document.createElement('canvas');
  step1.width = swap ? sourceCanvas.height : sourceCanvas.width;
  step1.height = swap ? sourceCanvas.width : sourceCanvas.height;
  const c1 = step1.getContext('2d');
  c1.imageSmoothingEnabled = true;
  c1.imageSmoothingQuality = 'high';
  c1.translate(step1.width * 0.5, step1.height * 0.5);
  c1.scale(geo.flipH ? -1 : 1, geo.flipV ? -1 : 1);
  c1.rotate((rot90 * Math.PI) / 180);
  c1.drawImage(sourceCanvas, -sourceCanvas.width * 0.5, -sourceCanvas.height * 0.5);

  // 2. 自由水平拉正（自動計算最大內接縮放倍率，確保無黑角）
  let step2 = step1;
  if (Math.abs(geo.straighten) > 0.05) {
    const rad = (geo.straighten * Math.PI) / 180;
    const absSin = Math.abs(Math.sin(rad));
    const absCos = Math.abs(Math.cos(rad));
    const w = step1.width;
    const h = step1.height;
    const scaleX = absCos + (h / w) * absSin;
    const scaleY = absCos + (w / h) * absSin;
    const zoom = Math.max(scaleX, scaleY);

    step2 = document.createElement('canvas');
    step2.width = w;
    step2.height = h;
    const c2 = step2.getContext('2d');
    c2.imageSmoothingEnabled = true;
    c2.imageSmoothingQuality = 'high';
    c2.translate(w * 0.5, h * 0.5);
    c2.rotate(rad);
    c2.scale(zoom, zoom);
    c2.drawImage(step1, -w * 0.5, -h * 0.5);
  }

  // 3. 透視梯形校正
  let step3 = applyPerspectiveWarp(step2, geo.perspectiveV, geo.perspectiveH);

  // 4. 目標比例裁切
  const ratioObj = CROP_RATIOS.find((r) => r.id === geo.aspect);
  if (ratioObj && ratioObj.ratio) {
    const w = step3.width;
    const h = step3.height;
    const cur = w / h;
    const target = ratioObj.ratio;
    if (Math.abs(cur - target) > 0.004) {
      let cw = w;
      let ch = h;
      if (cur > target) cw = Math.round(h * target);
      else ch = Math.round(w / target);
      const sx = Math.round((w - cw) * 0.5);
      const sy = Math.round((h - ch) * 0.5);

      const cropped = document.createElement('canvas');
      cropped.width = Math.max(1, cw);
      cropped.height = Math.max(1, ch);
      const cc = cropped.getContext('2d');
      cc.drawImage(step3, sx, sy, cw, ch, 0, 0, cw, ch);
      step3 = cropped;
    }
  }

  return step3;
}

// =========================================================================
// 2. 污點／雜物移除（多尺度邊界推進修補 + 微紋理融合）
// =========================================================================

export function applySpotRemoval(sourceCanvas, strokes) {
  if (!strokes || strokes.length === 0) return sourceCanvas;

  const w = sourceCanvas.width;
  const h = sourceCanvas.height;
  const out = document.createElement('canvas');
  out.width = w;
  out.height = h;
  const ctx = out.getContext('2d', { willReadFrequently: true });
  ctx.drawImage(sourceCanvas, 0, 0);

  // 在適中解析度運算修補遮罩並回貼高解析度區域，兼顧速度與自然邊緣
  const maxWork = 960;
  const scale = Math.min(1, maxWork / Math.max(w, h));
  const ww = Math.max(16, Math.round(w * scale));
  const wh = Math.max(16, Math.round(h * scale));

  const workCanvas = document.createElement('canvas');
  workCanvas.width = ww;
  workCanvas.height = wh;
  const wCtx = workCanvas.getContext('2d', { willReadFrequently: true });
  wCtx.drawImage(sourceCanvas, 0, 0, ww, wh);

  // 繪製使用者塗抹遮罩
  const maskCanvas = document.createElement('canvas');
  maskCanvas.width = ww;
  maskCanvas.height = wh;
  const mCtx = maskCanvas.getContext('2d', { willReadFrequently: true });
  mCtx.fillStyle = '#000';
  mCtx.fillRect(0, 0, ww, wh);
  mCtx.strokeStyle = '#fff';
  mCtx.fillStyle = '#fff';
  mCtx.lineCap = 'round';
  mCtx.lineJoin = 'round';

  const minDim = Math.min(ww, wh);
  for (const s of strokes) {
    if (!s.points || s.points.length === 0) continue;
    const rad = Math.max(2, s.radius * minDim);
    mCtx.lineWidth = rad * 2;
    if (s.points.length === 1) {
      mCtx.beginPath();
      mCtx.arc(s.points[0].x * ww, s.points[0].y * wh, rad, 0, Math.PI * 2);
      mCtx.fill();
    } else {
      mCtx.beginPath();
      mCtx.moveTo(s.points[0].x * ww, s.points[0].y * wh);
      for (let i = 1; i < s.points.length; i++) {
        mCtx.lineTo(s.points[i].x * ww, s.points[i].y * wh);
      }
      mCtx.stroke();
    }
  }

  const mData = mCtx.getImageData(0, 0, ww, wh).data;
  const imgData = wCtx.getImageData(0, 0, ww, wh);
  const px = imgData.data;

  // 建立未知區域集合 (1 = 待修補, 0 = 已知)
  const mask = new Uint8Array(ww * wh);
  let minX = ww;
  let minY = wh;
  let maxX = 0;
  let maxY = 0;
  let unknownCount = 0;

  for (let y = 0; y < wh; y++) {
    for (let x = 0; x < ww; x++) {
      const idx = y * ww + x;
      if (mData[idx * 4] > 127) {
        mask[idx] = 1;
        unknownCount++;
        if (x < minX) minX = x;
        if (y < minY) minY = y;
        if (x > maxX) maxX = x;
        if (y > maxY) maxY = y;
      }
    }
  }
  if (unknownCount === 0) return sourceCanvas;

  // 擴展 bounding box
  const pad = 12;
  minX = Math.max(1, minX - pad);
  minY = Math.max(1, minY - pad);
  maxX = Math.min(ww - 2, maxX + pad);
  maxY = Math.min(wh - 2, maxY + pad);

  // 儲存原始遮罩供後續平滑融合與顆粒感還原
  const origMask = new Uint8Array(mask);

  // 階段 A：由外而內洋蔥皮推進填補（使用 5x5 已知鄰居距離加權）
  const workingR = new Float32Array(ww * wh);
  const workingG = new Float32Array(ww * wh);
  const workingB = new Float32Array(ww * wh);
  for (let i = 0; i < ww * wh; i++) {
    workingR[i] = px[i * 4];
    workingG[i] = px[i * 4 + 1];
    workingB[i] = px[i * 4 + 2];
  }

  let remaining = unknownCount;
  let safety = 0;
  const maxIter = Math.max(ww, wh);
  const frontier = [];

  while (remaining > 0 && safety < maxIter) {
    safety++;
    frontier.length = 0;
    for (let y = minY; y <= maxY; y++) {
      const row = y * ww;
      for (let x = minX; x <= maxX; x++) {
        const idx = row + x;
        if (mask[idx] !== 1) continue;
        // 若四鄰居有任一已知像素，則屬於當前推進前緣
        if (
          mask[idx - 1] === 0 ||
          mask[idx + 1] === 0 ||
          mask[idx - ww] === 0 ||
          mask[idx + ww] === 0
        ) {
          frontier.push(idx);
        }
      }
    }
    if (frontier.length === 0) break;

    for (let f = 0; f < frontier.length; f++) {
      const idx = frontier[f];
      const x = idx % ww;
      const y = (idx - x) / ww;
      let sumR = 0;
      let sumG = 0;
      let sumB = 0;
      let sumW = 0;

      for (let dy = -2; dy <= 2; dy++) {
        const ny = y + dy;
        if (ny < 0 || ny >= wh) continue;
        for (let dx = -2; dx <= 2; dx++) {
          const nx = x + dx;
          if (nx < 0 || nx >= ww) continue;
          const nIdx = ny * ww + nx;
          if (mask[nIdx] === 0) {
            const wt = 1.0 / (dx * dx + dy * dy);
            sumR += workingR[nIdx] * wt;
            sumG += workingG[nIdx] * wt;
            sumB += workingB[nIdx] * wt;
            sumW += wt;
          }
        }
      }

      if (sumW > 0) {
        workingR[idx] = sumR / sumW;
        workingG[idx] = sumG / sumW;
        workingB[idx] = sumB / sumW;
      }
    }

    for (let f = 0; f < frontier.length; f++) {
      mask[frontier[f]] = 0;
    }
    remaining -= frontier.length;
  }

  // 階段 B：對修補區域做 10 輪拉普拉斯擴散平滑，消除推進接縫
  for (let pass = 0; pass < 10; pass++) {
    for (let y = minY; y <= maxY; y++) {
      const row = y * ww;
      for (let x = minX; x <= maxX; x++) {
        const idx = row + x;
        if (origMask[idx] !== 1) continue;
        workingR[idx] =
          (workingR[idx - 1] + workingR[idx + 1] + workingR[idx - ww] + workingR[idx + ww]) * 0.25;
        workingG[idx] =
          (workingG[idx - 1] + workingG[idx + 1] + workingG[idx - ww] + workingG[idx + ww]) * 0.25;
        workingB[idx] =
          (workingB[idx - 1] + workingB[idx + 1] + workingB[idx - ww] + workingB[idx + ww]) * 0.25;
      }
    }
  }

  // 估算周圍環境微雜訊標準差，讓修補區保留真實照片顆粒感而非塑膠平滑塊
  let noiseSum = 0;
  let noiseSamples = 0;
  for (let y = minY; y <= maxY; y += 2) {
    for (let x = minX; x <= maxX; x += 2) {
      const idx = y * ww + x;
      if (origMask[idx] === 0 && x > 1 && x < ww - 2) {
        const diff = Math.abs(px[idx * 4] - px[(idx - 1) * 4]);
        noiseSum += diff;
        noiseSamples++;
      }
    }
  }
  const grainAmp = Math.min(7, (noiseSamples > 0 ? noiseSum / noiseSamples : 2) * 0.55);

  for (let y = minY; y <= maxY; y++) {
    const row = y * ww;
    for (let x = minX; x <= maxX; x++) {
      const idx = row + x;
      if (origMask[idx] !== 1) continue;
      // 確定性偽隨機微紋理（不隨重繪閃爍）
      const hash = Math.sin(x * 12.9898 + y * 78.233) * 43758.5453;
      const noise = ((hash - Math.floor(hash)) - 0.5) * 2 * grainAmp;
      const pIdx = idx * 4;
      px[pIdx] = Math.max(0, Math.min(255, Math.round(workingR[idx] + noise)));
      px[pIdx + 1] = Math.max(0, Math.min(255, Math.round(workingG[idx] + noise)));
      px[pIdx + 2] = Math.max(0, Math.min(255, Math.round(workingB[idx] + noise)));
    }
  }
  wCtx.putImageData(imgData, 0, 0);

  // 建立柔和羽化遮罩將修補結果無縫貼回原始高解析度畫布
  const featherMask = document.createElement('canvas');
  featherMask.width = w;
  featherMask.height = h;
  const fCtx = featherMask.getContext('2d');
  fCtx.filter = `blur(${Math.max(2, Math.round(Math.min(w, h) * 0.004))}px)`;
  fCtx.drawImage(maskCanvas, 0, 0, w, h);

  const patchLayer = document.createElement('canvas');
  patchLayer.width = w;
  patchLayer.height = h;
  const pCtx = patchLayer.getContext('2d');
  pCtx.imageSmoothingEnabled = true;
  pCtx.imageSmoothingQuality = 'high';
  pCtx.drawImage(workCanvas, 0, 0, w, h);
  pCtx.globalCompositeOperation = 'destination-in';
  pCtx.drawImage(featherMask, 0, 0);

  ctx.drawImage(patchLayer, 0, 0);
  return out;
}

// =========================================================================
// 3. 人像五官微調（自然瘦臉 ＋ 大眼明眸局部形變）
// =========================================================================

export function detectAutoPortraitBox(canvas) {
  // 在縮小圖上估算膚色重心作為自動人臉位置（不依賴外部網路與特殊瀏覽器 API）
  const sw = 96;
  const sh = Math.max(48, Math.round((canvas.height / canvas.width) * sw));
  const tmp = document.createElement('canvas');
  tmp.width = sw;
  tmp.height = sh;
  const tCtx = tmp.getContext('2d', { willReadFrequently: true });
  tCtx.drawImage(canvas, 0, 0, sw, sh);
  const data = tCtx.getImageData(0, 0, sw, sh).data;

  let sumX = 0;
  let sumY = 0;
  let sumW = 0;
  for (let y = Math.floor(sh * 0.06); y < Math.floor(sh * 0.72); y++) {
    for (let x = Math.floor(sw * 0.14); x < Math.floor(sw * 0.86); x++) {
      const i = (y * sw + x) * 4;
      const r = data[i];
      const g = data[i + 1];
      const b = data[i + 2];
      if (r > 85 && g > 45 && b > 25 && r > g * 1.06 && r > b * 1.18 && (r - b) > 18 && r < 250) {
        // 偏向畫面中上部加權
        const centerPrior = 1 - Math.hypot((x / sw - 0.5) * 1.4, (y / sh - 0.35) * 1.4) * 0.5;
        const wt = Math.max(0.1, centerPrior);
        sumX += (x / sw) * wt;
        sumY += (y / sh) * wt;
        sumW += wt;
      }
    }
  }

  if (sumW < 25) {
    return { x: 0.5, y: 0.36, size: 0.28 };
  }
  const cx = Math.max(0.2, Math.min(0.8, sumX / sumW));
  const cy = Math.max(0.18, Math.min(0.68, sumY / sumW));
  const estSize = Math.max(0.18, Math.min(0.38, Math.sqrt(sumW / (sw * sh)) * 1.15));
  return { x: cx, y: cy, size: estSize };
}

export function applyPortraitWarp(sourceCanvas, faceSlim, eyeEnlarge, anchor) {
  if (faceSlim <= 0.01 && eyeEnlarge <= 0.01) return sourceCanvas;

  const w = sourceCanvas.width;
  const h = sourceCanvas.height;
  const minDim = Math.min(w, h);
  const box = anchor?.customSet ? anchor : detectAutoPortraitBox(sourceCanvas);

  const cx = box.x * w;
  const cy = box.y * h;
  const faceR = box.size * minDim;

  // 臉頰向內微收參數（左右臉頰向臉中心略微靠攏，保持自然下顎線）
  const leftCheekX = cx - faceR * 0.44;
  const rightCheekX = cx + faceR * 0.44;
  const cheekY = cy + faceR * 0.24;
  const cheekRadius = faceR * 0.52;
  const slimShift = faceSlim * faceR * 0.095;

  // 雙眼局部微幅放大參數
  const leftEyeX = cx - faceR * 0.22;
  const rightEyeX = cx + faceR * 0.22;
  const eyeY = cy - faceR * 0.08;
  const eyeRadius = faceR * 0.21;
  const eyeStrength = eyeEnlarge * 0.22;

  const srcCtx = sourceCanvas.getContext('2d', { willReadFrequently: true });
  const srcData = srcCtx.getImageData(0, 0, w, h).data;

  const out = document.createElement('canvas');
  out.width = w;
  out.height = h;
  const outCtx = out.getContext('2d');
  const outImg = outCtx.createImageData(w, h);
  const dst = outImg.data;
  dst.set(srcData);

  // 僅針對人臉影響邊界框做像素取樣，效能極高！
  const bx0 = Math.max(1, Math.floor(cx - faceR * 1.15));
  const bx1 = Math.min(w - 2, Math.ceil(cx + faceR * 1.15));
  const by0 = Math.max(1, Math.floor(cy - faceR * 0.95));
  const by1 = Math.min(h - 2, Math.ceil(cy + faceR * 1.05));

  for (let y = by0; y <= by1; y++) {
    for (let x = bx0; x <= bx1; x++) {
      let sx = x;
      let sy = y;

      // 瘦臉（逆向映射：目標向內縮 -> 來源向外取樣）
      if (slimShift > 0.2) {
        const dlx = x - leftCheekX;
        const dly = y - cheekY;
        const dL = Math.hypot(dlx, dly);
        if (dL < cheekRadius) {
          const t = 1 - dL / cheekRadius;
          const falloff = t * t * (3 - 2 * t);
          sx -= slimShift * falloff;
          sy -= slimShift * 0.16 * falloff;
        }

        const drx = x - rightCheekX;
        const dry = y - cheekY;
        const dR = Math.hypot(drx, dry);
        if (dR < cheekRadius) {
          const t = 1 - dR / cheekRadius;
          const falloff = t * t * (3 - 2 * t);
          sx += slimShift * falloff;
          sy -= slimShift * 0.16 * falloff;
        }
      }

      // 大眼（逆向映射：目標放大 -> 來源往眼中心內縮取樣）
      let eyeBrightBoost = 0;
      if (eyeStrength > 0.005) {
        const elx = sx - leftEyeX;
        const ely = sy - eyeY;
        const eL = Math.hypot(elx, ely);
        if (eL < eyeRadius) {
          const rNorm = eL / eyeRadius;
          const factor = 1 - eyeStrength * Math.pow(1 - rNorm * rNorm, 1.5);
          sx = leftEyeX + elx * factor;
          sy = eyeY + ely * factor;
          eyeBrightBoost = (1 - rNorm) * eyeEnlarge * 10;
        } else {
          const erx = sx - rightEyeX;
          const ery = sy - eyeY;
          const eR = Math.hypot(erx, ery);
          if (eR < eyeRadius) {
            const rNorm = eR / eyeRadius;
            const factor = 1 - eyeStrength * Math.pow(1 - rNorm * rNorm, 1.5);
            sx = rightEyeX + erx * factor;
            sy = eyeY + ery * factor;
            eyeBrightBoost = (1 - rNorm) * eyeEnlarge * 10;
          }
        }
      }

      if (sx === x && sy === y && eyeBrightBoost === 0) continue;

      const x0 = Math.max(0, Math.min(w - 2, Math.floor(sx)));
      const y0 = Math.max(0, Math.min(h - 2, Math.floor(sy)));
      const fx = Math.max(0, Math.min(1, sx - x0));
      const fy = Math.max(0, Math.min(1, sy - y0));

      const i00 = (y0 * w + x0) * 4;
      const i10 = i00 + 4;
      const i01 = i00 + w * 4;
      const i11 = i01 + 4;
      const w00 = (1 - fx) * (1 - fy);
      const w10 = fx * (1 - fy);
      const w01 = (1 - fx) * fy;
      const w11 = fx * fy;

      const di = (y * w + x) * 4;
      dst[di] = Math.min(255, srcData[i00] * w00 + srcData[i10] * w10 + srcData[i01] * w01 + srcData[i11] * w11 + eyeBrightBoost);
      dst[di + 1] = Math.min(255, srcData[i00 + 1] * w00 + srcData[i10 + 1] * w10 + srcData[i01 + 1] * w01 + srcData[i11 + 1] * w11 + eyeBrightBoost);
      dst[di + 2] = Math.min(255, srcData[i00 + 2] * w00 + srcData[i10 + 2] * w10 + srcData[i01 + 2] * w01 + srcData[i11 + 2] * w11 + eyeBrightBoost);
    }
  }

  outCtx.putImageData(outImg, 0, 0);
  return out;
}

// =========================================================================
// 4. 局部調整／遮罩（天空／人臉／手繪筆刷／徑向／線性漸層）
// =========================================================================

function buildLocalMask(canvas, lm) {
  const w = canvas.width;
  const h = canvas.height;
  const mask = new Float32Array(w * h);
  const feather = Math.max(0.08, lm.feather ?? 0.5);

  if (lm.mode === 'sky') {
    const ctx = canvas.getContext('2d', { willReadFrequently: true });
    const data = ctx.getImageData(0, 0, w, h).data;
    // 結合頂部位置先驗 + 天空色域（亮部／藍青色／低飽和雲層）
    for (let y = 0; y < h; y++) {
      const ny = y / h;
      // 越靠畫面頂部越容易為天空，超過 0.72 漸弱至 0
      const vertPrior = Math.max(0, Math.min(1, (0.72 - ny) / (0.35 + feather * 0.25)));
      if (vertPrior <= 0.001) continue;
      for (let x = 0; x < w; x++) {
        const i = (y * w + x) * 4;
        const r = data[i] / 255;
        const g = data[i + 1] / 255;
        const b = data[i + 2] / 255;
        const lum = 0.299 * r + 0.587 * g + 0.114 * b;
        const blueSky = b >= g * 0.92 && b >= r * 0.95 ? 1.0 : 0.4;
        const brightCloud = lum > 0.42 ? Math.min(1, (lum - 0.32) / 0.35) : 0.12;
        const skyScore = Math.max(blueSky * Math.min(1, lum * 2.1), brightCloud);
        mask[y * w + x] = Math.min(1, vertPrior * skyScore);
      }
    }
  } else if (lm.mode === 'face') {
    const box = detectAutoPortraitBox(canvas);
    const cx = box.x * w;
    const cy = box.y * h;
    const rx = box.size * Math.min(w, h) * 0.78;
    const ry = rx * 1.22;
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        const d = Math.hypot((x - cx) / rx, (y - cy) / ry);
        const edgeStart = Math.max(0.15, 1 - feather * 0.75);
        const m = d <= edgeStart ? 1 : d >= 1 + feather * 0.45 ? 0 : 1 - (d - edgeStart) / (1 + feather * 0.45 - edgeStart);
        mask[y * w + x] = m * m * (3 - 2 * m);
      }
    }
  } else if (lm.mode === 'radial') {
    const cx = lm.centerX * w;
    const cy = lm.centerY * h;
    const rad = Math.max(20, lm.radius * Math.min(w, h));
    const inner = rad * Math.max(0.1, 1 - feather * 0.85);
    const outer = rad * (1 + feather * 0.35);
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        const d = Math.hypot(x - cx, y - cy);
        const t = d <= inner ? 1 : d >= outer ? 0 : 1 - (d - inner) / Math.max(1, outer - inner);
        mask[y * w + x] = t * t * (3 - 2 * t);
      }
    }
  } else if (lm.mode === 'linear') {
    const splitY = lm.linearSplit * h;
    const band = Math.max(12, h * (0.1 + feather * 0.38));
    for (let y = 0; y < h; y++) {
      const t = Math.max(0, Math.min(1, (splitY + band * 0.5 - y) / band));
      const val = t * t * (3 - 2 * t);
      const row = y * w;
      for (let x = 0; x < w; x++) mask[row + x] = val;
    }
  } else if (lm.mode === 'brush') {
    const mc = document.createElement('canvas');
    mc.width = w;
    mc.height = h;
    const mCtx = mc.getContext('2d', { willReadFrequently: true });
    mCtx.fillStyle = '#000';
    mCtx.fillRect(0, 0, w, h);
    mCtx.filter = `blur(${Math.max(2, Math.round(Math.min(w, h) * 0.015 * feather))}px)`;
    mCtx.strokeStyle = '#fff';
    mCtx.fillStyle = '#fff';
    mCtx.lineCap = 'round';
    mCtx.lineJoin = 'round';
    const minDim = Math.min(w, h);
    for (const s of lm.strokes || []) {
      if (!s.points || s.points.length === 0) continue;
      const rad = Math.max(4, s.radius * minDim);
      mCtx.lineWidth = rad * 2;
      if (s.points.length === 1) {
        mCtx.beginPath();
        mCtx.arc(s.points[0].x * w, s.points[0].y * h, rad, 0, Math.PI * 2);
        mCtx.fill();
      } else {
        mCtx.beginPath();
        mCtx.moveTo(s.points[0].x * w, s.points[0].y * h);
        for (let i = 1; i < s.points.length; i++) {
          mCtx.lineTo(s.points[i].x * w, s.points[i].y * h);
        }
        mCtx.stroke();
      }
    }
    const md = mCtx.getImageData(0, 0, w, h).data;
    for (let i = 0; i < w * h; i++) mask[i] = md[i * 4] / 255;
  }

  if (lm.invert) {
    for (let i = 0; i < mask.length; i++) mask[i] = 1 - mask[i];
  }
  return mask;
}

export function applyLocalMaskAdjustment(sourceCanvas, lm) {
  if (!hasLocalMaskEffect(lm)) return sourceCanvas;

  const w = sourceCanvas.width;
  const h = sourceCanvas.height;
  const mask = buildLocalMask(sourceCanvas, lm);

  const out = document.createElement('canvas');
  out.width = w;
  out.height = h;
  const ctx = out.getContext('2d', { willReadFrequently: true });
  ctx.drawImage(sourceCanvas, 0, 0);

  const img = ctx.getImageData(0, 0, w, h);
  const px = img.data;

  // 若需要局部清晰度（Clarity），先建立輕量低頻圖計算局部微對比
  let blurPx = null;
  if (lm.clarity > 0.02) {
    const bc = document.createElement('canvas');
    bc.width = w;
    bc.height = h;
    const bCtx = bc.getContext('2d', { willReadFrequently: true });
    bCtx.filter = `blur(${Math.max(3, Math.round(Math.min(w, h) * 0.012))}px)`;
    bCtx.drawImage(sourceCanvas, 0, 0);
    blurPx = bCtx.getImageData(0, 0, w, h).data;
  }

  const expGain = Math.pow(2, lm.exposure * 0.8);
  const contrast = 1 + lm.contrast;
  const sat = 1 + lm.saturation;
  const rTemp = 1 + lm.temp * 0.22;
  const bTemp = 1 - lm.temp * 0.24;
  const clarityAmt = lm.clarity * 0.75;
  const showOverlay = Boolean(lm.showOverlay);

  for (let i = 0; i < w * h; i++) {
    const m = mask[i];
    if (m <= 0.002) continue;

    const p = i * 4;
    const or = px[p] / 255;
    const og = px[p + 1] / 255;
    const ob = px[p + 2] / 255;

    let r = or * expGain;
    let g = og * expGain;
    let b = ob * expGain;

    r *= rTemp;
    b *= bTemp;

    r = (r - 0.5) * contrast + 0.5;
    g = (g - 0.5) * contrast + 0.5;
    b = (b - 0.5) * contrast + 0.5;

    const lum = 0.299 * r + 0.587 * g + 0.114 * b;
    r = lum + (r - lum) * sat;
    g = lum + (g - lum) * sat;
    b = lum + (b - lum) * sat;

    if (blurPx && clarityAmt > 0.01) {
      r += (or - blurPx[p] / 255) * clarityAmt;
      g += (og - blurPx[p + 1] / 255) * clarityAmt;
      b += (ob - blurPx[p + 2] / 255) * clarityAmt;
    }

    let fr = or * (1 - m) + Math.min(1, Math.max(0, r)) * m;
    let fg = og * (1 - m) + Math.min(1, Math.max(0, g)) * m;
    let fb = ob * (1 - m) + Math.min(1, Math.max(0, b)) * m;

    if (showOverlay) {
      const ov = m * 0.42;
      fr = fr * (1 - ov) + 0.98 * ov;
      fg = fg * (1 - ov) + 0.24 * ov;
      fb = fb * (1 - ov) + 0.52 * ov;
    }

    px[p] = Math.round(Math.min(1, Math.max(0, fr)) * 255);
    px[p + 1] = Math.round(Math.min(1, Math.max(0, fg)) * 255);
    px[p + 2] = Math.round(Math.min(1, Math.max(0, fb)) * 255);
  }

  ctx.putImageData(img, 0, 0);
  return out;
}

// =========================================================================
// 5. 實用 AI：一鍵去背與換背景（支援 ISNet / MediaPipe 神經網路遮罩快取 ＋ 柔邊手繪修邊 ＋ 紅區預覽）
// =========================================================================

export function computeHeuristicSubjectMask(sourceCanvas, sensitivity = 0.5) {
  const w = sourceCanvas.width;
  const h = sourceCanvas.height;

  const maxWork = 384;
  const scale = Math.min(1, maxWork / Math.max(w, h));
  const ww = Math.max(32, Math.round(w * scale));
  const wh = Math.max(32, Math.round(h * scale));

  const work = document.createElement('canvas');
  work.width = ww;
  work.height = wh;
  const wCtx = work.getContext('2d', { willReadFrequently: true });
  wCtx.drawImage(sourceCanvas, 0, 0, ww, wh);
  const px = wCtx.getImageData(0, 0, ww, wh).data;

  const borderColors = [];
  const step = Math.max(1, Math.floor(Math.min(ww, wh) / 36));
  for (let x = 0; x < ww; x += step) {
    for (const y of [0, 1, wh - 2, wh - 1]) {
      const i = (y * ww + x) * 4;
      borderColors.push([px[i], px[i + 1], px[i + 2]]);
    }
  }
  for (let y = 0; y < wh; y += step) {
    for (const x of [0, 1, ww - 2, ww - 1]) {
      const i = (y * ww + x) * 4;
      borderColors.push([px[i], px[i + 1], px[i + 2]]);
    }
  }

  const centroids = [
    borderColors[0] || [255, 255, 255],
    borderColors[Math.floor(borderColors.length * 0.25)] || [200, 200, 200],
    borderColors[Math.floor(borderColors.length * 0.5)] || [128, 128, 128],
    borderColors[Math.floor(borderColors.length * 0.75)] || [64, 64, 64],
  ].map((c) => [...c]);

  for (let iter = 0; iter < 5; iter++) {
    const sums = centroids.map(() => [0, 0, 0, 0]);
    for (const c of borderColors) {
      let best = 0;
      let bestD = Infinity;
      for (let k = 0; k < centroids.length; k++) {
        const d =
          (c[0] - centroids[k][0]) ** 2 +
          (c[1] - centroids[k][1]) ** 2 +
          (c[2] - centroids[k][2]) ** 2;
        if (d < bestD) {
          bestD = d;
          best = k;
        }
      }
      sums[best][0] += c[0];
      sums[best][1] += c[1];
      sums[best][2] += c[2];
      sums[best][3] += 1;
    }
    for (let k = 0; k < centroids.length; k++) {
      if (sums[k][3] > 0) {
        centroids[k][0] = sums[k][0] / sums[k][3];
        centroids[k][1] = sums[k][1] / sums[k][3];
        centroids[k][2] = sums[k][2] / sums[k][3];
      }
    }
  }

  const distThresh = 24 + sensitivity * 78;
  const gradThresh = 26 + sensitivity * 32;

  const bgDist = new Float32Array(ww * wh);
  for (let i = 0; i < ww * wh; i++) {
    const r = px[i * 4];
    const g = px[i * 4 + 1];
    const b = px[i * 4 + 2];
    let minD = Infinity;
    for (let k = 0; k < centroids.length; k++) {
      const dr = r - centroids[k][0];
      const dg = g - centroids[k][1];
      const db = b - centroids[k][2];
      const d = Math.sqrt(dr * dr * 0.3 + dg * dg * 0.59 + db * db * 0.11) * 1.75;
      if (d < minD) minD = d;
    }
    bgDist[i] = minD;
  }

  const isBg = new Uint8Array(ww * wh);
  const visited = new Uint8Array(ww * wh);
  const queue = new Int32Array(ww * wh);
  let qHead = 0;
  let qTail = 0;

  const enqueue = (x, y) => {
    const idx = y * ww + x;
    if (visited[idx]) return;
    if (bgDist[idx] < distThresh * 1.15) {
      visited[idx] = 1;
      isBg[idx] = 1;
      queue[qTail++] = idx;
    }
  };

  for (let x = 0; x < ww; x++) {
    enqueue(x, 0);
    enqueue(x, wh - 1);
  }
  for (let y = 0; y < wh; y++) {
    enqueue(0, y);
    enqueue(ww - 1, y);
  }

  const dirs = [-1, 1, -ww, ww];
  while (qHead < qTail) {
    const cur = queue[qHead++];
    const cx = cur % ww;
    const cy = (cur - cx) / ww;
    const cr = px[cur * 4];
    const cg = px[cur * 4 + 1];
    const cb = px[cur * 4 + 2];

    for (let d = 0; d < 4; d++) {
      const nIdx = cur + dirs[d];
      if (nIdx < 0 || nIdx >= ww * wh || visited[nIdx]) continue;
      const nx = nIdx % ww;
      if (Math.abs(nx - cx) > 1) continue;
      const ny = (nIdx - nx) / ww;

      const centerDist = Math.hypot((nx / ww - 0.5) * 2, (ny / wh - 0.48) * 2);
      const localThresh = distThresh * (0.68 + Math.min(1, centerDist) * 0.45);

      const nr = px[nIdx * 4];
      const ng = px[nIdx * 4 + 1];
      const nb = px[nIdx * 4 + 2];
      const stepGrad =
        Math.sqrt((nr - cr) ** 2 * 0.3 + (ng - cg) ** 2 * 0.59 + (nb - cb) ** 2 * 0.11) * 1.75;

      if (bgDist[nIdx] < localThresh && stepGrad < gradThresh) {
        visited[nIdx] = 1;
        isBg[nIdx] = 1;
        queue[qTail++] = nIdx;
      }
    }
  }

  const alphaWork = new Float32Array(ww * wh);
  for (let i = 0; i < ww * wh; i++) {
    if (isBg[i]) {
      alphaWork[i] = 0;
    } else {
      const soft = Math.min(1, Math.max(0.15, (bgDist[i] - distThresh * 0.45) / (distThresh * 0.55)));
      alphaWork[i] = soft > 0.72 ? 1 : soft;
    }
  }

  const alphaClean = new Float32Array(alphaWork);
  for (let y = 1; y < wh - 1; y++) {
    for (let x = 1; x < ww - 1; x++) {
      const idx = y * ww + x;
      const avg =
        (alphaWork[idx - ww - 1] +
          alphaWork[idx - ww] +
          alphaWork[idx - ww + 1] +
          alphaWork[idx - 1] +
          alphaWork[idx] * 2 +
          alphaWork[idx + 1] +
          alphaWork[idx + ww - 1] +
          alphaWork[idx + ww] +
          alphaWork[idx + ww + 1]) /
        10;
      alphaClean[idx] = avg > 0.55 ? Math.min(1, avg * 1.35) : avg < 0.35 ? 0 : avg;
    }
  }

  const smallMask = document.createElement('canvas');
  smallMask.width = ww;
  smallMask.height = wh;
  const smCtx = smallMask.getContext('2d');
  const smImg = smCtx.createImageData(ww, wh);
  for (let i = 0; i < ww * wh; i++) {
    const v = Math.round(Math.min(1, Math.max(0, alphaClean[i])) * 255);
    smImg.data[i * 4] = 255;
    smImg.data[i * 4 + 1] = 255;
    smImg.data[i * 4 + 2] = 255;
    smImg.data[i * 4 + 3] = v;
  }
  smCtx.putImageData(smImg, 0, 0);

  const fullMask = document.createElement('canvas');
  fullMask.width = w;
  fullMask.height = h;
  const fmCtx = fullMask.getContext('2d');
  fmCtx.imageSmoothingEnabled = true;
  fmCtx.imageSmoothingQuality = 'high';
  fmCtx.drawImage(smallMask, 0, 0, w, h);
  return fullMask;
}

export function computeSubjectAlphaMask(sourceCanvas, bgState) {
  const w = sourceCanvas.width;
  const h = sourceCanvas.height;

  // 優先使用神經網路（ISNet / MediaPipe）快取的高精度遮罩；離線色域模式才使用備援
  const baseMask =
    bgState.aiMaskCanvas && bgState.engine !== 'fast'
      ? bgState.aiMaskCanvas
      : computeHeuristicSubjectMask(sourceCanvas, bgState.sensitivity ?? 0.5);

  const fullMask = document.createElement('canvas');
  fullMask.width = w;
  fullMask.height = h;
  const fmCtx = fullMask.getContext('2d', { willReadFrequently: true });
  fmCtx.imageSmoothingEnabled = true;
  fmCtx.imageSmoothingQuality = 'high';

  const featherVal = bgState.feather ?? 0.25;
  const edgeShift = bgState.edgeShift ?? 0;

  if (featherVal > 0.01 || Math.abs(edgeShift) > 0.02) {
    const blurPx = Math.max(
      0.8,
      Math.min(w, h) * (0.004 * featherVal + Math.abs(edgeShift) * 0.0045)
    );
    fmCtx.filter = `blur(${blurPx.toFixed(2)}px)`;
    fmCtx.drawImage(baseMask, 0, 0, w, h);
    fmCtx.filter = 'none';

    // 邊緣內縮（去白邊）或外擴（補髮絲邊緣）
    if (Math.abs(edgeShift) > 0.02) {
      const img = fmCtx.getImageData(0, 0, w, h);
      const px = img.data;
      // edgeShift < 0 -> 提高門檻內縮；edgeShift > 0 -> 降低門檻外擴
      const bias = edgeShift * 0.42;
      const gain = 1.0 + Math.abs(edgeShift) * 1.4;
      for (let i = 3; i < px.length; i += 4) {
        const a = px[i] / 255;
        const shifted = (a - 0.5 + bias) * gain + 0.5;
        px[i] = Math.round(Math.max(0, Math.min(1, shifted)) * 255);
      }
      fmCtx.putImageData(img, 0, 0);
    }
  } else {
    fmCtx.drawImage(baseMask, 0, 0, w, h);
  }

  // 套用使用者放大手繪精修筆刷（支援柔邊羽化，＋保留主體 / －擦除背景）
  if (bgState.refineStrokes && bgState.refineStrokes.length > 0) {
    const minDim = Math.min(w, h);
    const strokeLayer = document.createElement('canvas');
    strokeLayer.width = w;
    strokeLayer.height = h;
    const sCtx = strokeLayer.getContext('2d');

    for (const s of bgState.refineStrokes) {
      if (!s.points || s.points.length === 0) continue;
      const rad = Math.max(2, s.radius * minDim);
      const soft = s.softness ?? 0.45;
      const blurR = soft > 0.02 ? Math.max(0.8, rad * soft * 0.72) : 0;

      sCtx.clearRect(0, 0, w, h);
      sCtx.save();
      if (blurR > 0) sCtx.filter = `blur(${blurR.toFixed(2)}px)`;
      sCtx.lineCap = 'round';
      sCtx.lineJoin = 'round';
      sCtx.lineWidth = rad * 2;
      sCtx.strokeStyle = '#ffffff';
      sCtx.fillStyle = '#ffffff';

      if (s.points.length === 1) {
        sCtx.beginPath();
        sCtx.arc(s.points[0].x * w, s.points[0].y * h, rad, 0, Math.PI * 2);
        sCtx.fill();
      } else {
        sCtx.beginPath();
        sCtx.moveTo(s.points[0].x * w, s.points[0].y * h);
        for (let i = 1; i < s.points.length; i++) {
          sCtx.lineTo(s.points[i].x * w, s.points[i].y * h);
        }
        sCtx.stroke();
      }
      sCtx.restore();

      fmCtx.save();
      fmCtx.globalCompositeOperation = s.mode === 'keep' ? 'source-over' : 'destination-out';
      fmCtx.drawImage(strokeLayer, 0, 0);
      fmCtx.restore();
    }
  }

  return fullMask;
}

export function applyBackgroundReplacement(sourceCanvas, bgState, options = { allowOverlay: true }) {
  if (!bgState || !bgState.enabled || bgState.mode === 'none') return sourceCanvas;

  const w = sourceCanvas.width;
  const h = sourceCanvas.height;
  const maskCanvas = computeSubjectAlphaMask(sourceCanvas, bgState);

  // 紅區遮罩檢視模式（Rubylith：清楚對比原圖與被移除區域，最適合放大 4x 精細修邊！）
  if (options.allowOverlay && bgState.showMaskOverlay) {
    const out = document.createElement('canvas');
    out.width = w;
    out.height = h;
    const ctx = out.getContext('2d');
    ctx.drawImage(sourceCanvas, 0, 0);

    // 建立反轉遮罩（背景處為不透明紅，前景處透明）
    const redLayer = document.createElement('canvas');
    redLayer.width = w;
    redLayer.height = h;
    const rCtx = redLayer.getContext('2d');
    rCtx.fillStyle = 'rgba(255, 45, 95, 0.56)';
    rCtx.fillRect(0, 0, w, h);
    rCtx.globalCompositeOperation = 'destination-out';
    rCtx.drawImage(maskCanvas, 0, 0);

    ctx.drawImage(redLayer, 0, 0);
    return out;
  }

  // 建立已去背的前景圖層
  const fgCanvas = document.createElement('canvas');
  fgCanvas.width = w;
  fgCanvas.height = h;
  const fgCtx = fgCanvas.getContext('2d');
  fgCtx.drawImage(sourceCanvas, 0, 0);
  fgCtx.globalCompositeOperation = 'destination-in';
  fgCtx.drawImage(maskCanvas, 0, 0);

  if (bgState.mode === 'transparent') {
    return fgCanvas;
  }

  const out = document.createElement('canvas');
  out.width = w;
  out.height = h;
  const ctx = out.getContext('2d');

  if (bgState.mode === 'white') {
    ctx.fillStyle = '#ffffff';
    ctx.fillRect(0, 0, w, h);
  } else if (bgState.mode === 'idBlue') {
    const grad = ctx.createLinearGradient(0, 0, 0, h);
    grad.addColorStop(0, '#4a90d9');
    grad.addColorStop(1, '#2b6cb0');
    ctx.fillStyle = grad;
    ctx.fillRect(0, 0, w, h);
  } else if (bgState.mode === 'idRed') {
    const grad = ctx.createLinearGradient(0, 0, 0, h);
    grad.addColorStop(0, '#d9383a');
    grad.addColorStop(1, '#a91d22');
    ctx.fillStyle = grad;
    ctx.fillRect(0, 0, w, h);
  } else if (bgState.mode === 'studioGray') {
    const grad = ctx.createRadialGradient(
      w * 0.5,
      h * 0.4,
      Math.min(w, h) * 0.1,
      w * 0.5,
      h * 0.5,
      Math.max(w, h) * 0.75
    );
    grad.addColorStop(0, '#e5e7ec');
    grad.addColorStop(1, '#9aa0ac');
    ctx.fillStyle = grad;
    ctx.fillRect(0, 0, w, h);
  } else if (bgState.mode === 'gradientPink') {
    const grad = ctx.createLinearGradient(0, 0, w, h);
    grad.addColorStop(0, '#ffd6e7');
    grad.addColorStop(0.5, '#f5c2d7');
    grad.addColorStop(1, '#d8e2ff');
    ctx.fillStyle = grad;
    ctx.fillRect(0, 0, w, h);
  } else if (bgState.mode === 'bokeh') {
    const blurR = Math.max(4, Math.round(Math.min(w, h) * (0.012 + (bgState.bokehStrength ?? 0.65) * 0.028)));
    ctx.save();
    ctx.filter = `blur(${blurR}px)`;
    const pad = blurR * 2;
    ctx.drawImage(sourceCanvas, -pad, -pad, w + pad * 2, h + pad * 2);
    ctx.restore();
  } else if (bgState.mode === 'custom' && bgState.customImage) {
    const bgImg = bgState.customImage;
    const bw = bgImg.naturalWidth || bgImg.width;
    const bh = bgImg.naturalHeight || bgImg.height;
    const scale = Math.max(w / bw, h / bh);
    const dw = bw * scale;
    const dh = bh * scale;
    ctx.drawImage(bgImg, (w - dw) * 0.5, (h - dh) * 0.5, dw, dh);
  } else {
    ctx.fillStyle = '#ffffff';
    ctx.fillRect(0, 0, w, h);
  }

  ctx.drawImage(fgCanvas, 0, 0);
  return out;
}

// =========================================================================
// 6. 實用 AI：AI 擴圖（生成式邊緣延伸與無縫紋理填充）
// =========================================================================

function computeOutpaintDimensions(w, h, preset) {
  if (!preset || preset === 'none') return null;

  if (preset === '1.2x' || preset === '1.35x' || preset === '1.5x') {
    const factor = parseFloat(preset);
    const nw = Math.round(w * factor);
    const nh = Math.round(h * factor);
    return {
      newW: nw,
      newH: nh,
      offsetX: Math.round((nw - w) * 0.5),
      offsetY: Math.round((nh - h) * 0.5),
    };
  }

  const ratioMap = {
    'to1:1': 1,
    'to3:4': 3 / 4,
    'to4:5': 4 / 5,
    'to9:16': 9 / 16,
    'to16:9': 16 / 9,
  };
  const targetRatio = ratioMap[preset];
  if (!targetRatio) return null;

  const cur = w / h;
  let nw = w;
  let nh = h;
  if (cur < targetRatio) {
    // 畫面太窄 -> 向左右外擴
    nw = Math.round(h * targetRatio);
  } else if (cur > targetRatio) {
    // 畫面太扁 -> 向上下外擴
    nh = Math.round(w / targetRatio);
  } else {
    // 比例相同則自動微擴 1.18x
    nw = Math.round(w * 1.18);
    nh = Math.round(h * 1.18);
  }
  return {
    newW: nw,
    newH: nh,
    offsetX: Math.round((nw - w) * 0.5),
    offsetY: Math.round((nh - h) * 0.5),
  };
}

export function applyAIOutpaint(sourceCanvas, preset) {
  const dims = computeOutpaintDimensions(sourceCanvas.width, sourceCanvas.height, preset);
  if (!dims) return sourceCanvas;

  const w = sourceCanvas.width;
  const h = sourceCanvas.height;
  // 控制最大輸出邊長以維持流暢與防 OOM
  const maxOut = 2600;
  const cap = Math.min(1, maxOut / Math.max(dims.newW, dims.newH));
  const outW = Math.max(16, Math.round(dims.newW * cap));
  const outH = Math.max(16, Math.round(dims.newH * cap));
  const innerW = Math.max(8, Math.round(w * cap));
  const innerH = Math.max(8, Math.round(h * cap));
  const ox = Math.round((outW - innerW) * 0.5);
  const oy = Math.round((outH - innerH) * 0.5);

  // 準備縮放後的原圖
  const inner = document.createElement('canvas');
  inner.width = innerW;
  inner.height = innerH;
  const iCtx = inner.getContext('2d', { willReadFrequently: true });
  iCtx.imageSmoothingEnabled = true;
  iCtx.imageSmoothingQuality = 'high';
  iCtx.drawImage(sourceCanvas, 0, 0, innerW, innerH);
  const srcPx = iCtx.getImageData(0, 0, innerW, innerH).data;

  // 建立低頻結構層（柔和過渡顏色與光影走勢）
  const softCanvas = document.createElement('canvas');
  softCanvas.width = outW;
  softCanvas.height = outH;
  const sCtx = softCanvas.getContext('2d', { willReadFrequently: true });
  sCtx.filter = `blur(${Math.max(10, Math.round(Math.min(outW, outH) * 0.028))}px)`;
  sCtx.drawImage(inner, -outW * 0.08, -outH * 0.08, outW * 1.16, outH * 1.16);
  sCtx.filter = 'none';
  const softPx = sCtx.getImageData(0, 0, outW, outH).data;

  // 階段 1：結構感知鏡像延拓 + 距離平滑衰減混合 + 高頻微紋理合成
  const out = document.createElement('canvas');
  out.width = outW;
  out.height = outH;
  const oCtx = out.getContext('2d');
  const outImg = oCtx.createImageData(outW, outH);
  const dst = outImg.data;

  const mirrorCoord = (v, limit) => {
    if (v >= 0 && v < limit) return v;
    let m = v;
    while (m < 0 || m >= limit) {
      if (m < 0) m = -m;
      if (m >= limit) m = 2 * limit - 1 - m;
    }
    return Math.max(0, Math.min(limit - 1, m));
  };

  // 建立平滑背景延伸
  for (let y = 0; y < outH; y++) {
    const iy = y - oy;
    const distY = iy < 0 ? -iy : iy >= innerH ? iy - (innerH - 1) : 0;
    const clampY = Math.max(0, Math.min(innerH - 1, iy));

    for (let x = 0; x < outW; x++) {
      const ix = x - ox;
      const distX = ix < 0 ? -ix : ix >= innerW ? ix - (innerW - 1) : 0;
      const oIdx = (y * outW + x) * 4;

      if (distX === 0 && distY === 0) {
        const sIdx = (iy * innerW + ix) * 4;
        dst[oIdx] = srcPx[sIdx];
        dst[oIdx + 1] = srcPx[sIdx + 1];
        dst[oIdx + 2] = srcPx[sIdx + 2];
        dst[oIdx + 3] = srcPx[sIdx + 3];
        continue;
      }

      const clampX = Math.max(0, Math.min(innerW - 1, ix));
      // 邊緣像素基準色
      const edgeIdx = (clampY * innerW + clampX) * 4;
      // 鏡像紋理取樣（搭配微妙波浪偏移避免生硬對稱感）
      const dist = Math.hypot(distX, distY);
      const wave = Math.sin(x * 0.045 + y * 0.035) * Math.min(8, dist * 0.12);
      const mx = mirrorCoord(Math.round(ix + (distX > 0 ? wave * 0.6 : wave)), innerW);
      const my = mirrorCoord(Math.round(iy + (distY > 0 ? wave * 0.6 : wave)), innerH);
      const mirIdx = (my * innerW + mx) * 4;

      const maxPad = Math.max(16, Math.max(ox, oy));
      const t = Math.min(1, dist / (maxPad * 0.92));
      const smoothT = t * t * (3 - 2 * t);

      // 近邊緣偏向鏡像細節 + 邊緣延續，遠邊緣平滑過渡到低頻氛圍色 + 微顆粒
      const edgeW = (1 - smoothT) * 0.42;
      const mirW = (1 - smoothT * 0.65) * 0.46;
      const softW = 1 - edgeW - mirW;

      const hash = Math.sin(x * 12.9898 + y * 78.233) * 43758.5453;
      const grain = ((hash - Math.floor(hash)) - 0.5) * 7 * smoothT;

      dst[oIdx] = Math.max(0, Math.min(255, Math.round(srcPx[edgeIdx] * edgeW + srcPx[mirIdx] * mirW + softPx[oIdx] * softW + grain)));
      dst[oIdx + 1] = Math.max(0, Math.min(255, Math.round(srcPx[edgeIdx + 1] * edgeW + srcPx[mirIdx + 1] * mirW + softPx[oIdx + 1] * softW + grain)));
      dst[oIdx + 2] = Math.max(0, Math.min(255, Math.round(srcPx[edgeIdx + 2] * edgeW + srcPx[mirIdx + 2] * mirW + softPx[oIdx + 2] * softW + grain)));
      dst[oIdx + 3] = 255;
    }
  }
  oCtx.putImageData(outImg, 0, 0);

  // 階段 2：對外擴區輕微柔化消除鏡像高頻重複，再將清晰原圖以 6px 羽化邊界無縫貼回正中央
  const blurOut = document.createElement('canvas');
  blurOut.width = outW;
  blurOut.height = outH;
  const bCtx = blurOut.getContext('2d');
  bCtx.filter = `blur(${Math.max(3, Math.round(Math.min(outW, outH) * 0.008))}px)`;
  bCtx.drawImage(out, 0, 0);
  bCtx.filter = 'none';

  // 建立原圖中央羽化貼圖
  const feather = Math.max(4, Math.round(Math.min(innerW, innerH) * 0.015));
  const innerMask = document.createElement('canvas');
  innerMask.width = innerW;
  innerMask.height = innerH;
  const imCtx = innerMask.getContext('2d');
  imCtx.fillStyle = '#fff';
  imCtx.filter = `blur(${feather}px)`;
  imCtx.fillRect(feather, feather, innerW - feather * 2, innerH - feather * 2);

  const featheredInner = document.createElement('canvas');
  featheredInner.width = innerW;
  featheredInner.height = innerH;
  const fiCtx = featheredInner.getContext('2d');
  fiCtx.drawImage(inner, 0, 0);
  fiCtx.globalCompositeOperation = 'destination-in';
  fiCtx.drawImage(innerMask, 0, 0);

  // 先混合 65% 柔化外擴 + 35% 細節外擴，再疊上羽化原圖
  const finalCanvas = document.createElement('canvas');
  finalCanvas.width = outW;
  finalCanvas.height = outH;
  const fCtx = finalCanvas.getContext('2d');
  fCtx.drawImage(out, 0, 0);
  fCtx.globalAlpha = 0.58;
  fCtx.drawImage(blurOut, 0, 0);
  fCtx.globalAlpha = 1.0;
  fCtx.drawImage(featheredInner, ox, oy);

  return finalCanvas;
}
