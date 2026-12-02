import {
  BUILTIN_PRESETS,
  CustomPresetManager,
  applyHighResFilterPipeline,
  formatCCDDate,
  renderLivePreviewFrame,
} from './filters.js';
import { RealESRGANWebEngine } from './realesrgan.js';

const ASPECT_MODES = [
  { id: '3:4', className: 'ratio-3x4', ratio: 3 / 4 },
  { id: '1:1', className: 'ratio-1x1', ratio: 1 },
  { id: '9:16', className: 'ratio-9x16', ratio: 9 / 16 },
];

const TIMER_MODES = [0, 3, 10];
const SCREEN_FLASH_MODES = [
  { id: 'pink', label: '柔光:粉', cls: 'pink' },
  { id: 'white', label: '柔光:白', cls: 'white' },
  { id: 'off', label: '柔光:關', cls: '' },
];

const customStore = new CustomPresetManager();
const aiEngine = new RealESRGANWebEngine();

const state = {
  activeTab: 'camera',
  stream: null,
  isFrontCamera: false,
  zoom: 1.0,
  evBias: 0.0,
  aspectIndex: 0,
  timerIndex: 0,
  screenFlashIndex: 0,
  showGrid: false,
  showTune: false,
  isFaceTracking: true,
  isDateStamp: false,
  autoAI: false,
  isComparingOriginal: false,
  isCountingDown: false,
  countdownTimerId: null,
  activePresetId: BUILTIN_PRESETS[0].id,
  activePresetName: BUILTIN_PRESETS[0].name,
  params: { ...BUILTIN_PRESETS[0].params },
  lastCapturedCanvas: null,

  // AI Studio state
  studioSourceCanvas: null,
  studioResultCanvas: null,
  studioMode: 'upscale2x',
  studioProcessing: false,
  compareSplit: 0.5,
};

