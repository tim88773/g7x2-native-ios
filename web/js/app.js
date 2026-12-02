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
  lastCapturedRawCanvas: null,

  // Studio / Photo Editor state
  studioSourceCanvas: null,  // 匯入或拍攝的原始圖（未套濾鏡／未 AI）
  studioAIBaseCanvas: null,  // 執行 Real-ESRGAN 後的純 AI 底圖（供隨時自由換濾鏡而不需重算 AI）
  studioResultCanvas: null,  // 最終呈現與匯出的完成圖（AI底圖或原圖 + 目前濾鏡美肌 + CCD日期）
  studioMode: 'upscale2x',
  studioProcessing: false,
  studioSplitEnabled: true,
  studioHoldOriginal: false,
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
  btnStudioTune: document.getElementById('btnStudioTune'),

  viewportWrap: document.getElementById('viewportWrap'),
  video: document.getElementById('cameraVideo'),
  previewCanvas: document.getElementById('previewCanvas'),
  cameraPlaceholder: document.getElementById('cameraPlaceholder'),
  cameraPlaceholderText: document.getElementById('cameraPlaceholderText'),
  btnStartCamera: document.getElementById('btnStartCamera'),
  cameraImportInput: document.getElementById('cameraImportInput'),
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
  compareContainer: document.getElementById('compareContainer'),
  compareBeforeCanvas: document.getElementById('compareBeforeCanvas'),
  compareAfterCanvas: document.getElementById('compareAfterCanvas'),
  compareBeforeClip: document.getElementById('compareBeforeClip'),
  compareDivider: document.getElementById('compareDivider'),
  compareLeftTag: document.getElementById('compareLeftTag'),
  compareRightTag: document.getElementById('compareRightTag'),
  btnToggleSplit: document.getElementById('btnToggleSplit'),
  btnStudioHoldOrig: document.getElementById('btnStudioHoldOrig'),
  btnClearAI: document.getElementById('btnClearAI'),
  studioProgressWrap: document.getElementById('studioProgressWrap'),
  studioProgressMsg: document.getElementById('studioProgressMsg'),
  studioProgressPct: document.getElementById('studioProgressPct'),
  studioProgressFill: document.getElementById('studioProgressFill'),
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
  el.chkStudioDate.checked = state.isDateStamp;
  updateEngineBadge();
  if (!isCamera && state.studioSourceCanvas) {
    scheduleStudioReRender();
  }
}

el.tabCamera.addEventListener('click', () => switchTab('camera'));
el.tabStudio.addEventListener('click', () => switchTab('studio'));

// ==================== Camera Lifecycle ====================
async function startCamera() {
  if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
    el.cameraPlaceholderText.textContent = '此瀏覽器或非 HTTPS 環境不支援鏡頭串流，請點右方「匯入照片修圖」直接使用濾鏡與 Real-ESRGAN。';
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
    el.cameraPlaceholderText.textContent = '無法存取相機（請允許相機權限），或直接點「匯入照片修圖」使用所有濾鏡與 Real-ESRGAN。';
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

function toggleTunePanel() {
  state.showTune = !state.showTune;
  el.tunePanel.classList.toggle('hidden', !state.showTune);
  el.btnTune.classList.toggle('active', state.showTune);
  el.btnStudioTune.classList.toggle('active', state.showTune);
}

el.btnTune.addEventListener('click', toggleTunePanel);
el.btnStudioTune.addEventListener('click', toggleTunePanel);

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

// Press-and-hold Original Compare in Camera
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
  if (state.studioHoldOriginal) setStudioHoldOriginal(false);
});
window.addEventListener('pointercancel', () => {
  if (state.isComparingOriginal) setCompare(false);
  if (state.studioHoldOriginal) setStudioHoldOriginal(false);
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

// ==================== Shared Tune Sliders & Custom Presets ====================
let studioRenderTimer = null;
function scheduleStudioReRender(immediate = false) {
  if (!state.studioSourceCanvas || state.studioProcessing) return;
  clearTimeout(studioRenderTimer);
  if (immediate) {
    renderStudioFilteredPreview();
  } else {
    studioRenderTimer = setTimeout(() => renderStudioFilteredPreview(), 90);
  }
}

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
  scheduleStudioReRender();
});
el.slSkinSmooth.addEventListener('input', (e) => {
  state.params.skinSmooth = parseFloat(e.target.value);
  syncSlidersFromState();
  scheduleStudioReRender();
});
el.slSharpen.addEventListener('input', (e) => {
  state.params.sharpen = parseFloat(e.target.value);
  syncSlidersFromState();
  scheduleStudioReRender();
});
el.slBloom.addEventListener('input', (e) => {
  state.params.bloom = parseFloat(e.target.value);
  syncSlidersFromState();
  scheduleStudioReRender();
});
el.slExposure.addEventListener('input', (e) => {
  state.params.exposure = parseFloat(e.target.value);
  syncSlidersFromState();
  scheduleStudioReRender();
});
el.slEvBias.addEventListener('input', (e) => {
  state.evBias = parseFloat(e.target.value);
  syncSlidersFromState();
  scheduleStudioReRender();
});

