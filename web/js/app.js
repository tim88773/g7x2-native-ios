import {
  BUILTIN_PRESETS,
  CustomPresetManager,
  HSL_CHANNELS,
  SCENE_PRESETS,
  applyHighResFilterPipeline,
  createDefaultHSL,
  drawCCDDateStampOnCanvas,
  formatCCDDate,
  normalizeParams,
  renderLivePreviewFrame,
} from './filters.js';
import {
  BG_MODES,
  CROP_RATIOS,
  OUTPAINT_PRESETS,
  applyAIOutpaint,
  applyBackgroundReplacement,
  applyGeometryTransform,
  applyLocalMaskAdjustment,
  applyPortraitWarp,
  applySpotRemoval,
  createDefaultEditorState,
  hasGeometryChanges,
} from './editorEngine.js';
import { RealESRGANWebEngine } from './realesrgan.js';
import { BG_AI_ENGINES, NeuralBgRemovalEngine } from './bgRemovalAI.js';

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
const bgAIEngine = new NeuralBgRemovalEngine();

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
  params: normalizeParams(BUILTIN_PRESETS[0].params),
  lastCapturedRawCanvas: null,

  // Pro Studio / Photo Editor state
  studioSourceCanvas: null,
  studioAIBaseCanvas: null,
  studioPreviewCanvas: null,
  studioMode: 'upscale2x',
  studioProcessing: false,
  studioSplitEnabled: true,
  studioHoldOriginal: false,
  compareSplit: 0.5,

  // Canvas Zoom & Pan (1x ~ 6x for precision hand-painting)
  stageZoom: 1.0,
  stagePanX: 0,
  stagePanY: 0,
  stagePanMode: false,

  // Active editor tabs & tools
  activeCat: 'compLight',
  activeSub: {
    compLight: 'cropPersp',
    localRetouch: 'spotHeal',
    colorStyle: 'sceneGallery',
    aiTools: 'aiBgRemove',
  },
  activeHslChannel: 'red',
  healBrushActive: true,
  pickingFaceAnchor: false,

  editor: createDefaultEditorState(),
};

// ==================== DOM References ====================
const $ = (id) => document.getElementById(id);

const el = {
  tabCamera: $('tabCamera'),
  tabStudio: $('tabStudio'),
  cameraView: $('cameraView'),
  studioView: $('studioView'),

  // Camera
  btnScreenFlash: $('btnScreenFlash'),
  labelScreenFlash: $('labelScreenFlash'),
  btnTimer: $('btnTimer'),
  labelTimer: $('labelTimer'),
  btnAspect: $('btnAspect'),
  btnGrid: $('btnGrid'),
  btnTune: $('btnTune'),

  viewportWrap: $('viewportWrap'),
  video: $('cameraVideo'),
  previewCanvas: $('previewCanvas'),
  cameraPlaceholder: $('cameraPlaceholder'),
  cameraPlaceholderText: $('cameraPlaceholderText'),
  btnStartCamera: $('btnStartCamera'),
  cameraImportInput: $('cameraImportInput'),
  gridOverlay: $('gridOverlay'),
  faceBoxesLayer: $('faceBoxesLayer'),
  focusRing: $('focusRing'),
  ccdPreviewStamp: $('ccdPreviewStamp'),
  compareBadge: $('compareBadge'),
  countdownOverlay: $('countdownOverlay'),
  countdownNumber: $('countdownNumber'),

  btnAutoAI: $('btnAutoAI'),
  zoomBtns: Array.from(document.querySelectorAll('.zoom-btn')),
  btnCompareHold: $('btnCompareHold'),

  tunePanel: $('tunePanel'),
  btnToggleFace: $('btnToggleFace'),
  btnToggleDate: $('btnToggleDate'),
  btnSavePreset: $('btnSavePreset'),
  btnResetParams: $('btnResetParams'),

  slIntensity: $('slIntensity'),
  valIntensity: $('valIntensity'),
  slSkinSmooth: $('slSkinSmooth'),
  valSkinSmooth: $('valSkinSmooth'),
  slSharpen: $('slSharpen'),
  valSharpen: $('valSharpen'),
  slBloom: $('slBloom'),
  valBloom: $('valBloom'),
  slExposure: $('slExposure'),
  valExposure: $('valExposure'),
  slEvBias: $('slEvBias'),
  valEvBias: $('valEvBias'),

  presetStrip: $('presetStrip'),
  btnLastThumb: $('btnLastThumb'),
  lastThumbImg: $('lastThumbImg'),
  lastThumbIcon: $('lastThumbIcon'),
  btnShutter: $('btnShutter'),
  btnFlipCamera: $('btnFlipCamera'),

  // Studio top & stage
  engineDot: $('engineDot'),
  engineLabel: $('engineLabel'),
  studioDimLabel: $('studioDimLabel'),
  btnResetAllEdits: $('btnResetAllEdits'),
  btnSaveStudioTop: $('btnSaveStudioTop'),
  studioEmpty: $('studioEmpty'),
  studioFileInput: $('studioFileInput'),
  studioFileInput2: $('studioFileInput2'),
  compareContainer: $('compareContainer'),
  canvasViewportInner: $('canvasViewportInner'),
  compareBeforeCanvas: $('compareBeforeCanvas'),
  compareAfterCanvas: $('compareAfterCanvas'),
  studioOverlayCanvas: $('studioOverlayCanvas'),
  loupeCanvas: $('loupeCanvas'),
  compareBeforeClip: $('compareBeforeClip'),
  compareDivider: $('compareDivider'),
  compareLeftTag: $('compareLeftTag'),
  compareRightTag: $('compareRightTag'),
  canvasModeHint: $('canvasModeHint'),
  btnToggleSplit: $('btnToggleSplit'),
  btnStudioHoldOrig: $('btnStudioHoldOrig'),
  btnStageZoomOut: $('btnStageZoomOut'),
  btnStageZoomReset: $('btnStageZoomReset'),
  btnStageZoomIn: $('btnStageZoomIn'),
  btnStagePan: $('btnStagePan'),
  studioProgressWrap: $('studioProgressWrap'),
  studioProgressMsg: $('studioProgressMsg'),
  studioProgressPct: $('studioProgressPct'),
  studioProgressFill: $('studioProgressFill'),

  // Category tabs
  catTabs: Array.from(document.querySelectorAll('.cat-tab')),
  catPanels: {
    compLight: $('panelCompLight'),
    localRetouch: $('panelLocalRetouch'),
    colorStyle: $('panelColorStyle'),
    aiTools: $('panelAiTools'),
  },

  // 1. Composition & Light
  cropRatioRow: $('cropRatioRow'),
  btnRotLeft: $('btnRotLeft'),
  btnRotRight: $('btnRotRight'),
  btnFlipH: $('btnFlipH'),
  btnFlipV: $('btnFlipV'),
  btnResetGeo: $('btnResetGeo'),
  slStraighten: $('slStraighten'),
  valStraighten: $('valStraighten'),
  slPerspV: $('slPerspV'),
  valPerspV: $('valPerspV'),
  slPerspH: $('slPerspH'),
  valPerspH: $('valPerspH'),

  slEdExposure: $('slEdExposure'),
  valEdExposure: $('valEdExposure'),
  slEdBrightness: $('slEdBrightness'),
  valEdBrightness: $('valEdBrightness'),
  slEdContrast: $('slEdContrast'),
  valEdContrast: $('valEdContrast'),
  slEdHighlights: $('slEdHighlights'),
  valEdHighlights: $('valEdHighlights'),
  slEdShadows: $('slEdShadows'),
  valEdShadows: $('valEdShadows'),
  slEdBloom: $('slEdBloom'),
  valEdBloom: $('valEdBloom'),
  slEdSharpen: $('slEdSharpen'),
  valEdSharpen: $('valEdSharpen'),
  slEdDenoise: $('slEdDenoise'),
  valEdDenoise: $('valEdDenoise'),

  // 2. Local & Retouch
  btnToggleHealBrush: $('btnToggleHealBrush'),
  btnHealUndo: $('btnHealUndo'),
  btnHealClear: $('btnHealClear'),
  slHealSize: $('slHealSize'),
  valHealSize: $('valHealSize'),

  maskModeRow: $('maskModeRow'),
  btnMaskOverlay: $('btnMaskOverlay'),
  btnMaskInvert: $('btnMaskInvert'),
  btnMaskBrushUndo: $('btnMaskBrushUndo'),
  btnMaskBrushClear: $('btnMaskBrushClear'),
  btnMaskReset: $('btnMaskReset'),
  maskShapeSliders: $('maskShapeSliders'),
  wrapMaskBrushSize: $('wrapMaskBrushSize'),
  slMaskBrush: $('slMaskBrush'),
  valMaskBrush: $('valMaskBrush'),
  wrapMaskRadius: $('wrapMaskRadius'),
  slMaskRadius: $('slMaskRadius'),
  valMaskRadius: $('valMaskRadius'),
  wrapMaskSplit: $('wrapMaskSplit'),
  slMaskSplit: $('slMaskSplit'),
  valMaskSplit: $('valMaskSplit'),
  slMaskFeather: $('slMaskFeather'),
  valMaskFeather: $('valMaskFeather'),
  slLocalExp: $('slLocalExp'),
  valLocalExp: $('valLocalExp'),
  slLocalContrast: $('slLocalContrast'),
  valLocalContrast: $('valLocalContrast'),
  slLocalTemp: $('slLocalTemp'),
  valLocalTemp: $('valLocalTemp'),
  slLocalSat: $('slLocalSat'),
  valLocalSat: $('valLocalSat'),
  slLocalClarity: $('slLocalClarity'),
  valLocalClarity: $('valLocalClarity'),

  btnPickFaceAnchor: $('btnPickFaceAnchor'),
  btnResetBeauty: $('btnResetBeauty'),
  slEdSmooth: $('slEdSmooth'),
  valEdSmooth: $('valEdSmooth'),
  slEdBrighten: $('slEdBrighten'),
  valEdBrighten: $('valEdBrighten'),
  slEdRosy: $('slEdRosy'),
  valEdRosy: $('valEdRosy'),
  slEdSlim: $('slEdSlim'),
  valEdSlim: $('valEdSlim'),
  slEdEyes: $('slEdEyes'),
  valEdEyes: $('valEdEyes'),

  // 3. Color & Style
  sceneGrid: $('sceneGrid'),
  slSceneStrength: $('slSceneStrength'),
  valSceneStrength: $('valSceneStrength'),
  slEdGrain: $('slEdGrain'),
  valEdGrain: $('valEdGrain'),
  slEdVignette: $('slEdVignette'),
  valEdVignette: $('valEdVignette'),
  slEdFade: $('slEdFade'),
  valEdFade: $('valEdFade'),
  slEdTemp: $('slEdTemp'),
  valEdTemp: $('valEdTemp'),
  slEdTint: $('slEdTint'),
  valEdTint: $('valEdTint'),
  slEdVibrance: $('slEdVibrance'),
  valEdVibrance: $('valEdVibrance'),
  slEdSaturation: $('slEdSaturation'),
  valEdSaturation: $('valEdSaturation'),

  hslChannelRow: $('hslChannelRow'),
  lblHslHue: $('lblHslHue'),
  slHslH: $('slHslH'),
  valHslH: $('valHslH'),
  slHslS: $('slHslS'),
  valHslS: $('valHslS'),
  slHslL: $('slHslL'),
  valHslL: $('valHslL'),
  btnResetHslChannel: $('btnResetHslChannel'),
  btnResetHslAll: $('btnResetHslAll'),

  chkStudioFilter: $('chkStudioFilter'),
  chkStudioDate: $('chkStudioDate'),
  btnSavePresetStudio: $('btnSavePresetStudio'),
  slEdIntensity: $('slEdIntensity'),
  valEdIntensity: $('valEdIntensity'),

  // 4. Practical AI
  bgEngineRow: $('bgEngineRow'),
  btnRunBgAI: $('btnRunBgAI'),
  btnBgDisable: $('btnBgDisable'),
  btnBgMaskOverlay: $('btnBgMaskOverlay'),
  bgCustomInput: $('bgCustomInput'),
  bgModeRow: $('bgModeRow'),
  slBgEdgeShift: $('slBgEdgeShift'),
  valBgEdgeShift: $('valBgEdgeShift'),
  wrapBgSens: $('wrapBgSens'),
  slBgSens: $('slBgSens'),
  valBgSens: $('valBgSens'),
  slBgFeather: $('slBgFeather'),
  valBgFeather: $('valBgFeather'),
  wrapBokehStrength: $('wrapBokehStrength'),
  slBokeh: $('slBokeh'),
  valBokeh: $('valBokeh'),
  btnBgRefineNone: $('btnBgRefineNone'),
  btnBgRefineKeep: $('btnBgRefineKeep'),
  btnBgRefineErase: $('btnBgRefineErase'),
  btnBgRefineUndo: $('btnBgRefineUndo'),
  btnBgRefineRedo: $('btnBgRefineRedo'),
  btnBgRefineReset: $('btnBgRefineReset'),
  slBgBrushSize: $('slBgBrushSize'),
  valBgBrushSize: $('valBgBrushSize'),
  slBgBrushSoft: $('slBgBrushSoft'),
  valBgBrushSoft: $('valBgBrushSoft'),

  outpaintPresetRow: $('outpaintPresetRow'),
  aiModeBtns: Array.from(document.querySelectorAll('.ai-mode-btn')),
  btnRunAI: $('btnRunAI'),
  btnClearAI: $('btnClearAI'),

  // Overlays & Modal
  screenFlashOverlay: $('screenFlashOverlay'),
  shutterFlashOverlay: $('shutterFlashOverlay'),
  toast: $('toast'),
  savePresetModal: $('savePresetModal'),
  inputPresetName: $('inputPresetName'),
  btnCancelModal: $('btnCancelModal'),
  btnConfirmModal: $('btnConfirmModal'),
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
  if (!isCamera) {
    el.tunePanel.classList.add('hidden');
    state.showTune = false;
    el.btnTune.classList.remove('active');
  }
  el.chkStudioDate.checked = state.isDateStamp;
  updateEngineBadge();
  updateCanvasInteractionMode();
  if (!isCamera && state.studioSourceCanvas) {
    scheduleStudioReRender(true);
  }
}