// DOM References
const el = {
  tabCamera: document.getElementById('tabCamera'),
  tabStudio: document.getElementById('tabStudio'),
  cameraView: document.getElementById('cameraView'),
  studioView: document.getElementById('studioView'),

  btnScreenFlash: document.getElementById('btnScreenFlash'),
  labelScreenFlash: document.getElementById('labelScreenFlash'),
  btnTimer: document.getElementById('btnTimer'),
  labelTimer: document.getElementById('labelTimer'),
  btnAspect: document.getElementById('btnAspect'),
  btnGrid: document.getElementById('btnGrid'),
  btnTune: document.getElementById('btnTune'),

  viewportWrap: document.getElementById('viewportWrap'),
  video: document.getElementById('cameraVideo'),
  previewCanvas: document.getElementById('previewCanvas'),
  cameraPlaceholder: document.getElementById('cameraPlaceholder'),
  cameraPlaceholderText: document.getElementById('cameraPlaceholderText'),
  btnStartCamera: document.getElementById('btnStartCamera'),
  gridOverlay: document.getElementById('gridOverlay'),
  faceBoxesLayer: document.getElementById('faceBoxesLayer'),
  focusRing: document.getElementById('focusRing'),
  ccdPreviewStamp: document.getElementById('ccdPreviewStamp'),
  compareBadge: document.getElementById('compareBadge'),
  countdownOverlay: document.getElementById('countdownOverlay'),
  countdownNumber: document.getElementById('countdownNumber'),

  btnAutoAI: document.getElementById('btnAutoAI'),
  zoomBtns: Array.from(document.querySelectorAll('.zoom-btn')),
  btnCompareHold: document.getElementById('btnCompareHold'),

  tunePanel: document.getElementById('tunePanel'),
  btnToggleFace: document.getElementById('btnToggleFace'),
  btnToggleDate: document.getElementById('btnToggleDate'),
  btnSavePreset: document.getElementById('btnSavePreset'),
  btnResetParams: document.getElementById('btnResetParams'),

  slIntensity: document.getElementById('slIntensity'),
  valIntensity: document.getElementById('valIntensity'),
  slSkinSmooth: document.getElementById('slSkinSmooth'),
  valSkinSmooth: document.getElementById('valSkinSmooth'),
  slSharpen: document.getElementById('slSharpen'),
  valSharpen: document.getElementById('valSharpen'),
  slBloom: document.getElementById('slBloom'),
  valBloom: document.getElementById('valBloom'),
  slExposure: document.getElementById('slExposure'),
  valExposure: document.getElementById('valExposure'),
  slEvBias: document.getElementById('slEvBias'),
  valEvBias: document.getElementById('valEvBias'),

  presetStrip: document.getElementById('presetStrip'),
  btnLastThumb: document.getElementById('btnLastThumb'),
  lastThumbImg: document.getElementById('lastThumbImg'),
  lastThumbIcon: document.getElementById('lastThumbIcon'),
  btnShutter: document.getElementById('btnShutter'),
  btnFlipCamera: document.getElementById('btnFlipCamera'),

  // Studio
  engineDot: document.getElementById('engineDot'),
  engineLabel: document.getElementById('engineLabel'),
  studioDimLabel: document.getElementById('studioDimLabel'),
  studioEmpty: document.getElementById('studioEmpty'),
  studioFileInput: document.getElementById('studioFileInput'),
  studioFileInput2: document.getElementById('studioFileInput2'),
  studioSingleCanvas: document.getElementById('studioSingleCanvas'),
  compareContainer: document.getElementById('compareContainer'),
  compareBeforeCanvas: document.getElementById('compareBeforeCanvas'),
  compareAfterCanvas: document.getElementById('compareAfterCanvas'),
  compareBeforeClip: document.getElementById('compareBeforeClip'),
  compareDivider: document.getElementById('compareDivider'),
  studioProgressWrap: document.getElementById('studioProgressWrap'),
  studioProgressMsg: document.getElementById('studioProgressMsg'),
  studioProgressPct: document.getElementById('studioProgressPct'),
  studioProgressFill: document.getElementById('studioProgressFill'),
  studioPresetName: document.getElementById('studioPresetName'),
  aiModeBtns: Array.from(document.querySelectorAll('.ai-mode-btn')),
  chkStudioFilter: document.getElementById('chkStudioFilter'),
  chkStudioDate: document.getElementById('chkStudioDate'),
  btnRunAI: document.getElementById('btnRunAI'),
  btnSaveStudio: document.getElementById('btnSaveStudio'),

  // Overlays & Modal
  screenFlashOverlay: document.getElementById('screenFlashOverlay'),
  shutterFlashOverlay: document.getElementById('shutterFlashOverlay'),
  toast: document.getElementById('toast'),
  savePresetModal: document.getElementById('savePresetModal'),
  inputPresetName: document.getElementById('inputPresetName'),
  btnCancelModal: document.getElementById('btnCancelModal'),
  btnConfirmModal: document.getElementById('btnConfirmModal'),
};

let toastTimer = null;
function showToast(msg) {
  el.toast.textContent = msg;
  el.toast.classList.remove('hidden');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.toast.classList.add('hidden'), 2400);
}

// ==================== Mode Switching ====================
function switchTab(tab) {
  state.activeTab = tab;
  const isCamera = tab === 'camera';
  el.tabCamera.classList.toggle('active', isCamera);
  el.tabStudio.classList.toggle('active', !isCamera);
  el.cameraView.classList.toggle('active', isCamera);
  el.studioView.classList.toggle('active', !isCamera);
  el.studioPresetName.textContent = state.activePresetName;
  el.chkStudioDate.checked = state.isDateStamp;
  updateEngineBadge();
}

el.tabCamera.addEventListener('click', () => switchTab('camera'));
el.tabStudio.addEventListener('click', () => switchTab('studio'));