el.btnToggleFace.addEventListener('click', () => {
  state.isFaceTracking = !state.isFaceTracking;
  el.btnToggleFace.classList.toggle('active', state.isFaceTracking);
  el.btnToggleFace.textContent = state.isFaceTracking ? '人臉對焦 ✓' : '人臉對焦';
});

function setDateStampState(enabled) {
  state.isDateStamp = enabled;
  el.btnToggleDate.classList.toggle('active', enabled);
  el.btnToggleDate.textContent = enabled ? 'CCD日期 ✓' : 'CCD日期';
  el.chkStudioDate.checked = enabled;
  el.ccdPreviewStamp.textContent = formatCCDDate();
  el.ccdPreviewStamp.classList.toggle('hidden', !enabled);
  scheduleStudioReRender(true);
}

el.btnToggleDate.addEventListener('click', () => setDateStampState(!state.isDateStamp));
el.chkStudioDate.addEventListener('change', (e) => setDateStampState(e.target.checked));
el.chkStudioFilter.addEventListener('change', () => scheduleStudioReRender(true));

el.btnResetParams.addEventListener('click', () => {
  const found =
    BUILTIN_PRESETS.find((p) => p.id === state.activePresetId) ||
    customStore.presets.find((p) => p.id === state.activePresetId) ||
    BUILTIN_PRESETS[0];
  state.params = { ...found.params };
  state.evBias = 0;
  syncSlidersFromState();
  scheduleStudioReRender(true);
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
  scheduleStudioReRender(true);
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
      // 若在修圖模式且使用者手動點了非原圖濾鏡，自動勾選套濾鏡並立即更新預覽
      if (state.activeTab === 'studio' && state.studioSourceCanvas) {
        if (preset.id !== 'original') {
          el.chkStudioFilter.checked = true;
        }
        scheduleStudioReRender(true);
      }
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
        scheduleStudioReRender(true);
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

  el.shutterFlashOverlay.classList.add('flash');
  setTimeout(() => el.shutterFlashOverlay.classList.remove('flash'), 110);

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

  state.lastCapturedRawCanvas = rawCanvas;

  const filteredCanvas = applyHighResFilterPipeline(rawCanvas, state.params, {
    evBias: state.evBias,
    dateStamp: state.isDateStamp,
  });

  el.lastThumbImg.src = filteredCanvas.toDataURL('image/jpeg', 0.85);
  el.lastThumbImg.classList.remove('hidden');
  el.lastThumbIcon.classList.add('hidden');

  if (state.autoAI) {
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
  if (state.lastCapturedRawCanvas) {
    loadCanvasIntoStudio(state.lastCapturedRawCanvas);
  }
  switchTab('studio');
});

// ==================== Studio / Photo Editor + Real-ESRGAN ====================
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
    switchTab('studio');
    showToast(`已載入照片（${canvas.width}×${canvas.height}），可自由切換濾鏡或執行 AI 強化`);
  };
  img.onerror = () => {
    URL.revokeObjectURL(url);
    showToast('無法讀取此圖片檔案');
  };
  img.src = url;
}