el.tabCamera.addEventListener('click', () => switchTab('camera'));
el.tabStudio.addEventListener('click', () => switchTab('studio'));

// ==================== Camera Lifecycle ====================
async function startCamera() {
  if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
    el.cameraPlaceholderText.textContent = '此瀏覽器或非 HTTPS 環境不支援鏡頭串流，請點右方「匯入照片修圖」直接使用全功能修圖與 AI。';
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
    el.cameraPlaceholderText.textContent = '無法存取相機（請允許相機權限），或直接點「匯入照片修圖」使用所有濾鏡與 AI 功能。';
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

// ==================== Live Preview Loop ====================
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
    // ignore
  }
}

requestAnimationFrame(renderLoop);

// ==================== Camera Toolbar ====================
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

const setCompare = (active) => {
  state.isComparingOriginal = active;
  el.compareBadge.classList.toggle('hidden', !active);
  el.btnCompareHold.classList.toggle('active', active);
};
el.btnCompareHold.addEventListener('pointerdown', (e) => {
  e.preventDefault();
  setCompare(true);
});

let focusTimeout = null;
el.previewCanvas.addEventListener('click', (e) => {
  const rect = el.viewportWrap.getBoundingClientRect();
  el.focusRing.style.left = `${e.clientX - rect.left}px`;
  el.focusRing.style.top = `${e.clientY - rect.top}px`;
  el.focusRing.classList.remove('hidden');
  clearTimeout(focusTimeout);
  focusTimeout = setTimeout(() => el.focusRing.classList.add('hidden'), 1100);
});

// ==================== Sync All Sliders & UI ====================
let studioRenderTimer = null;
function scheduleStudioReRender(immediate = false) {
  if (!state.studioSourceCanvas || state.studioProcessing) return;
  clearTimeout(studioRenderTimer);
  if (immediate) {
    renderStudioPreview();
  } else {
    studioRenderTimer = setTimeout(() => renderStudioPreview(), 65);
  }
}