// ==================== Camera Lifecycle ====================
async function startCamera() {
  if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
    el.cameraPlaceholderText.textContent = '此瀏覽器或非 HTTPS 環境不支援鏡頭串流，請部署至 GitHub Pages (HTTPS) 或切換到「AI 修復工作坊」直接匯入照片。';
    showToast('請使用 HTTPS 網址開啟相機');
    return;
  }

  stopCamera();

  try {
    const constraints = {
      audio: false,
      video: {
        facingMode: state.isFrontCamera ? 'user' : 'environment',
        width: { ideal: 1920 },
        height: { ideal: 1440 },
      },
    };
    const stream = await navigator.mediaDevices.getUserMedia(constraints);
    state.stream = stream;
    el.video.srcObject = stream;
    await el.video.play();
    el.cameraPlaceholder.classList.add('hidden');
    showToast(state.isFrontCamera ? '已切換前鏡頭' : '已開啟後鏡頭');
  } catch (err) {
    console.error(err);
    el.cameraPlaceholderText.textContent = '無法存取相機（請允許相機權限），或直接切換到「AI 修復工作坊」修圖。';
    showToast('相機權限未開啟');
  }
}

function stopCamera() {
  if (state.stream) {
    state.stream.getTracks().forEach((t) => t.stop());
    state.stream = null;
  }
}

el.btnStartCamera.addEventListener('click', startCamera);
el.btnFlipCamera.addEventListener('click', () => {
  state.isFrontCamera = !state.isFrontCamera;
  startCamera();
});

// ==================== Live Preview Loop & Optional FaceDetector ====================
const previewCtx = el.previewCanvas.getContext('2d');
let faceDetector = null;
let lastFaceCheck = 0;

if ('FaceDetector' in window) {
  try {
    faceDetector = new window.FaceDetector({ fastMode: true, maxDetectedFaces: 3 });
  } catch {
    faceDetector = null;
  }
}

function renderLoop(ts) {
  if (state.activeTab === 'camera' && state.stream && el.video.readyState >= 2) {
    const rect = el.viewportWrap.getBoundingClientRect();
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const targetW = Math.max(300, Math.round(rect.width * dpr));
    const targetH = Math.max(300, Math.round(rect.height * dpr));

    if (el.previewCanvas.width !== targetW || el.previewCanvas.height !== targetH) {
      el.previewCanvas.width = targetW;
      el.previewCanvas.height = targetH;
    }

    renderLivePreviewFrame(previewCtx, el.video, targetW, targetH, {
      params: state.params,
      evBias: state.evBias,
      bypass: state.isComparingOriginal,
      mirror: state.isFrontCamera,
      zoom: state.zoom,
    });

    if (state.isFaceTracking && faceDetector && ts - lastFaceCheck > 380) {
      lastFaceCheck = ts;
      detectFaces(el.previewCanvas);
    } else if (!state.isFaceTracking && el.faceBoxesLayer.childElementCount > 0) {
      el.faceBoxesLayer.innerHTML = '';
    }
  }
  requestAnimationFrame(renderLoop);
}

async function detectFaces(canvas) {
  try {
    const faces = await faceDetector.detect(canvas);
    el.faceBoxesLayer.innerHTML = '';
    for (const face of faces) {
      const b = face.boundingBox;
      const box = document.createElement('div');
      box.className = 'face-box';
      box.style.left = `${(b.x / canvas.width) * 100}%`;
      box.style.top = `${(b.y / canvas.height) * 100}%`;
      box.style.width = `${(b.width / canvas.width) * 100}%`;
      box.style.height = `${(b.height / canvas.height) * 100}%`;
      el.faceBoxesLayer.appendChild(box);
    }
  } catch {
    // Ignore unsupported frame errors
  }
}

requestAnimationFrame(renderLoop);

// ==================== Toolbar & Viewport Interactions ====================
el.btnScreenFlash.addEventListener('click', () => {
  state.screenFlashIndex = (state.screenFlashIndex + 1) % SCREEN_FLASH_MODES.length;
  const mode = SCREEN_FLASH_MODES[state.screenFlashIndex];
  el.labelScreenFlash.textContent = mode.label;
  el.btnScreenFlash.classList.toggle('active', mode.id !== 'off');
  showToast(`前鏡頭螢幕補光：${mode.label}`);
});
el.btnScreenFlash.classList.add('active');