function loadCanvasIntoStudio(canvas) {
  state.studioSourceCanvas = canvas;
  state.studioAIBaseCanvas = null;
  state.studioResultCanvas = null;
  state.studioSplitEnabled = true;
  state.studioHoldOriginal = false;

  el.studioEmpty.classList.add('hidden');
  el.compareContainer.classList.remove('hidden');
  el.btnClearAI.classList.add('hidden');
  el.btnRunAI.disabled = false;
  el.btnSaveStudio.classList.remove('hidden');

  renderStudioFilteredPreview();
}

/**
 * 即時將目前的濾鏡、美肌、曝光與 CCD 日期套用在「AI 底圖（若有）或原始圖」上，
 * 並同步更新左右滑動比對原圖！
 */
function renderStudioFilteredPreview() {
  if (!state.studioSourceCanvas) return;

  const baseCanvas = state.studioAIBaseCanvas || state.studioSourceCanvas;
  const useFilter = el.chkStudioFilter.checked;
  const useDate = el.chkStudioDate.checked;
  const origPreset = BUILTIN_PRESETS[BUILTIN_PRESETS.length - 1].params;

  const rendered = applyHighResFilterPipeline(
    baseCanvas,
    useFilter ? state.params : origPreset,
    {
      evBias: useFilter ? state.evBias : 0,
      dateStamp: useDate,
    }
  );

  state.studioResultCanvas = rendered;
  updateCompareCanvases(state.studioSourceCanvas, rendered);

  const hasAI = Boolean(state.studioAIBaseCanvas);
  const rightLabel = hasAI
    ? (useFilter ? `Real-ESRGAN + ${state.activePresetName}` : 'Real-ESRGAN AI')
    : (useFilter ? state.activePresetName : '原圖');
  el.compareRightTag.textContent = rightLabel;
  el.studioDimLabel.textContent = `${rendered.width} × ${rendered.height}`;
  el.btnClearAI.classList.toggle('hidden', !hasAI);
}

function updateCompareCanvases(beforeCanvas, afterCanvas) {
  // 預覽畫布限制最大邊 2048 確保拖拉滑桿 60fps 極致順暢（匯出仍使用完整 studioResultCanvas 全解析度）
  const maxPrev = 2048;
  const scale = Math.min(1, maxPrev / Math.max(afterCanvas.width, afterCanvas.height));
  const w = Math.max(1, Math.round(afterCanvas.width * scale));
  const h = Math.max(1, Math.round(afterCanvas.height * scale));

  el.compareAfterCanvas.width = w;
  el.compareAfterCanvas.height = h;
  const aCtx = el.compareAfterCanvas.getContext('2d');
  aCtx.imageSmoothingEnabled = true;
  aCtx.imageSmoothingQuality = 'high';
  aCtx.drawImage(afterCanvas, 0, 0, w, h);

  el.compareBeforeCanvas.width = w;
  el.compareBeforeCanvas.height = h;
  const bCtx = el.compareBeforeCanvas.getContext('2d');
  bCtx.imageSmoothingEnabled = true;
  bCtx.imageSmoothingQuality = 'high';
  bCtx.drawImage(beforeCanvas, 0, 0, w, h);

  applyCompareVisualState();
}