function syncAllUIFromState() {
  const p = state.params;
  const g = state.editor.geometry;
  const lm = state.editor.localMask;
  const bg = state.editor.bgRemoval;

  // Camera tune sliders
  el.slIntensity.value = p.intensity;
  el.valIntensity.textContent = `${Math.round(p.intensity * 100)}%`;
  el.slSkinSmooth.value = p.skinSmooth;
  el.valSkinSmooth.textContent = `${Math.round(p.skinSmooth * 100)}%`;
  el.slSharpen.value = Math.min(0.6, p.sharpen);
  el.valSharpen.textContent = `+${Math.round(p.sharpen * 100)}`;
  el.slBloom.value = p.bloom;
  el.valBloom.textContent = `${Math.round(p.bloom * 100)}%`;
  el.slExposure.value = Math.max(-0.4, Math.min(0.7, p.exposure));
  el.valExposure.textContent = `${p.exposure >= 0 ? '+' : ''}${p.exposure.toFixed(2)}`;
  el.slEvBias.value = state.evBias;
  el.valEvBias.textContent = `${state.evBias >= 0 ? '+' : ''}${state.evBias.toFixed(1)}`;

  // 1. Geometry & Light
  el.slStraighten.value = g.straighten;
  el.valStraighten.textContent = `${g.straighten > 0 ? '+' : ''}${g.straighten.toFixed(1)}°`;
  el.slPerspV.value = g.perspectiveV;
  el.valPerspV.textContent = `${g.perspectiveV > 0 ? '+' : ''}${g.perspectiveV}`;
  el.slPerspH.value = g.perspectiveH;
  el.valPerspH.textContent = `${g.perspectiveH > 0 ? '+' : ''}${g.perspectiveH}`;
  el.btnFlipH.classList.toggle('active', g.flipH);
  el.btnFlipV.classList.toggle('active', g.flipV);
  renderCropRatioRow();

  el.slEdExposure.value = p.exposure;
  el.valEdExposure.textContent = `${p.exposure >= 0 ? '+' : ''}${p.exposure.toFixed(2)}`;
  el.slEdBrightness.value = p.brightness;
  el.valEdBrightness.textContent = `${p.brightness >= 0 ? '+' : ''}${Math.round(p.brightness * 100)}`;
  el.slEdContrast.value = p.contrast;
  el.valEdContrast.textContent = p.contrast.toFixed(2);
  el.slEdHighlights.value = p.highlights;
  el.valEdHighlights.textContent = `${p.highlights >= 0 ? '+' : ''}${Math.round(p.highlights * 100)}`;
  el.slEdShadows.value = p.shadows;
  el.valEdShadows.textContent = `${p.shadows >= 0 ? '+' : ''}${Math.round(p.shadows * 100)}`;
  el.slEdBloom.value = p.bloom;
  el.valEdBloom.textContent = `${Math.round(p.bloom * 100)}%`;
  el.slEdSharpen.value = p.sharpen;
  el.valEdSharpen.textContent = `+${Math.round(p.sharpen * 100)}`;
  el.slEdDenoise.value = p.denoise;
  el.valEdDenoise.textContent = `${Math.round(p.denoise * 100)}%`;

  // 2. Heal, Local Mask & Beauty
  el.slHealSize.value = state.editor.heal.brushSize;
  el.valHealSize.textContent = `${Math.round(state.editor.heal.brushSize * 1000)}%`;
  el.btnToggleHealBrush.classList.toggle('active', state.healBrushActive);
  el.btnToggleHealBrush.textContent = state.healBrushActive ? '🖌 筆刷塗抹移除：開' : '🖌 筆刷塗抹移除：關';

  Array.from(el.maskModeRow.querySelectorAll('.chip-pill')).forEach((b) => {
    b.classList.toggle('active', b.dataset.mask === lm.mode);
  });
  el.btnMaskOverlay.classList.toggle('active', lm.showOverlay);
  el.btnMaskInvert.classList.toggle('active', lm.invert);
  el.btnMaskBrushUndo.classList.toggle('hidden', lm.mode !== 'brush');
  el.btnMaskBrushClear.classList.toggle('hidden', lm.mode !== 'brush');
  el.maskShapeSliders.classList.toggle('hidden', lm.mode === 'none');
  el.wrapMaskBrushSize.classList.toggle('hidden', lm.mode !== 'brush');
  el.wrapMaskRadius.classList.toggle('hidden', lm.mode !== 'radial');
  el.wrapMaskSplit.classList.toggle('hidden', lm.mode !== 'linear');

  el.slMaskBrush.value = lm.brushSize;
  el.valMaskBrush.textContent = `${Math.round(lm.brushSize * 100)}%`;
  el.slMaskRadius.value = lm.radius;
  el.valMaskRadius.textContent = `${Math.round(lm.radius * 100)}%`;
  el.slMaskSplit.value = lm.linearSplit;
  el.valMaskSplit.textContent = `${Math.round(lm.linearSplit * 100)}%`;
  el.slMaskFeather.value = lm.feather;
  el.valMaskFeather.textContent = `${Math.round(lm.feather * 100)}%`;

  el.slLocalExp.value = lm.exposure;
  el.valLocalExp.textContent = `${lm.exposure >= 0 ? '+' : ''}${lm.exposure.toFixed(2)}`;
  el.slLocalContrast.value = lm.contrast;
  el.valLocalContrast.textContent = `${lm.contrast >= 0 ? '+' : ''}${Math.round(lm.contrast * 100)}%`;
  el.slLocalTemp.value = lm.temp;
  el.valLocalTemp.textContent = `${lm.temp >= 0 ? '+' : ''}${Math.round(lm.temp * 100)}`;
  el.slLocalSat.value = lm.saturation;
  el.valLocalSat.textContent = `${lm.saturation >= 0 ? '+' : ''}${Math.round(lm.saturation * 100)}%`;
  el.slLocalClarity.value = lm.clarity;
  el.valLocalClarity.textContent = `${Math.round(lm.clarity * 100)}%`;

  el.btnPickFaceAnchor.classList.toggle('active', state.pickingFaceAnchor);
  el.slEdSmooth.value = p.skinSmooth;
  el.valEdSmooth.textContent = `${Math.round(p.skinSmooth * 100)}%`;
  el.slEdBrighten.value = p.skinBrighten;
  el.valEdBrighten.textContent = `${Math.round(p.skinBrighten * 100)}%`;
  el.slEdRosy.value = p.rosyTone;
  el.valEdRosy.textContent = `${Math.round(p.rosyTone * 100)}%`;
  el.slEdSlim.value = p.faceSlim;
  el.valEdSlim.textContent = `${Math.round(p.faceSlim * 100)}%`;
  el.slEdEyes.value = p.eyeEnlarge;
  el.valEdEyes.textContent = `${Math.round(p.eyeEnlarge * 100)}%`;

  // 3. Color & HSL
  el.slSceneStrength.value = p.intensity;
  el.valSceneStrength.textContent = `${Math.round(p.intensity * 100)}%`;
  el.slEdGrain.value = p.grain;
  el.valEdGrain.textContent = `${Math.round(p.grain * 100)}%`;
  el.slEdVignette.value = p.vignette;
  el.valEdVignette.textContent = `${Math.round(p.vignette * 100)}%`;
  el.slEdFade.value = p.fade;
  el.valEdFade.textContent = `${Math.round(p.fade * 100)}%`;
  el.slEdTemp.value = p.coolTemp;
  el.valEdTemp.textContent = `${Math.round(p.coolTemp)}K`;
  el.slEdTint.value = p.pinkTint;
  el.valEdTint.textContent = `${p.pinkTint >= 0 ? '+' : ''}${Math.round(p.pinkTint)}`;
  el.slEdVibrance.value = p.vibrance;
  el.valEdVibrance.textContent = `${p.vibrance >= 0 ? '+' : ''}${Math.round(p.vibrance * 100)}`;
  el.slEdSaturation.value = p.saturation;
  el.valEdSaturation.textContent = `${Math.round(p.saturation * 100)}%`;
  el.slEdIntensity.value = p.intensity;
  el.valEdIntensity.textContent = `${Math.round(p.intensity * 100)}%`;

  renderSceneGrid();
  renderHslChannelRow();
  syncActiveHslSliders();

  // 4. AI Tools
  el.btnRunBgAI.textContent = bg.enabled ? '✂ 重新 AI 去背' : '✂ 一鍵 AI 精準去背';
  el.btnBgDisable.classList.toggle('hidden', !bg.enabled);
  el.btnBgMaskOverlay.classList.toggle('active', bg.showMaskOverlay);
  el.slBgEdgeShift.value = bg.edgeShift;
  el.valBgEdgeShift.textContent = `${bg.edgeShift > 0 ? '+' : ''}${Math.round(bg.edgeShift * 100)}`;
  el.wrapBgSens.classList.toggle('hidden', bg.engine !== 'fast');
  el.slBgSens.value = bg.sensitivity;
  el.valBgSens.textContent = `${Math.round(bg.sensitivity * 100)}%`;
  el.slBgFeather.value = bg.feather;
  el.valBgFeather.textContent = `${Math.round(bg.feather * 100)}%`;
  el.slBokeh.value = bg.bokehStrength;
  el.valBokeh.textContent = `${Math.round(bg.bokehStrength * 100)}%`;
  el.wrapBokehStrength.classList.toggle('hidden', bg.mode !== 'bokeh');
  el.btnBgRefineNone.classList.toggle('active', bg.refineMode === 'none' && !state.stagePanMode);
  el.btnBgRefineKeep.classList.toggle('active', bg.refineMode === 'keep' && !state.stagePanMode);
  el.btnBgRefineErase.classList.toggle('active', bg.refineMode === 'erase' && !state.stagePanMode);
  el.slBgBrushSize.value = bg.refineBrushSize;
  el.valBgBrushSize.textContent = `${Math.round(bg.refineBrushSize * 1000)}`;
  el.slBgBrushSoft.value = bg.refineSoftness;
  el.valBgBrushSoft.textContent = `${Math.round(bg.refineSoftness * 100)}%`;
  renderBgEngineRow();
  renderBgModeRow();
  renderOutpaintRow();
  syncStageTransformUI();
}

// ==================== Category & Sub-Tab Switching ====================
el.catTabs.forEach((tab) => {
  tab.addEventListener('click', () => {
    const cat = tab.dataset.cat;
    state.activeCat = cat;
    state.pickingFaceAnchor = false;
    el.catTabs.forEach((t) => t.classList.toggle('active', t === tab));
    Object.entries(el.catPanels).forEach(([k, panel]) => {
      panel.classList.toggle('active', k === cat);
    });
    updateCanvasInteractionMode();
  });
});

document.querySelectorAll('.cat-panel').forEach((panel) => {
  const catKey =
    panel.id === 'panelCompLight'
      ? 'compLight'
      : panel.id === 'panelLocalRetouch'
      ? 'localRetouch'
      : panel.id === 'panelColorStyle'
      ? 'colorStyle'
      : 'aiTools';
  const pills = Array.from(panel.querySelectorAll('.sub-pill'));
  const subPanels = Array.from(panel.querySelectorAll('.sub-panel'));
  pills.forEach((pill) => {
    pill.addEventListener('click', () => {
      const subId = pill.dataset.sub;
      state.activeSub[catKey] = subId;
      state.pickingFaceAnchor = false;
      pills.forEach((p) => p.classList.toggle('active', p === pill));
      subPanels.forEach((sp) => {
        const expected = `sub${subId.charAt(0).toUpperCase()}${subId.slice(1)}`;
        sp.classList.toggle('active', sp.id === expected);
      });
      syncAllUIFromState();
      updateCanvasInteractionMode();
    });
  });
});

// ==================== Dynamic Chip Rows ====================
function renderCropRatioRow() {
  el.cropRatioRow.innerHTML = '';
  for (const r of CROP_RATIOS) {
    const btn = document.createElement('button');
    btn.className = `chip-pill ${state.editor.geometry.aspect === r.id ? 'active' : ''}`;
    btn.textContent = r.label;
    btn.addEventListener('click', () => {
      state.editor.geometry.aspect = r.id;
      renderCropRatioRow();
      scheduleStudioReRender(true);
    });
    el.cropRatioRow.appendChild(btn);
  }
}

function applyOneClickScene(scene) {
  state.activePresetId = scene.id;
  state.activePresetName = scene.name;
  state.params = normalizeParams(scene.params);
  if (scene.enableDateStamp) {
    setDateStampState(true);
  }
  el.chkStudioFilter.checked = true;
  syncAllUIFromState();
  renderPresetStrip();
  if (state.activeTab === 'studio' && state.studioSourceCanvas) {
    scheduleStudioReRender(true);
  }
  showToast(`已套用一鍵場景：${scene.icon} ${scene.name}`);
}

function renderSceneGrid() {
  if (!el.sceneGrid) return;
  el.sceneGrid.innerHTML = '';
  for (const scene of SCENE_PRESETS) {
    const card = document.createElement('button');
    card.className = `scene-card ${state.activePresetId === scene.id ? 'active' : ''}`;
    card.innerHTML = `
      <div class="scene-swatch" style="background:${scene.swatch}"><span>${scene.icon}</span></div>
      <div class="scene-name">${scene.name}</div>
      <div class="scene-sub">${scene.subtitle}</div>
    `;
    card.addEventListener('click', () => applyOneClickScene(scene));
    el.sceneGrid.appendChild(card);
  }
}

function renderHslChannelRow() {
  el.hslChannelRow.innerHTML = '';
  for (const ch of HSL_CHANNELS) {
    const val = state.params.hsl[ch.id] || { h: 0, s: 0, l: 0 };
    const isMod = Math.abs(val.h) > 0.01 || Math.abs(val.s) > 0.01 || Math.abs(val.l) > 0.01;
    const btn = document.createElement('button');
    btn.className = `hsl-dot-btn ${state.activeHslChannel === ch.id ? 'active' : ''} ${isMod ? 'modified' : ''}`;
    btn.innerHTML = `<span class="hsl-swatch" style="background:${ch.color}"></span><span>${ch.label}</span>`;
    btn.addEventListener('click', () => {
      state.activeHslChannel = ch.id;
      renderHslChannelRow();
      syncActiveHslSliders();
    });
    el.hslChannelRow.appendChild(btn);
  }
}