el.btnTimer.addEventListener('click', () => {
  state.timerIndex = (state.timerIndex + 1) % TIMER_MODES.length;
  const sec = TIMER_MODES[state.timerIndex];
  el.labelTimer.textContent = sec === 0 ? '關' : `${sec}s`;
  el.btnTimer.classList.toggle('active', sec > 0);
  showToast(sec === 0 ? '倒數自拍：關' : `倒數自拍：${sec} 秒`);
});

el.btnAspect.addEventListener('click', () => {
  const prev = ASPECT_MODES[state.aspectIndex];
  state.aspectIndex = (state.aspectIndex + 1) % ASPECT_MODES.length;
  const next = ASPECT_MODES[state.aspectIndex];
  el.viewportWrap.classList.remove(prev.className);
  el.viewportWrap.classList.add(next.className);
  el.btnAspect.textContent = next.id;
  showToast(`畫幅比例：${next.id}`);
});

el.btnGrid.addEventListener('click', () => {
  state.showGrid = !state.showGrid;
  el.gridOverlay.classList.toggle('hidden', !state.showGrid);
  el.btnGrid.classList.toggle('active', state.showGrid);
});

el.btnTune.addEventListener('click', () => {
  state.showTune = !state.showTune;
  el.tunePanel.classList.toggle('hidden', !state.showTune);
  el.btnTune.classList.toggle('active', state.showTune);
});

el.btnAutoAI.addEventListener('click', () => {
  state.autoAI = !state.autoAI;
  el.btnAutoAI.classList.toggle('active', state.autoAI);
  showToast(state.autoAI ? '拍後自動 Real-ESRGAN 超清：開' : '拍後自動 Real-ESRGAN 超清：關');
});

el.zoomBtns.forEach((btn) => {
  btn.addEventListener('click', () => {
    state.zoom = parseFloat(btn.dataset.zoom);
    el.zoomBtns.forEach((b) => b.classList.toggle('active', b === btn));
  });
});

// Press-and-hold Original Compare
const setCompare = (active) => {
  state.isComparingOriginal = active;
  el.compareBadge.classList.toggle('hidden', !active);
  el.btnCompareHold.classList.toggle('active', active);
};
el.btnCompareHold.addEventListener('pointerdown', (e) => {
  e.preventDefault();
  setCompare(true);
});
window.addEventListener('pointerup', () => {
  if (state.isComparingOriginal) setCompare(false);
});
window.addEventListener('pointercancel', () => {
  if (state.isComparingOriginal) setCompare(false);
});

// Tap to Focus Visual Ring
let focusTimeout = null;
el.previewCanvas.addEventListener('click', (e) => {
  const rect = el.viewportWrap.getBoundingClientRect();
  const x = e.clientX - rect.left;
  const y = e.clientY - rect.top;
  el.focusRing.style.left = `${x}px`;
  el.focusRing.style.top = `${y}px`;
  el.focusRing.classList.remove('hidden');
  clearTimeout(focusTimeout);
  focusTimeout = setTimeout(() => el.focusRing.classList.add('hidden'), 1100);
});

// ==================== Tune Sliders & Custom Presets ====================
function syncSlidersFromState() {
  const p = state.params;
  el.slIntensity.value = p.intensity;
  el.valIntensity.textContent = `${Math.round(p.intensity * 100)}%`;

  el.slSkinSmooth.value = p.skinSmooth;
  el.valSkinSmooth.textContent = `${Math.round(p.skinSmooth * 100)}%`;

  el.slSharpen.value = p.sharpen;
  el.valSharpen.textContent = `+${Math.round(p.sharpen * 100)}`;

  el.slBloom.value = p.bloom;
  el.valBloom.textContent = `${Math.round(p.bloom * 100)}%`;

  el.slExposure.value = p.exposure;
  el.valExposure.textContent = `${p.exposure >= 0 ? '+' : ''}${p.exposure.toFixed(2)}`;

  el.slEvBias.value = state.evBias;
  el.valEvBias.textContent = `${state.evBias >= 0 ? '+' : ''}${state.evBias.toFixed(1)}`;
}