function applyCompareVisualState() {
  if (state.studioHoldOriginal) {
    // 按住看 100% 原圖
    el.compareBeforeClip.style.clipPath = 'inset(0 0% 0 0)';
    el.compareDivider.classList.add('hidden');
    el.compareLeftTag.classList.remove('hidden');
    el.compareRightTag.classList.add('hidden');
    return;
  }

  if (!state.studioSplitEnabled) {
    // 關閉對比滑桿 -> 顯示 100% 處理後成果
    el.compareBeforeClip.style.clipPath = 'inset(0 100% 0 0)';
    el.compareDivider.classList.add('hidden');
    el.compareLeftTag.classList.add('hidden');
    el.compareRightTag.classList.remove('hidden');
    el.btnToggleSplit.classList.remove('active');
    el.btnToggleSplit.textContent = '◧ 對比滑桿：關';
    return;
  }

  // 開啟左右滑動對比
  const pct = state.compareSplit * 100;
  el.compareBeforeClip.style.clipPath = `inset(0 ${100 - pct}% 0 0)`;
  el.compareDivider.style.left = `${pct}%`;
  el.compareDivider.classList.remove('hidden');
  el.compareLeftTag.classList.remove('hidden');
  el.compareRightTag.classList.remove('hidden');
  el.btnToggleSplit.classList.add('active');
  el.btnToggleSplit.textContent = '◧ 對比滑桿：開';
}

function setCompareSplit(ratio) {
  state.compareSplit = Math.max(0.03, Math.min(0.97, ratio));
  if (!state.studioSplitEnabled) state.studioSplitEnabled = true;
  applyCompareVisualState();
}

function setStudioHoldOriginal(active) {
  state.studioHoldOriginal = active;
  el.btnStudioHoldOrig.classList.toggle('active', active);
  applyCompareVisualState();
}

el.btnToggleSplit.addEventListener('click', (e) => {
  e.stopPropagation();
  state.studioSplitEnabled = !state.studioSplitEnabled;
  applyCompareVisualState();
});

el.btnStudioHoldOrig.addEventListener('pointerdown', (e) => {
  e.preventDefault();
  e.stopPropagation();
  setStudioHoldOriginal(true);
});

el.btnClearAI.addEventListener('click', () => {
  state.studioAIBaseCanvas = null;
  renderStudioFilteredPreview();
  showToast('已還原為未使用 AI 的原圖底層');
});

// File inputs (clear value on click so selecting same file again triggers change)
[el.cameraImportInput, el.studioFileInput, el.studioFileInput2].forEach((inp) => {
  inp.addEventListener('click', () => {
    inp.value = '';
  });
  inp.addEventListener('change', (e) => loadFileIntoStudio(e.target.files?.[0]));
});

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
    el.btnRunAI.textContent = '✨ 執行 Real-ESRGAN AI 強化';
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
  el.studioProgressWrap.classList.remove('hidden');
  updateProgress(0.02, '啟動 Real-ESRGAN v3...');

  try {
    const aiBase = await aiEngine.enhance(state.studioSourceCanvas, state.studioMode, (pct, msg) => {
      updateProgress(pct, msg);
      updateEngineBadge();
    });

    if (!aiBase) return;

    state.studioAIBaseCanvas = aiBase;
    state.studioSplitEnabled = true;
    state.compareSplit = 0.5;
    updateProgress(0.99, '合成濾鏡與高畫質對比圖...');
    await new Promise((r) => setTimeout(r, 15));

    renderStudioFilteredPreview();
    el.btnSaveStudio.classList.remove('hidden');
    showToast('Real-ESRGAN 完成！左右拖曳對比，下方也可隨時換濾鏡');
  } catch (err) {
    console.error(err);
    showToast('AI 處理發生錯誤，請重試');
  } finally {
    state.studioProcessing = false;
    el.btnRunAI.classList.remove('cancel');
    el.btnRunAI.textContent = '✨ 執行 Real-ESRGAN AI 強化';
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

// Dragging compare slider
let isDraggingCompare = false;
const updateCompareFromPointer = (clientX) => {
  const rect = el.compareContainer.getBoundingClientRect();
  setCompareSplit((clientX - rect.left) / Math.max(1, rect.width));
};

el.compareContainer.addEventListener('pointerdown', (e) => {
  if (e.target.closest('button')) return;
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
  const suffix = state.studioAIBaseCanvas ? 'RealESRGAN' : state.activePresetName;
  await exportCanvasImage(state.studioResultCanvas, `FlashCamG7_${suffix}_${Date.now()}.jpg`);
});

async function exportCanvasImage(canvas, filename) {
  const blob = await new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.96));
  if (!blob) {
    showToast('圖片匯出失敗');
    return;
  }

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