function syncActiveHslSliders() {
  const ch = HSL_CHANNELS.find((c) => c.id === state.activeHslChannel) || HSL_CHANNELS[0];
  const val = state.params.hsl[ch.id] || { h: 0, s: 0, l: 0 };
  el.lblHslHue.textContent = `${ch.label}色 · 色相 (Hue)`;
  el.slHslH.value = val.h;
  el.valHslH.textContent = `${val.h > 0 ? '+' : ''}${Math.round(val.h)}°`;
  el.slHslS.value = val.s;
  el.valHslS.textContent = `${val.s > 0 ? '+' : ''}${Math.round(val.s)}`;
  el.slHslL.value = val.l;
  el.valHslL.textContent = `${val.l > 0 ? '+' : ''}${Math.round(val.l)}`;
}

function renderBgEngineRow() {
  el.bgEngineRow.innerHTML = '';
  for (const eng of BG_AI_ENGINES) {
    const btn = document.createElement('button');
    btn.className = `chip-pill ${state.editor.bgRemoval.engine === eng.id ? 'active' : ''}`;
    btn.textContent = eng.label;
    btn.title = eng.desc;
    btn.addEventListener('click', () => {
      state.editor.bgRemoval.engine = eng.id;
      syncAllUIFromState();
      if (state.editor.bgRemoval.enabled && state.studioSourceCanvas) {
        runNeuralBgRemoval();
      } else {
        showToast(eng.desc);
      }
    });
    el.bgEngineRow.appendChild(btn);
  }
}

function renderBgModeRow() {
  el.bgModeRow.innerHTML = '';
  for (const m of BG_MODES) {
    if (m.id === 'none') continue;
    const btn = document.createElement('button');
    btn.className = `chip-pill ${state.editor.bgRemoval.enabled && state.editor.bgRemoval.mode === m.id ? 'active' : ''}`;
    btn.textContent = m.label;
    btn.addEventListener('click', async () => {
      if (m.id === 'custom' && !state.editor.bgRemoval.customImage) {
        el.bgCustomInput.click();
        return;
      }
      state.editor.bgRemoval.mode = m.id;
      if (!state.editor.bgRemoval.enabled) {
        await runNeuralBgRemoval();
      } else {
        syncAllUIFromState();
        scheduleStudioReRender(true);
      }
    });
    el.bgModeRow.appendChild(btn);
  }
}

function renderOutpaintRow() {
  el.outpaintPresetRow.innerHTML = '';
  for (const op of OUTPAINT_PRESETS) {
    const btn = document.createElement('button');
    btn.className = `chip-pill ${state.editor.outpaint.preset === op.id ? 'active' : ''}`;
    btn.textContent = op.label;
    btn.addEventListener('click', () => {
      state.editor.outpaint.preset = op.id;
      renderOutpaintRow();
      scheduleStudioReRender(true);
      if (op.id !== 'none') showToast(`已套用 AI 擴圖：${op.label}`);
    });
    el.outpaintPresetRow.appendChild(btn);
  }
}

// ==================== Slider & Button Bindings ====================
const bindParamSlider = (inputEl, key, ensureFilterChecked = true) => {
  inputEl.addEventListener('input', (e) => {
    state.params[key] = parseFloat(e.target.value);
    if (ensureFilterChecked && state.activeTab === 'studio') {
      el.chkStudioFilter.checked = true;
    }
    syncAllUIFromState();
    scheduleStudioReRender();
  });
};

// Camera tune sliders
bindParamSlider(el.slIntensity, 'intensity');
bindParamSlider(el.slSkinSmooth, 'skinSmooth');
bindParamSlider(el.slSharpen, 'sharpen');
bindParamSlider(el.slBloom, 'bloom');
bindParamSlider(el.slExposure, 'exposure');
el.slEvBias.addEventListener('input', (e) => {
  state.evBias = parseFloat(e.target.value);
  syncAllUIFromState();
  scheduleStudioReRender();
});

// 1. Geometry & Light controls
el.btnRotLeft.addEventListener('click', () => {
  state.editor.geometry.rotate90 = (state.editor.geometry.rotate90 + 270) % 360;
  scheduleStudioReRender(true);
});
el.btnRotRight.addEventListener('click', () => {
  state.editor.geometry.rotate90 = (state.editor.geometry.rotate90 + 90) % 360;
  scheduleStudioReRender(true);
});
el.btnFlipH.addEventListener('click', () => {
  state.editor.geometry.flipH = !state.editor.geometry.flipH;
  syncAllUIFromState();
  scheduleStudioReRender(true);
});
el.btnFlipV.addEventListener('click', () => {
  state.editor.geometry.flipV = !state.editor.geometry.flipV;
  syncAllUIFromState();
  scheduleStudioReRender(true);
});
el.btnResetGeo.addEventListener('click', () => {
  state.editor.geometry = createDefaultEditorState().geometry;
  syncAllUIFromState();
  scheduleStudioReRender(true);
  showToast('已重設裁切與透視');
});
el.slStraighten.addEventListener('input', (e) => {
  state.editor.geometry.straighten = parseFloat(e.target.value);
  syncAllUIFromState();
  scheduleStudioReRender();
});
el.slPerspV.addEventListener('input', (e) => {
  state.editor.geometry.perspectiveV = parseFloat(e.target.value);
  syncAllUIFromState();
  scheduleStudioReRender();
});
el.slPerspH.addEventListener('input', (e) => {
  state.editor.geometry.perspectiveH = parseFloat(e.target.value);
  syncAllUIFromState();
  scheduleStudioReRender();
});

bindParamSlider(el.slEdExposure, 'exposure');
bindParamSlider(el.slEdBrightness, 'brightness');
bindParamSlider(el.slEdContrast, 'contrast');
bindParamSlider(el.slEdHighlights, 'highlights');
bindParamSlider(el.slEdShadows, 'shadows');
bindParamSlider(el.slEdBloom, 'bloom');
bindParamSlider(el.slEdSharpen, 'sharpen');
bindParamSlider(el.slEdDenoise, 'denoise');

// 2. Heal, Local Mask & Portrait Beauty controls
el.btnToggleHealBrush.addEventListener('click', () => {
  state.healBrushActive = !state.healBrushActive;
  syncAllUIFromState();
  updateCanvasInteractionMode();
});
el.slHealSize.addEventListener('input', (e) => {
  state.editor.heal.brushSize = parseFloat(e.target.value);
  syncAllUIFromState();
});
el.btnHealUndo.addEventListener('click', () => {
  if (state.editor.heal.strokes.length > 0) {
    state.editor.heal.strokes.pop();
    scheduleStudioReRender(true);
    showToast('已復原上一筆污點修補');
  }
});
el.btnHealClear.addEventListener('click', () => {
  state.editor.heal.strokes = [];
  scheduleStudioReRender(true);
  showToast('已清除全部污點移除筆畫');
});

Array.from(el.maskModeRow.querySelectorAll('.chip-pill')).forEach((btn) => {
  btn.addEventListener('click', () => {
    state.editor.localMask.mode = btn.dataset.mask;
    if (btn.dataset.mask !== 'none' && Math.abs(state.editor.localMask.exposure) < 0.01 && Math.abs(state.editor.localMask.saturation) < 0.01) {
      // 剛開啟遮罩時自動短暫開啟紅區預覽，讓使用者一眼看清範圍
      state.editor.localMask.showOverlay = true;
    }
    syncAllUIFromState();
    updateCanvasInteractionMode();
    scheduleStudioReRender(true);
  });
});

el.btnMaskOverlay.addEventListener('click', () => {
  state.editor.localMask.showOverlay = !state.editor.localMask.showOverlay;
  syncAllUIFromState();
  scheduleStudioReRender(true);
});
el.btnMaskInvert.addEventListener('click', () => {
  state.editor.localMask.invert = !state.editor.localMask.invert;
  syncAllUIFromState();
  scheduleStudioReRender(true);
});
el.btnMaskBrushUndo.addEventListener('click', () => {
  if (state.editor.localMask.strokes.length > 0) {
    state.editor.localMask.strokes.pop();
    scheduleStudioReRender(true);
  }
});
el.btnMaskBrushClear.addEventListener('click', () => {
  state.editor.localMask.strokes = [];
  scheduleStudioReRender(true);
});
el.btnMaskReset.addEventListener('click', () => {
  state.editor.localMask = createDefaultEditorState().localMask;
  syncAllUIFromState();
  updateCanvasInteractionMode();
  scheduleStudioReRender(true);
  showToast('已重設局部遮罩調整');
});

const bindLocalSlider = (inputEl, key) => {
  inputEl.addEventListener('input', (e) => {
    state.editor.localMask[key] = parseFloat(e.target.value);
    if (state.editor.localMask.mode === 'none') {
      state.editor.localMask.mode = 'radial';
    }
    syncAllUIFromState();
    scheduleStudioReRender();
  });
};
bindLocalSlider(el.slMaskBrush, 'brushSize');
bindLocalSlider(el.slMaskRadius, 'radius');
bindLocalSlider(el.slMaskSplit, 'linearSplit');
bindLocalSlider(el.slMaskFeather, 'feather');
bindLocalSlider(el.slLocalExp, 'exposure');
bindLocalSlider(el.slLocalContrast, 'contrast');
bindLocalSlider(el.slLocalTemp, 'temp');
bindLocalSlider(el.slLocalSat, 'saturation');
bindLocalSlider(el.slLocalClarity, 'clarity');

el.btnPickFaceAnchor.addEventListener('click', () => {
  state.pickingFaceAnchor = !state.pickingFaceAnchor;
  syncAllUIFromState();
  updateCanvasInteractionMode();
  if (state.pickingFaceAnchor) showToast('請在照片上點擊人臉中心');
});
el.btnResetBeauty.addEventListener('click', () => {
  state.params.skinSmooth = 0;
  state.params.skinBrighten = 0;
  state.params.rosyTone = 0;
  state.params.faceSlim = 0;
  state.params.eyeEnlarge = 0;
  state.editor.portraitAnchor.customSet = false;
  syncAllUIFromState();
  scheduleStudioReRender(true);
  showToast('已重設人像美顏');
});
bindParamSlider(el.slEdSmooth, 'skinSmooth');
bindParamSlider(el.slEdBrighten, 'skinBrighten');
bindParamSlider(el.slEdRosy, 'rosyTone');
bindParamSlider(el.slEdSlim, 'faceSlim');
bindParamSlider(el.slEdEyes, 'eyeEnlarge');