el.slIntensity.addEventListener('input', (e) => {
  state.params.intensity = parseFloat(e.target.value);
  syncSlidersFromState();
});
el.slSkinSmooth.addEventListener('input', (e) => {
  state.params.skinSmooth = parseFloat(e.target.value);
  syncSlidersFromState();
});
el.slSharpen.addEventListener('input', (e) => {
  state.params.sharpen = parseFloat(e.target.value);
  syncSlidersFromState();
});
el.slBloom.addEventListener('input', (e) => {
  state.params.bloom = parseFloat(e.target.value);
  syncSlidersFromState();
});
el.slExposure.addEventListener('input', (e) => {
  state.params.exposure = parseFloat(e.target.value);
  syncSlidersFromState();
});
el.slEvBias.addEventListener('input', (e) => {
  state.evBias = parseFloat(e.target.value);
  syncSlidersFromState();
});

el.btnToggleFace.addEventListener('click', () => {
  state.isFaceTracking = !state.isFaceTracking;
  el.btnToggleFace.classList.toggle('active', state.isFaceTracking);
  el.btnToggleFace.textContent = state.isFaceTracking ? '人臉對焦 ✓' : '人臉對焦';
});

el.btnToggleDate.classList.add('orange');
el.btnToggleDate.addEventListener('click', () => {
  state.isDateStamp = !state.isDateStamp;
  el.btnToggleDate.classList.toggle('active', state.isDateStamp);
  el.btnToggleDate.textContent = state.isDateStamp ? 'CCD日期 ✓' : 'CCD日期';
  el.ccdPreviewStamp.textContent = formatCCDDate();
  el.ccdPreviewStamp.classList.toggle('hidden', !state.isDateStamp);
});

el.btnResetParams.addEventListener('click', () => {
  const found =
    BUILTIN_PRESETS.find((p) => p.id === state.activePresetId) ||
    customStore.presets.find((p) => p.id === state.activePresetId) ||
    BUILTIN_PRESETS[0];
  state.params = { ...found.params };
  state.evBias = 0;
  syncSlidersFromState();
  showToast('已重設參數');
});

// Save Custom Preset Modal
el.btnSavePreset.addEventListener('click', () => {
  el.inputPresetName.value = '';
  el.savePresetModal.classList.remove('hidden');
  setTimeout(() => el.inputPresetName.focus(), 50);
});
el.btnCancelModal.addEventListener('click', () => el.savePresetModal.classList.add('hidden'));
el.btnConfirmModal.addEventListener('click', () => {
  const saved = customStore.save(el.inputPresetName.value, state.params);
  state.activePresetId = saved.id;
  state.activePresetName = saved.name;
  el.savePresetModal.classList.add('hidden');
  renderPresetStrip();
  showToast(`已儲存配方：${saved.name}`);
});

function renderPresetStrip() {
  el.presetStrip.innerHTML = '';
  const all = [...customStore.presets, ...BUILTIN_PRESETS];
  for (const preset of all) {
    const btn = document.createElement('button');
    const isActive = preset.id === state.activePresetId;
    btn.className = `preset-pill ${preset.isCustom ? 'custom' : ''} ${isActive ? 'active' : ''}`;
    btn.textContent = preset.isCustom ? `★ ${preset.name}` : preset.name;

    btn.addEventListener('click', () => {
      state.activePresetId = preset.id;
      state.activePresetName = preset.name;
      state.params = { ...preset.params };
      syncSlidersFromState();
      renderPresetStrip();
    });

    if (preset.isCustom && isActive) {
      const del = document.createElement('span');
      del.className = 'preset-delete';
      del.textContent = '✕';
      del.title = '刪除此自訂配方';
      del.addEventListener('click', (e) => {
        e.stopPropagation();
        customStore.remove(preset.id);
        state.activePresetId = BUILTIN_PRESETS[0].id;
        state.activePresetName = BUILTIN_PRESETS[0].name;
        state.params = { ...BUILTIN_PRESETS[0].params };
        syncSlidersFromState();
        renderPresetStrip();
        showToast('已刪除自訂配方');
      });
      btn.appendChild(del);
    }

    el.presetStrip.appendChild(btn);
  }
}