// 3. Color & HSL controls
bindParamSlider(el.slSceneStrength, 'intensity');
bindParamSlider(el.slEdGrain, 'grain');
bindParamSlider(el.slEdVignette, 'vignette');
bindParamSlider(el.slEdFade, 'fade');
bindParamSlider(el.slEdTemp, 'coolTemp');
bindParamSlider(el.slEdTint, 'pinkTint');
bindParamSlider(el.slEdVibrance, 'vibrance');
bindParamSlider(el.slEdSaturation, 'saturation');
bindParamSlider(el.slEdIntensity, 'intensity');

const bindHslSlider = (inputEl, prop) => {
  inputEl.addEventListener('input', (e) => {
    state.params.hsl[state.activeHslChannel][prop] = parseFloat(e.target.value);
    el.chkStudioFilter.checked = true;
    syncActiveHslSliders();
    renderHslChannelRow();
    scheduleStudioReRender();
  });
};
bindHslSlider(el.slHslH, 'h');
bindHslSlider(el.slHslS, 's');
bindHslSlider(el.slHslL, 'l');

el.btnResetHslChannel.addEventListener('click', () => {
  state.params.hsl[state.activeHslChannel] = { h: 0, s: 0, l: 0 };
  syncActiveHslSliders();
  renderHslChannelRow();
  scheduleStudioReRender(true);
});
el.btnResetHslAll.addEventListener('click', () => {
  state.params.hsl = createDefaultHSL();
  syncActiveHslSliders();
  renderHslChannelRow();
  scheduleStudioReRender(true);
  showToast('已重設全部 HSL 單色調整');
});

// 4. AI Background Removal controls (MediaPipe / ISNet Neural Cutout + Precision Brush)
function getCurrentBgTargetCanvas() {
  if (!state.studioSourceCanvas) return null;
  let working = downscaleCanvas(state.studioAIBaseCanvas || state.studioSourceCanvas, 1280);
  if (state.editor.outpaint.preset !== 'none') {
    working = applyAIOutpaint(working, state.editor.outpaint.preset);
  }
  if (hasGeometryChanges(state.editor.geometry)) {
    working = applyGeometryTransform(working, state.editor.geometry);
  }
  return working;
}

async function runNeuralBgRemoval() {
  if (!state.studioSourceCanvas || state.studioProcessing) return;
  const bg = state.editor.bgRemoval;
  if (bg.mode === 'none') bg.mode = 'transparent';

  if (bg.engine === 'fast') {
    bg.enabled = true;
    bg.aiMaskCanvas = null;
    syncAllUIFromState();
    updateCanvasInteractionMode();
    scheduleStudioReRender(true);
    showToast('已套用離線色域去背，可放大手繪精修邊緣');
    return;
  }

  state.studioProcessing = true;
  el.studioProgressWrap.classList.remove('hidden');
  updateProgress(0.05, bg.engine === 'isnet' ? '啟動 ISNet 髮絲級 AI 去背...' : '啟動 MediaPipe 人像 AI 去背...');

  try {
    const targetCanvas = getCurrentBgTargetCanvas();
    const { maskCanvas, usedEngine } = await bgAIEngine.computeMask(targetCanvas, bg.engine, (pct, msg) => {
      updateProgress(pct, msg);
    });
    bg.aiMaskCanvas = maskCanvas;
    bg.enabled = true;
    bg.engine = usedEngine;
    state.studioSplitEnabled = false;
    syncAllUIFromState();
    updateCanvasInteractionMode();
    renderStudioPreview();
    const engLabel = usedEngine === 'isnet' ? 'ISNet 髮絲級 AI' : usedEngine === 'mediapipe' ? 'MediaPipe 人像 AI' : '離線備援';
    showToast(`${engLabel} 去背完成！點 ＋ 放大即可手繪微調髮絲`);
  } catch (err) {
    console.error(err);
    showToast('AI 去背執行失敗，請重試或切換引擎');
  } finally {
    state.studioProcessing = false;
    setTimeout(() => el.studioProgressWrap.classList.add('hidden'), 500);
  }
}

el.btnRunBgAI.addEventListener('click', () => runNeuralBgRemoval());
el.btnBgDisable.addEventListener('click', () => {
  state.editor.bgRemoval.enabled = false;
  state.editor.bgRemoval.refineMode = 'none';
  state.editor.bgRemoval.showMaskOverlay = false;
  syncAllUIFromState();
  updateCanvasInteractionMode();
  scheduleStudioReRender(true);
  showToast('已關閉去背');
});
el.btnBgMaskOverlay.addEventListener('click', () => {
  state.editor.bgRemoval.showMaskOverlay = !state.editor.bgRemoval.showMaskOverlay;
  if (state.editor.bgRemoval.showMaskOverlay && !state.editor.bgRemoval.enabled) {
    runNeuralBgRemoval();
    return;
  }
  syncAllUIFromState();
  scheduleStudioReRender(true);
});

el.bgCustomInput.addEventListener('click', () => {
  el.bgCustomInput.value = '';
});
el.bgCustomInput.addEventListener('change', (e) => {
  const file = e.target.files?.[0];
  if (!file) return;
  const url = URL.createObjectURL(file);
  const img = new Image();
  img.onload = async () => {
    URL.revokeObjectURL(url);
    state.editor.bgRemoval.customImage = img;
    state.editor.bgRemoval.mode = 'custom';
    if (!state.editor.bgRemoval.enabled) {
      await runNeuralBgRemoval();
    } else {
      syncAllUIFromState();
      scheduleStudioReRender(true);
    }
    showToast('已套用自訂背景圖片');
  };
  img.src = url;
});

el.slBgEdgeShift.addEventListener('input', (e) => {
  state.editor.bgRemoval.edgeShift = parseFloat(e.target.value);
  syncAllUIFromState();
  scheduleStudioReRender();
});
el.slBgSens.addEventListener('input', (e) => {
  state.editor.bgRemoval.sensitivity = parseFloat(e.target.value);
  syncAllUIFromState();
  scheduleStudioReRender();
});
el.slBgFeather.addEventListener('input', (e) => {
  state.editor.bgRemoval.feather = parseFloat(e.target.value);
  syncAllUIFromState();
  scheduleStudioReRender();
});
el.slBokeh.addEventListener('input', (e) => {
  state.editor.bgRemoval.bokehStrength = parseFloat(e.target.value);
  syncAllUIFromState();
  scheduleStudioReRender();
});
el.slBgBrushSize.addEventListener('input', (e) => {
  state.editor.bgRemoval.refineBrushSize = parseFloat(e.target.value);
  syncAllUIFromState();
});
el.slBgBrushSoft.addEventListener('input', (e) => {
  state.editor.bgRemoval.refineSoftness = parseFloat(e.target.value);
  syncAllUIFromState();
});

const setBgRefineMode = async (mode) => {
  state.stagePanMode = false;
  state.editor.bgRemoval.refineMode = mode;
  if (mode !== 'none' && !state.editor.bgRemoval.enabled) {
    await runNeuralBgRemoval();
  }
  syncAllUIFromState();
  updateCanvasInteractionMode();
};
el.btnBgRefineNone.addEventListener('click', () => setBgRefineMode('none'));
el.btnBgRefineKeep.addEventListener('click', () => setBgRefineMode('keep'));
el.btnBgRefineErase.addEventListener('click', () => setBgRefineMode('erase'));
el.btnBgRefineUndo.addEventListener('click', () => {
  const bg = state.editor.bgRemoval;
  if (bg.refineStrokes.length > 0) {
    bg.redoStrokes.push(bg.refineStrokes.pop());
    scheduleStudioReRender(true);
    showToast('已復原上一筆修邊');
  }
});
el.btnBgRefineRedo.addEventListener('click', () => {
  const bg = state.editor.bgRemoval;
  if (bg.redoStrokes.length > 0) {
    bg.refineStrokes.push(bg.redoStrokes.pop());
    scheduleStudioReRender(true);
    showToast('已重做筆畫');
  }
});
el.btnBgRefineReset.addEventListener('click', () => {
  state.editor.bgRemoval.refineStrokes = [];
  state.editor.bgRemoval.redoStrokes = [];
  scheduleStudioReRender(true);
  showToast('已重設去背修邊筆畫');
});

// Face tracking / Date Stamp / Custom Presets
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
    SCENE_PRESETS.find((p) => p.id === state.activePresetId) ||
    customStore.presets.find((p) => p.id === state.activePresetId) ||
    BUILTIN_PRESETS[0];
  state.params = normalizeParams(found.params);
  state.evBias = 0;
  syncAllUIFromState();
  scheduleStudioReRender(true);
  showToast('已重設濾鏡參數');
});

el.btnResetAllEdits.addEventListener('click', () => {
  state.editor = createDefaultEditorState();
  state.studioAIBaseCanvas = null;
  state.activePresetId = 'original';
  state.activePresetName = '原圖';
  state.params = normalizeParams(BUILTIN_PRESETS[BUILTIN_PRESETS.length - 1].params);
  state.evBias = 0;
  state.pickingFaceAnchor = false;
  syncAllUIFromState();
  renderPresetStrip();
  updateCanvasInteractionMode();
  scheduleStudioReRender(true);
  showToast('已還原至未編輯原圖');
});

// Save Custom Preset Modal
const openSavePresetModal = () => {
  el.inputPresetName.value = '';
  el.savePresetModal.classList.remove('hidden');
  setTimeout(() => el.inputPresetName.focus(), 50);
};
el.btnSavePreset.addEventListener('click', openSavePresetModal);
el.btnSavePresetStudio.addEventListener('click', openSavePresetModal);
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
  const all = [
    ...customStore.presets,
    ...SCENE_PRESETS.map((s) => ({ ...s, isScene: true })),
    ...BUILTIN_PRESETS,
  ];
  for (const preset of all) {
    const btn = document.createElement('button');
    const isActive = preset.id === state.activePresetId;
    btn.className = `preset-pill ${preset.isCustom ? 'custom' : ''} ${isActive ? 'active' : ''}`;
    btn.textContent = preset.isCustom
      ? `★ ${preset.name}`
      : preset.isScene
      ? `${preset.icon} ${preset.name}`
      : preset.name;

    btn.addEventListener('click', () => {
      if (preset.isScene) {
        applyOneClickScene(preset);
        return;
      }
      state.activePresetId = preset.id;
      state.activePresetName = preset.name;
      state.params = normalizeParams(preset.params);
      syncAllUIFromState();
      renderPresetStrip();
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
        state.params = normalizeParams(BUILTIN_PRESETS[0].params);
        syncAllUIFromState();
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
  if (sec === 0) performCapture();
  else startCountdown(sec);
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
  if (vw / vh > aspect) srcW = vh * aspect;
  else srcH = vw / aspect;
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

  if (useScreenFlash) el.screenFlashOverlay.classList.add('hidden');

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
    await exportCanvasImage(filteredCanvas, `FlashCamG7_${Date.now()}.jpg`, false);
  }
}

el.btnLastThumb.addEventListener('click', () => {
  if (state.lastCapturedRawCanvas) {
    loadCanvasIntoStudio(state.lastCapturedRawCanvas);
  }
  switchTab('studio');
});

// ==================== Pro Studio Full Pipeline ====================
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
  state.studioAIBaseCanvas = null;
  state.studioPreviewCanvas = null;
  state.editor = createDefaultEditorState();
  state.studioSplitEnabled = true;
  state.studioHoldOriginal = false;
  state.pickingFaceAnchor = false;
  resetStageTransform();

  el.studioEmpty.classList.add('hidden');
  el.compareContainer.classList.remove('hidden');
  el.btnClearAI.classList.add('hidden');
  el.btnRunAI.disabled = false;
  el.btnSaveStudioTop.classList.remove('hidden');
  el.btnResetAllEdits.classList.remove('hidden');

  syncAllUIFromState();
  updateCanvasInteractionMode();
  renderStudioPreview();
}

function downscaleCanvas(src, maxEdge) {
  const scale = Math.min(1, maxEdge / Math.max(src.width, src.height));
  if (scale >= 0.999) return src;
  const c = document.createElement('canvas');
  c.width = Math.max(1, Math.round(src.width * scale));
  c.height = Math.max(1, Math.round(src.height * scale));
  const ctx = c.getContext('2d');
  ctx.imageSmoothingEnabled = true;
  ctx.imageSmoothingQuality = 'high';
  ctx.drawImage(src, 0, 0, c.width, c.height);
  return c;
}

/**
 * 完整非破壞性修圖管線（可用於即時預覽與全解析匯出）
 */
function runFullEditorPipeline(baseCanvas, options = { maxEdge: null, includeMaskOverlay: true }) {
  let working = options.maxEdge ? downscaleCanvas(baseCanvas, options.maxEdge) : baseCanvas;

  // 1. AI 擴圖（在原圖基礎上先往外生成延伸邊緣）
  if (state.editor.outpaint.preset !== 'none') {
    working = applyAIOutpaint(working, state.editor.outpaint.preset);
  }

  // 2. 構圖幾何變換（旋轉、翻轉、透視校正、比例裁切）
  if (hasGeometryChanges(state.editor.geometry)) {
    working = applyGeometryTransform(working, state.editor.geometry);
  }

  // 對齊後的原圖參考（供 Before / After 對比）
  const alignedBefore = working;

  // 3. 污點／雜物移除（筆刷座標對齊當前裁切畫布，所見即所得！）
  if (state.editor.heal.strokes.length > 0) {
    working = applySpotRemoval(working, state.editor.heal.strokes);
  }

  // 4. 人像五官微調（自然瘦臉 / 大眼明眸）
  if (el.chkStudioFilter.checked && (state.params.faceSlim > 0.01 || state.params.eyeEnlarge > 0.01)) {
    working = applyPortraitWarp(working, state.params.faceSlim, state.params.eyeEnlarge, state.editor.portraitAnchor);
  }

  // 5. 光影、白平衡、自然飽和度、HSL 單色、降噪、銳化、人像柔膚提亮與風格濾鏡
  const useFilter = el.chkStudioFilter.checked;
  const origPreset = BUILTIN_PRESETS[BUILTIN_PRESETS.length - 1].params;
  working = applyHighResFilterPipeline(working, useFilter ? state.params : origPreset, {
    evBias: useFilter ? state.evBias : 0,
    dateStamp: false,
  });

  // 6. 局部調整／遮罩（天空、人臉、手繪筆刷、徑向、漸層）
  const lm = options.includeMaskOverlay
    ? state.editor.localMask
    : { ...state.editor.localMask, showOverlay: false };
  working = applyLocalMaskAdjustment(working, lm);

  // 7. AI 一鍵去背與換背景
  if (state.editor.bgRemoval.enabled && state.editor.bgRemoval.mode !== 'none') {
    working = applyBackgroundReplacement(working, state.editor.bgRemoval, {
      allowOverlay: options.includeMaskOverlay,
    });
  }

  // 8. 復古 CCD 日期戳記
  if (el.chkStudioDate.checked) {
    const out = document.createElement('canvas');
    out.width = working.width;
    out.height = working.height;
    const oCtx = out.getContext('2d');
    oCtx.drawImage(working, 0, 0);
    drawCCDDateStampOnCanvas(out);
    working = out;
  }

  return { before: alignedBefore, after: working };
}

function renderStudioPreview() {
  if (!state.studioSourceCanvas) return;

  const rawBase = state.studioAIBaseCanvas || state.studioSourceCanvas;
  const { before, after } = runFullEditorPipeline(rawBase, {
    maxEdge: 1080,
    includeMaskOverlay: true,
  });

  state.studioPreviewCanvas = after;
  updateCompareCanvases(before, after);

  // 計算最終匯出預估解析度
  const fullScale = Math.max(rawBase.width, rawBase.height) / Math.max(1, Math.min(1080, Math.max(rawBase.width, rawBase.height)));
  const estW = Math.round(after.width * fullScale);
  const estH = Math.round(after.height * fullScale);
  el.studioDimLabel.textContent = `${estW} × ${estH}`;

  const isTransparent = state.editor.bgRemoval.enabled && state.editor.bgRemoval.mode === 'transparent';
  el.compareContainer.classList.toggle('transparent-bg', isTransparent);

  const tags = [];
  if (state.studioAIBaseCanvas) tags.push('Real-ESRGAN');
  if (state.editor.outpaint.preset !== 'none') tags.push('AI擴圖');
  if (state.editor.bgRemoval.enabled) tags.push('AI去背');
  if (el.chkStudioFilter.checked && state.activePresetId !== 'original') tags.push(state.activePresetName);
  el.compareRightTag.textContent = tags.length > 0 ? tags.join(' + ') : '已套用編輯';
  el.btnClearAI.classList.toggle('hidden', !state.studioAIBaseCanvas);
}

function updateCompareCanvases(beforeCanvas, afterCanvas) {
  const w = afterCanvas.width;
  const h = afterCanvas.height;

  el.compareAfterCanvas.width = w;
  el.compareAfterCanvas.height = h;
  const aCtx = el.compareAfterCanvas.getContext('2d');
  aCtx.clearRect(0, 0, w, h);
  aCtx.drawImage(afterCanvas, 0, 0, w, h);

  el.compareBeforeCanvas.width = w;
  el.compareBeforeCanvas.height = h;
  const bCtx = el.compareBeforeCanvas.getContext('2d');
  bCtx.clearRect(0, 0, w, h);
  bCtx.drawImage(beforeCanvas, 0, 0, w, h);

  el.studioOverlayCanvas.width = w;
  el.studioOverlayCanvas.height = h;

  applyCompareVisualState();
}

// ==================== Stage Zoom, Pan & Loupe Magnifier ====================
function syncStageTransformUI() {
  if (!el.canvasViewportInner) return;
  const z = state.stageZoom;
  const maxPanX = ((z - 1) * (el.compareContainer.clientWidth || 320)) * 0.55;
  const maxPanY = ((z - 1) * (el.compareContainer.clientHeight || 320)) * 0.55;
  state.stagePanX = z <= 1.01 ? 0 : Math.max(-maxPanX, Math.min(maxPanX, state.stagePanX));
  state.stagePanY = z <= 1.01 ? 0 : Math.max(-maxPanY, Math.min(maxPanY, state.stagePanY));

  el.canvasViewportInner.style.transform = `translate(${state.stagePanX.toFixed(1)}px, ${state.stagePanY.toFixed(1)}px) scale(${z.toFixed(3)})`;
  el.btnStageZoomReset.textContent = z >= 1.05 ? `${z.toFixed(1)}x` : '1x';
  el.btnStagePan.classList.toggle('active', state.stagePanMode);
  el.compareContainer.classList.toggle('pan-mode', state.stagePanMode);
}

function setStageZoom(nextZoom) {
  state.stageZoom = Math.max(1.0, Math.min(6.0, nextZoom));
  if (state.stageZoom <= 1.01) {
    state.stageZoom = 1.0;
    state.stagePanX = 0;
    state.stagePanY = 0;
    state.stagePanMode = false;
  } else {
    state.studioSplitEnabled = false;
    applyCompareVisualState();
  }
  syncStageTransformUI();
}

function resetStageTransform() {
  state.stageZoom = 1.0;
  state.stagePanX = 0;
  state.stagePanY = 0;
  state.stagePanMode = false;
  syncStageTransformUI();
}

el.btnStageZoomIn.addEventListener('click', (e) => {
  e.stopPropagation();
  setStageZoom(state.stageZoom * 1.45);
});
el.btnStageZoomOut.addEventListener('click', (e) => {
  e.stopPropagation();
  setStageZoom(state.stageZoom / 1.45);
});
el.btnStageZoomReset.addEventListener('click', (e) => {
  e.stopPropagation();
  resetStageTransform();
});
el.btnStagePan.addEventListener('click', (e) => {
  e.stopPropagation();
  if (state.stageZoom <= 1.01) {
    setStageZoom(2.2);
  }
  state.stagePanMode = !state.stagePanMode;
  syncAllUIFromState();
  updateCanvasInteractionMode();
});