// ==================== Capture Photo Flow ====================
el.btnShutter.addEventListener('click', () => {
  if (!state.stream) {
    startCamera();
    return;
  }
  if (state.isCountingDown) {
    cancelCountdown();
    return;
  }

  const sec = TIMER_MODES[state.timerIndex];
  if (sec === 0) {
    performCapture();
  } else {
    startCountdown(sec);
  }
});

function startCountdown(seconds) {
  state.isCountingDown = true;
  el.btnShutter.classList.add('counting');
  el.countdownOverlay.classList.remove('hidden');
  let rem = seconds;
  el.countdownNumber.textContent = String(rem);

  state.countdownTimerId = setInterval(() => {
    rem--;
    if (rem <= 0) {
      cancelCountdown();
      performCapture();
    } else {
      el.countdownNumber.textContent = String(rem);
    }
  }, 1000);
}

function cancelCountdown() {
  clearInterval(state.countdownTimerId);
  state.countdownTimerId = null;
  state.isCountingDown = false;
  el.btnShutter.classList.remove('counting');
  el.countdownOverlay.classList.add('hidden');
}

async function performCapture() {
  const flashMode = SCREEN_FLASH_MODES[state.screenFlashIndex];
  const useScreenFlash = state.isFrontCamera && flashMode.id !== 'off';

  if (useScreenFlash) {
    el.screenFlashOverlay.className = `screen-flash-overlay ${flashMode.cls}`;
    await new Promise((r) => setTimeout(r, 260));
  }

  // 快門白閃動畫
  el.shutterFlashOverlay.classList.add('flash');
  setTimeout(() => el.shutterFlashOverlay.classList.remove('flash'), 110);

  // 擷取高解析度原始畫面（依畫幅與變焦裁切）
  const vw = el.video.videoWidth;
  const vh = el.video.videoHeight;
  const aspect = ASPECT_MODES[state.aspectIndex].ratio;

  let srcW = vw;
  let srcH = vh;
  if (vw / vh > aspect) {
    srcW = vh * aspect;
  } else {
    srcH = vw / aspect;
  }
  srcW /= state.zoom;
  srcH /= state.zoom;
  const srcX = (vw - srcW) * 0.5;
  const srcY = (vh - srcH) * 0.5;

  const rawCanvas = document.createElement('canvas');
  rawCanvas.width = Math.round(srcW);
  rawCanvas.height = Math.round(srcH);
  const rCtx = rawCanvas.getContext('2d');
  if (state.isFrontCamera) {
    rCtx.translate(rawCanvas.width, 0);
    rCtx.scale(-1, 1);
  }
  rCtx.drawImage(el.video, srcX, srcY, srcW, srcH, 0, 0, rawCanvas.width, rawCanvas.height);

  if (useScreenFlash) {
    el.screenFlashOverlay.classList.add('hidden');
  }

  // 套用高精度濾鏡與分層美肌
  const filteredCanvas = applyHighResFilterPipeline(rawCanvas, state.params, {
    evBias: state.evBias,
    dateStamp: !state.autoAI && state.isDateStamp,
  });

  state.lastCapturedCanvas = filteredCanvas;
  el.lastThumbImg.src = filteredCanvas.toDataURL('image/jpeg', 0.85);
  el.lastThumbImg.classList.remove('hidden');
  el.lastThumbIcon.classList.add('hidden');

  if (state.autoAI) {
    // 直接帶進 AI 修復工作坊執行 Real-ESRGAN 1x 超清晰強化
    loadCanvasIntoStudio(rawCanvas);
    state.studioMode = 'restore1x';
    syncStudioModeButtons();
    switchTab('studio');
    runStudioAI();
  } else {
    await exportCanvasImage(filteredCanvas, `FlashCamG7_${Date.now()}.jpg`);
  }
}

el.btnLastThumb.addEventListener('click', () => {
  if (state.lastCapturedCanvas) {
    loadCanvasIntoStudio(state.lastCapturedCanvas);
  }
  switchTab('studio');
});