// 滑鼠滾輪在畫布上直接放大縮小（最高 6x）
el.compareContainer.addEventListener(
  'wheel',
  (e) => {
    if (!state.studioSourceCanvas) return;
    e.preventDefault();
    const factor = e.deltaY < 0 ? 1.18 : 1 / 1.18;
    setStageZoom(state.stageZoom * factor);
  },
  { passive: false }
);

function getActiveCanvasTool() {
  if (state.activeTab !== 'studio' || !state.studioSourceCanvas) return 'compare';
  if (state.stagePanMode) return 'pan';
  if (state.activeCat === 'localRetouch' && state.activeSub.localRetouch === 'spotHeal' && state.healBrushActive) {
    return 'heal';
  }
  if (state.activeCat === 'localRetouch' && state.activeSub.localRetouch === 'localMask') {
    if (state.editor.localMask.mode === 'brush') return 'maskBrush';
    if (state.editor.localMask.mode === 'radial') return 'maskRadial';
  }
  if (state.activeCat === 'localRetouch' && state.activeSub.localRetouch === 'portraitBeauty' && state.pickingFaceAnchor) {
    return 'faceAnchor';
  }
  if (
    state.activeCat === 'aiTools' &&
    state.activeSub.aiTools === 'aiBgRemove' &&
    state.editor.bgRemoval.enabled &&
    state.editor.bgRemoval.refineMode !== 'none'
  ) {
    return 'bgRefine';
  }
  if (state.stageZoom > 1.05 && !state.studioSplitEnabled) return 'pan';
  return 'compare';
}

function updateCanvasInteractionMode() {
  const tool = getActiveCanvasTool();
  const isPaint = tool !== 'compare' && tool !== 'pan';
  el.compareContainer.classList.toggle('paint-mode', isPaint);
  el.compareContainer.classList.toggle('pan-mode', tool === 'pan');
  el.studioOverlayCanvas.classList.toggle('hidden', !isPaint);

  const hints = {
    pan: '✋ 拖曳移動畫面（再點一次 ✋ 切回畫筆）',
    heal: '🖌 塗抹污點／電線／路人（可用 ＋ 放大 6x 精修）',
    maskBrush: '🖌 塗抹局部遮罩區域（可開紅區預覽與放大）',
    maskRadial: '⭕ 點擊或拖曳照片即可移動徑向遮罩中心',
    faceAnchor: '🎯 請在照片上點擊人臉中心位置',
    bgRefine:
      state.editor.bgRemoval.refineMode === 'keep'
        ? '＋ 塗抹保留主體髮絲（點 ＋ 放大、✋ 移動畫面）'
        : '－ 塗抹擦除多餘背景（點 ＋ 放大、✋ 移動畫面）',
  };

  if (hints[tool]) {
    el.canvasModeHint.textContent = hints[tool];
    el.canvasModeHint.classList.remove('hidden');
    if (isPaint) state.studioSplitEnabled = false;
  } else {
    el.canvasModeHint.classList.add('hidden');
  }
  applyCompareVisualState();
}

function updateLoupeMagnifier(normPt, clientX, brushRadiusNorm, color) {
  if (!el.loupeCanvas || !el.compareAfterCanvas.width) return;
  const loupe = el.loupeCanvas;
  const lCtx = loupe.getContext('2d');
  const size = loupe.width;

  // 若手指／滑鼠在左半側，放大鏡自動移到右上角不擋視線
  const boxRect = el.compareContainer.getBoundingClientRect();
  const onLeft = clientX - boxRect.left < boxRect.width * 0.5;
  loupe.classList.toggle('right-side', onLeft);
  loupe.classList.remove('hidden');

  const srcW = el.compareAfterCanvas.width;
  const srcH = el.compareAfterCanvas.height;
  const cx = normPt.x * srcW;
  const cy = normPt.y * srcH;

  // 放大鏡採樣視窗（隨原圖比例自動取清晰局部）
  const sampleSpan = Math.max(48, Math.min(srcW, srcH) * (0.20 / Math.max(1, state.stageZoom * 0.6)));
  const sx = cx - sampleSpan * 0.5;
  const sy = cy - sampleSpan * 0.5;

  lCtx.clearRect(0, 0, size, size);
  // 棋盤格背景
  lCtx.fillStyle = '#1b1b22';
  lCtx.fillRect(0, 0, size, size);
  lCtx.fillStyle = '#2a2a36';
  for (let y = 0; y < size; y += 12) {
    for (let x = 0; x < size; x += 12) {
      if (((x + y) / 12) % 2 === 0) lCtx.fillRect(x, y, 12, 12);
    }
  }

  lCtx.imageSmoothingEnabled = true;
  lCtx.imageSmoothingQuality = 'high';
  lCtx.drawImage(el.compareAfterCanvas, sx, sy, sampleSpan, sampleSpan, 0, 0, size, size);
  lCtx.drawImage(el.studioOverlayCanvas, sx, sy, sampleSpan, sampleSpan, 0, 0, size, size);

  // 繪製實際筆刷尺寸預覽圓與準星
  const brushPxInSource = brushRadiusNorm * Math.min(srcW, srcH);
  const brushPxInLoupe = Math.max(3, (brushPxInSource / sampleSpan) * size);
  lCtx.save();
  lCtx.strokeStyle = color || '#f5a8c4';
  lCtx.lineWidth = 2;
  lCtx.beginPath();
  lCtx.arc(size * 0.5, size * 0.5, brushPxInLoupe, 0, Math.PI * 2);
  lCtx.stroke();

  lCtx.strokeStyle = 'rgba(255,255,255,0.85)';
  lCtx.lineWidth = 1;
  lCtx.beginPath();
  lCtx.moveTo(size * 0.5 - 6, size * 0.5);
  lCtx.lineTo(size * 0.5 + 6, size * 0.5);
  lCtx.moveTo(size * 0.5, size * 0.5 - 6);
  lCtx.lineTo(size * 0.5, size * 0.5 + 6);
  lCtx.stroke();
  lCtx.restore();
}

function hideLoupeMagnifier() {
  if (el.loupeCanvas) el.loupeCanvas.classList.add('hidden');
}

function applyCompareVisualState() {
  if (state.studioHoldOriginal) {
    el.compareBeforeClip.style.clipPath = 'inset(0 0% 0 0)';
    el.compareDivider.classList.add('hidden');
    el.compareLeftTag.classList.remove('hidden');
    el.compareRightTag.classList.add('hidden');
    return;
  }

  if (!state.studioSplitEnabled) {
    el.compareBeforeClip.style.clipPath = 'inset(0 100% 0 0)';
    el.compareDivider.classList.add('hidden');
    el.compareLeftTag.classList.add('hidden');
    el.compareRightTag.classList.remove('hidden');
    el.btnToggleSplit.classList.remove('active');
    el.btnToggleSplit.textContent = '◧ 對比';
    return;
  }

  const pct = state.compareSplit * 100;
  el.compareBeforeClip.style.clipPath = `inset(0 ${100 - pct}% 0 0)`;
  el.compareDivider.style.left = `${pct}%`;
  el.compareDivider.classList.remove('hidden');
  el.compareLeftTag.classList.remove('hidden');
  el.compareRightTag.classList.remove('hidden');
  el.btnToggleSplit.classList.add('active');
  el.btnToggleSplit.textContent = '◧ 對比';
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
  if (state.stageZoom > 1.05) {
    resetStageTransform();
  }
  if (getActiveCanvasTool() !== 'compare') {
    state.healBrushActive = false;
    state.editor.bgRemoval.refineMode = 'none';
    state.pickingFaceAnchor = false;
    state.stagePanMode = false;
    syncAllUIFromState();
    updateCanvasInteractionMode();
  }
  state.studioSplitEnabled = !state.studioSplitEnabled;
  applyCompareVisualState();
});

el.btnStudioHoldOrig.addEventListener('pointerdown', (e) => {
  e.preventDefault();
  e.stopPropagation();
  setStudioHoldOriginal(true);
});

window.addEventListener('pointerup', () => {
  if (state.isComparingOriginal) setCompare(false);
  if (state.studioHoldOriginal) setStudioHoldOriginal(false);
});
window.addEventListener('pointercancel', () => {
  if (state.isComparingOriginal) setCompare(false);
  if (state.studioHoldOriginal) setStudioHoldOriginal(false);
});

// ==================== Pointer & Pinch Interactions on Studio Canvas ====================
function clientToImageNorm(clientX, clientY) {
  // 使用已套用 translate + scale 的 canvasViewportInner bounding rect，放大 6x 下座標依然精準！
  const rect = el.canvasViewportInner.getBoundingClientRect();
  const cw = el.compareAfterCanvas.width || 1;
  const ch = el.compareAfterCanvas.height || 1;
  const containerRatio = rect.width / Math.max(1, rect.height);
  const imgRatio = cw / Math.max(1, ch);

  let drawW = rect.width;
  let drawH = rect.height;
  let offsetX = 0;
  let offsetY = 0;
  if (imgRatio > containerRatio) {
    drawH = rect.width / imgRatio;
    offsetY = (rect.height - drawH) * 0.5;
  } else {
    drawW = rect.height * imgRatio;
    offsetX = (rect.width - drawW) * 0.5;
  }

  const nx = Math.max(0, Math.min(1, (clientX - rect.left - offsetX) / Math.max(1, drawW)));
  const ny = Math.max(0, Math.min(1, (clientY - rect.top - offsetY) / Math.max(1, drawH)));
  return { x: nx, y: ny };
}

let activeStroke = null;
let activePointerMode = null;
let panStartX = 0;
let panStartY = 0;
let panInitX = 0;
let panInitY = 0;
const activePointers = new Map();
let pinchStartDist = 0;
let pinchStartZoom = 1;
let pinchMidX = 0;
let pinchMidY = 0;
let pinchInitPanX = 0;
let pinchInitPanY = 0;

function drawLiveOverlayStroke(stroke, color) {
  const canvas = el.studioOverlayCanvas;
  const ctx = canvas.getContext('2d');
  ctx.clearRect(0, 0, canvas.width, canvas.height);
  if (!stroke || stroke.points.length === 0) return;

  const rad = Math.max(2, stroke.radius * Math.min(canvas.width, canvas.height));
  ctx.strokeStyle = color;
  ctx.fillStyle = color;
  ctx.lineWidth = rad * 2;
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';

  if (stroke.points.length === 1) {
    ctx.beginPath();
    ctx.arc(stroke.points[0].x * canvas.width, stroke.points[0].y * canvas.height, rad, 0, Math.PI * 2);
    ctx.fill();
  } else {
    ctx.beginPath();
    ctx.moveTo(stroke.points[0].x * canvas.width, stroke.points[0].y * canvas.height);
    for (let i = 1; i < stroke.points.length; i++) {
      ctx.lineTo(stroke.points[i].x * canvas.width, stroke.points[i].y * canvas.height);
    }
    ctx.stroke();
  }
}

el.compareContainer.addEventListener('pointerdown', (e) => {
  if (e.target.closest('button') || e.target.closest('label')) return;
  activePointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
  el.compareContainer.setPointerCapture(e.pointerId);

  // 雙指捏合縮放與雙指平移（隨時生效，不會誤畫筆刷！）
  if (activePointers.size === 2) {
    activeStroke = null;
    hideLoupeMagnifier();
    const oCtx = el.studioOverlayCanvas.getContext('2d');
    oCtx.clearRect(0, 0, el.studioOverlayCanvas.width, el.studioOverlayCanvas.height);
    const pts = Array.from(activePointers.values());
    pinchStartDist = Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y);
    pinchStartZoom = state.stageZoom;
    pinchMidX = (pts[0].x + pts[1].x) * 0.5;
    pinchMidY = (pts[0].y + pts[1].y) * 0.5;
    pinchInitPanX = state.stagePanX;
    pinchInitPanY = state.stagePanY;
    activePointerMode = 'pinch';
    return;
  }

  const tool = getActiveCanvasTool();
  activePointerMode = tool;

  if (tool === 'pan') {
    panStartX = e.clientX;
    panStartY = e.clientY;
    panInitX = state.stagePanX;
    panInitY = state.stagePanY;
    return;
  }

  if (tool === 'compare') {
    const rect = el.compareContainer.getBoundingClientRect();
    setCompareSplit((e.clientX - rect.left) / Math.max(1, rect.width));
    return;
  }

  const pt = clientToImageNorm(e.clientX, e.clientY);
  if (tool === 'heal') {
    activeStroke = { radius: state.editor.heal.brushSize, points: [pt] };
    drawLiveOverlayStroke(activeStroke, 'rgba(255, 79, 100, 0.62)');
    updateLoupeMagnifier(pt, e.clientX, activeStroke.radius, '#ff4f64');
  } else if (tool === 'maskBrush') {
    activeStroke = { radius: state.editor.localMask.brushSize, points: [pt] };
    drawLiveOverlayStroke(activeStroke, 'rgba(245, 168, 196, 0.55)');
    updateLoupeMagnifier(pt, e.clientX, activeStroke.radius, '#f5a8c4');
  } else if (tool === 'bgRefine') {
    activeStroke = {
      mode: state.editor.bgRemoval.refineMode,
      radius: state.editor.bgRemoval.refineBrushSize,
      softness: state.editor.bgRemoval.refineSoftness,
      points: [pt],
    };
    const col = activeStroke.mode === 'keep' ? 'rgba(61, 220, 132, 0.58)' : 'rgba(255, 79, 100, 0.58)';
    drawLiveOverlayStroke(activeStroke, col);
    updateLoupeMagnifier(pt, e.clientX, activeStroke.radius, activeStroke.mode === 'keep' ? '#3ddc84' : '#ff4f64');
  } else if (tool === 'maskRadial') {
    state.editor.localMask.centerX = pt.x;
    state.editor.localMask.centerY = pt.y;
    scheduleStudioReRender(true);
  } else if (tool === 'faceAnchor') {
    state.editor.portraitAnchor = { customSet: true, x: pt.x, y: pt.y, size: 0.28 };
    state.pickingFaceAnchor = false;
    syncAllUIFromState();
    updateCanvasInteractionMode();
    scheduleStudioReRender(true);
    showToast('已定位人臉中心，瘦臉與大眼將精準套用');
  }
});

el.compareContainer.addEventListener('pointermove', (e) => {
  if (activePointers.has(e.pointerId)) {
    activePointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
  }
  if (!activePointerMode) return;

  if (activePointerMode === 'pinch' && activePointers.size === 2) {
    const pts = Array.from(activePointers.values());
    const dist = Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y);
    const midX = (pts[0].x + pts[1].x) * 0.5;
    const midY = (pts[0].y + pts[1].y) * 0.5;
    if (pinchStartDist > 8) {
      state.stageZoom = Math.max(1.0, Math.min(6.0, pinchStartZoom * (dist / pinchStartDist)));
      state.stagePanX = pinchInitPanX + (midX - pinchMidX);
      state.stagePanY = pinchInitPanY + (midY - pinchMidY);
      if (state.stageZoom > 1.05) {
        state.studioSplitEnabled = false;
        applyCompareVisualState();
      }
      syncStageTransformUI();
    }
    return;
  }

  if (activePointerMode === 'pan') {
    state.stagePanX = panInitX + (e.clientX - panStartX);
    state.stagePanY = panInitY + (e.clientY - panStartY);
    syncStageTransformUI();
    return;
  }

  if (activePointerMode === 'compare') {
    const rect = el.compareContainer.getBoundingClientRect();
    setCompareSplit((e.clientX - rect.left) / Math.max(1, rect.width));
    return;
  }

  const pt = clientToImageNorm(e.clientX, e.clientY);
  if (activePointerMode === 'maskRadial') {
    state.editor.localMask.centerX = pt.x;
    state.editor.localMask.centerY = pt.y;
    scheduleStudioReRender();
    return;
  }

  if (activeStroke) {
    activeStroke.points.push(pt);
    const col =
      activePointerMode === 'heal'
        ? 'rgba(255, 79, 100, 0.62)'
        : activePointerMode === 'maskBrush'
        ? 'rgba(245, 168, 196, 0.55)'
        : activeStroke.mode === 'keep'
        ? 'rgba(61, 220, 132, 0.58)'
        : 'rgba(255, 79, 100, 0.58)';
    drawLiveOverlayStroke(activeStroke, col);
    updateLoupeMagnifier(
      pt,
      e.clientX,
      activeStroke.radius,
      activePointerMode === 'bgRefine' ? (activeStroke.mode === 'keep' ? '#3ddc84' : '#ff4f64') : '#f5a8c4'
    );
  }
});

const finishPointerAction = (e) => {
  if (e && activePointers.has(e.pointerId)) {
    activePointers.delete(e.pointerId);
  }
  hideLoupeMagnifier();

  if (!activePointerMode) return;
  const ctx = el.studioOverlayCanvas.getContext('2d');
  ctx.clearRect(0, 0, el.studioOverlayCanvas.width, el.studioOverlayCanvas.height);

  if (activeStroke) {
    if (activePointerMode === 'heal') {
      state.editor.heal.strokes.push(activeStroke);
      scheduleStudioReRender(true);
      showToast('已完成污點／雜物無縫修補');
    } else if (activePointerMode === 'maskBrush') {
      state.editor.localMask.strokes.push(activeStroke);
      scheduleStudioReRender(true);
    } else if (activePointerMode === 'bgRefine') {
      state.editor.bgRemoval.refineStrokes.push(activeStroke);
      state.editor.bgRemoval.redoStrokes = [];
      scheduleStudioReRender(true);
    }
  }
  activeStroke = null;
  if (activePointers.size === 0) {
    activePointerMode = null;
  }
};

el.compareContainer.addEventListener('pointerup', finishPointerAction);
el.compareContainer.addEventListener('pointercancel', finishPointerAction);

// ==================== Real-ESRGAN AI Upscale & Export ====================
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

el.btnClearAI.addEventListener('click', () => {
  state.studioAIBaseCanvas = null;
  scheduleStudioReRender(true);
  showToast('已還原為 Real-ESRGAN 前原圖');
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
    updateProgress(0.99, '合成所有修圖與高畫質對比...');
    await new Promise((r) => setTimeout(r, 15));

    renderStudioPreview();
    showToast('Real-ESRGAN 畫質修復完成！左右拖曳對比前後細節');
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

el.btnSaveStudioTop.addEventListener('click', async () => {
  if (!state.studioSourceCanvas) return;
  showToast('正在以最高畫質渲染匯出...');
  await new Promise((r) => setTimeout(r, 20));
  const rawBase = state.studioAIBaseCanvas || state.studioSourceCanvas;
  const { after } = runFullEditorPipeline(rawBase, {
    maxEdge: null,
    includeMaskOverlay: false,
  });
  const isPNG = state.editor.bgRemoval.enabled && state.editor.bgRemoval.mode === 'transparent';
  const ext = isPNG ? 'png' : 'jpg';
  const suffix = state.editor.bgRemoval.enabled
    ? 'Cutout'
    : state.studioAIBaseCanvas
    ? 'RealESRGAN'
    : 'ProEdit';
  await exportCanvasImage(after, `FlashCamG7_${suffix}_${Date.now()}.${ext}`, isPNG);
});

async function exportCanvasImage(canvas, filename, asPNG = false) {
  const mime = asPNG ? 'image/png' : 'image/jpeg';
  const blob = await new Promise((resolve) => canvas.toBlob(resolve, mime, asPNG ? undefined : 0.96));
  if (!blob) {
    showToast('圖片匯出失敗');
    return;
  }

  const file = new File([blob], filename, { type: mime });
  if (navigator.canShare && navigator.canShare({ files: [file] })) {
    try {
      await navigator.share({ files: [file], title: 'FlashCam G7 專業修圖成果' });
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
  showToast(`已下載${asPNG ? '透明 PNG' : '高畫質照片'}（${canvas.width}×${canvas.height}）`);
}

// ==================== Init ====================
syncAllUIFromState();
renderPresetStrip();
updateEngineBadge();