// ==================== AI Studio Logic ====================
function updateEngineBadge() {
  const status = aiEngine.getBackendStatus();
  el.engineDot.className = `status-dot ${status.state}`;
  el.engineLabel.textContent = status.label;
}

function loadFileIntoStudio(file) {
  if (!file) return;
  const url = URL.createObjectURL(file);
  const img = new Image();
  img.onload = () => {
    URL.revokeObjectURL(url);
    const canvas = document.createElement('canvas');
    canvas.width = img.naturalWidth;
    canvas.height = img.naturalHeight;
    canvas.getContext('2d').drawImage(img, 0, 0);
    loadCanvasIntoStudio(canvas);
    showToast(`已載入照片（${canvas.width}×${canvas.height}）`);
  };
  img.onerror = () => {
    URL.revokeObjectURL(url);
    showToast('無法讀取此圖片檔案');
  };
  img.src = url;
}

function loadCanvasIntoStudio(canvas) {
  state.studioSourceCanvas = canvas;
  state.studioResultCanvas = null;

  el.studioEmpty.classList.add('hidden');
  el.compareContainer.classList.add('hidden');
  el.studioSingleCanvas.classList.remove('hidden');

  el.studioSingleCanvas.width = canvas.width;
  el.studioSingleCanvas.height = canvas.height;
  el.studioSingleCanvas.getContext('2d').drawImage(canvas, 0, 0);

  el.studioDimLabel.textContent = `${canvas.width} × ${canvas.height}`;
  el.btnRunAI.disabled = false;
  el.btnSaveStudio.classList.add('hidden');
}

el.studioFileInput.addEventListener('change', (e) => loadFileIntoStudio(e.target.files?.[0]));
el.studioFileInput2.addEventListener('change', (e) => loadFileIntoStudio(e.target.files?.[0]));

function syncStudioModeButtons() {
  el.aiModeBtns.forEach((b) => b.classList.toggle('active', b.dataset.mode === state.studioMode));
}

el.aiModeBtns.forEach((btn) => {
  btn.addEventListener('click', () => {
    if (state.studioProcessing) return;
    state.studioMode = btn.dataset.mode;
    syncStudioModeButtons();
  });
});

el.btnRunAI.addEventListener('click', () => {
  if (state.studioProcessing) {
    aiEngine.cancel();
    state.studioProcessing = false;
    el.btnRunAI.classList.remove('cancel');
    el.btnRunAI.textContent = '✨ 開始 Real-ESRGAN 強化';
    el.studioProgressWrap.classList.add('hidden');
    showToast('已取消 AI 運算');
    return;
  }
  runStudioAI();
});

async function runStudioAI() {
  if (!state.studioSourceCanvas) return;

  state.studioProcessing = true;
  el.btnRunAI.classList.add('cancel');
  el.btnRunAI.textContent = '✕ 取消運算';
  el.btnSaveStudio.classList.add('hidden');
  el.studioProgressWrap.classList.remove('hidden');
  updateProgress(0.02, '啟動 Real-ESRGAN v3...');

  try {
    let result = await aiEngine.enhance(state.studioSourceCanvas, state.studioMode, (pct, msg) => {
      updateProgress(pct, msg);
      updateEngineBadge();
    });

    if (!result) return;

    if (el.chkStudioFilter.checked || el.chkStudioDate.checked) {
      updateProgress(0.99, '套用林襄／G7x2 濾鏡與透亮美肌...');
      await new Promise((r) => setTimeout(r, 15));
      result = applyHighResFilterPipeline(
        result,
        el.chkStudioFilter.checked ? state.params : BUILTIN_PRESETS[BUILTIN_PRESETS.length - 1].params,
        {
          evBias: el.chkStudioFilter.checked ? state.evBias : 0,
          dateStamp: el.chkStudioDate.checked,
        }
      );
    }

    state.studioResultCanvas = result;
    showCompareResult(state.studioSourceCanvas, result);
    el.studioDimLabel.textContent = `${result.width} × ${result.height}`;
    el.btnSaveStudio.classList.remove('hidden');
    showToast('Real-ESRGAN 強化完成！左右拖曳對比前後畫質');
  } catch (err) {
    console.error(err);
    showToast('AI 處理發生錯誤，請重試');
  } finally {
    state.studioProcessing = false;
    el.btnRunAI.classList.remove('cancel');
    el.btnRunAI.textContent = '✨ 開始 Real-ESRGAN 強化';
    setTimeout(() => el.studioProgressWrap.classList.add('hidden'), 600);
    updateEngineBadge();
  }
}

function updateProgress(pct, msg) {
  const p = Math.max(0, Math.min(100, Math.round(pct * 100)));
  el.studioProgressMsg.textContent = msg;
  el.studioProgressPct.textContent = `${p}%`;
  el.studioProgressFill.style.width = `${p}%`;
}

function showCompareResult(beforeCanvas, afterCanvas) {
  el.studioSingleCanvas.classList.add('hidden');
  el.compareContainer.classList.remove('hidden');

  // 兩張圖統一繪製在相同解析度座標上，確保對比滑桿嚴絲合縫對齊
  const w = afterCanvas.width;
  const h = afterCanvas.height;

  el.compareAfterCanvas.width = w;
  el.compareAfterCanvas.height = h;
  el.compareAfterCanvas.getContext('2d').drawImage(afterCanvas, 0, 0, w, h);

  el.compareBeforeCanvas.width = w;
  el.compareBeforeCanvas.height = h;
  const bCtx = el.compareBeforeCanvas.getContext('2d');
  bCtx.imageSmoothingEnabled = true;
  bCtx.drawImage(beforeCanvas, 0, 0, w, h);

  setCompareSplit(0.5);
}

function setCompareSplit(ratio) {
  const clamped = Math.max(0.03, Math.min(0.97, ratio));
  state.compareSplit = clamped;
  const pct = clamped * 100;
  el.compareBeforeClip.style.clipPath = `inset(0 ${100 - pct}% 0 0)`;
  el.compareDivider.style.left = `${pct}%`;
}

let isDraggingCompare = false;
const updateCompareFromPointer = (clientX) => {
  const rect = el.compareContainer.getBoundingClientRect();
  setCompareSplit((clientX - rect.left) / Math.max(1, rect.width));
};

el.compareContainer.addEventListener('pointerdown', (e) => {
  isDraggingCompare = true;
  el.compareContainer.setPointerCapture(e.pointerId);
  updateCompareFromPointer(e.clientX);
});
el.compareContainer.addEventListener('pointermove', (e) => {
  if (!isDraggingCompare) return;
  updateCompareFromPointer(e.clientX);
});
el.compareContainer.addEventListener('pointerup', () => {
  isDraggingCompare = false;
});
el.compareContainer.addEventListener('pointercancel', () => {
  isDraggingCompare = false;
});

el.btnSaveStudio.addEventListener('click', async () => {
  if (!state.studioResultCanvas) return;
  await exportCanvasImage(state.studioResultCanvas, `FlashCamG7_RealESRGAN_${Date.now()}.jpg`);
});

async function exportCanvasImage(canvas, filename) {
  const blob = await new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.96));
  if (!blob) {
    showToast('圖片匯出失敗');
    return;
  }

  // 優先使用 iOS Safari 原生分享選單（可一鍵存進 iPhone 相簿）
  const file = new File([blob], filename, { type: 'image/jpeg' });
  if (navigator.canShare && navigator.canShare({ files: [file] })) {
    try {
      await navigator.share({ files: [file], title: 'FlashCam G7 照片' });
      showToast(`已準備儲存（${canvas.width}×${canvas.height}）`);
      return;
    } catch (err) {
      if (err?.name === 'AbortError') return;
    }
  }

  // 桌面瀏覽器直接下載 JPEG
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1500);
  showToast(`已下載照片（${canvas.width}×${canvas.height}）`);
}

// ==================== Init ====================
syncSlidersFromState();
renderPresetStrip();
updateEngineBadge();
