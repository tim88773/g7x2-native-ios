import PhotosUI
import SwiftUI
import UIKit

/// 四大分類修圖與實用 AI 工作坊（原生 SwiftUI + Core Image + Vision + Real-ESRGAN Core ML）
struct PhotoEnhanceStudioView: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var camera: CameraManager
    @ObservedObject var customStore: CustomPresetStore
    let initialImage: UIImage?

    // 圖片載入與渲染狀態
    @State private var pickerItem: PhotosPickerItem?
    @State private var bgPickerItem: PhotosPickerItem?
    @State private var sourceImage: UIImage?
    @State private var aiBaseImage: UIImage?
    @State private var customBgImage: UIImage?

    @State private var previewBeforeImage: UIImage?
    @State private var previewAfterImage: UIImage?
    @State private var previewIsTransparent: Bool = false

    // 編輯參數狀態（獨立副本，方便在工作坊盡情調色與還原）
    @State private var editor = PhotoEditorState()
    @State private var editParams: FilterParams = FilterPreset.linxiangFull.defaultParams
    @State private var selectedPreset: FilterPreset = .linxiangFull
    @State private var selectedScene: ScenePreset?
    @State private var selectedCustomID: UUID?
    @State private var applyFilter: Bool = true
    @State private var applyDateStamp: Bool = false

    // UI 分頁與工具狀態
    enum StudioCategory: String, CaseIterable, Identifiable {
        case compLight = "1.構圖光影"
        case localRetouch = "2.局部修復"
        case colorStyle = "3.色彩風格"
        case aiTools = "4.實用 AI"
        var id: String { rawValue }
    }

    enum StudioSubTool: String, Identifiable {
        case cropPersp = "裁切與透視"
        case lightTone = "曝光與光影"
        case detailSharp = "銳化與降噪"
        case spotHeal = "污點／雜物移除"
        case localMask = "局部遮罩"
        case portraitBeauty = "人像美顏"
        case sceneGallery = "✨ 一鍵場景"
        case wbSat = "白平衡"
        case hslMixer = "HSL 單色"
        case filterPresets = "濾鏡預設"
        case aiBgRemove = "一鍵去背換底"
        case aiOutpaint = "AI 擴圖填充"
        case aiUpscale = "畫質修復放大"
        var id: String { rawValue }
    }

    enum BgRefineBrushMode {
        case none, keep, erase
    }

    @State private var activeCategory: StudioCategory = .compLight
    @State private var activeSub: StudioSubTool = .cropPersp
    @State private var activeHSLChannel: HSLColorChannel = .red
    @State private var healBrushActive: Bool = true
    @State private var bgRefineMode: BgRefineBrushMode = .none

    // 對比、縮放平移與筆刷狀態
    @State private var splitEnabled: Bool = true
    @State private var splitPosition: CGFloat = 0.5
    @State private var holdingOriginal: Bool = false
    @State private var liveStrokePoints: [CGPoint] = []
    @State private var stageZoom: CGFloat = 1.0
    @State private var stagePan: CGSize = .zero
    @State private var stagePanMode: Bool = false

    // AI Real-ESRGAN 與匯出狀態
    @State private var selectedAIMode: AIEnhanceMode = .upscale2x
    @State private var isProcessingAI: Bool = false
    @State private var isExporting: Bool = false
    @State private var progressValue: Double = 0.0
    @State private var progressMessage: String = ""
    @State private var aiTask: Task<Void, Never>?
    @State private var renderTask: Task<Void, Never>?
    @State private var savedBanner: String?

    @State private var showSavePresetAlert = false
    @State private var newPresetName = ""

    private let accentPink = Color(red: 0.96, green: 0.66, blue: 0.77)

    private var activeCanvasMode: InteractiveCanvasMode {
        guard sourceImage != nil else { return .compare }
        if stagePanMode { return .pan }
        if activeCategory == .localRetouch && activeSub == .spotHeal && healBrushActive {
            return .healBrush
        }
        if activeCategory == .localRetouch && activeSub == .localMask {
            if editor.localMask.mode == .brush { return .maskBrush }
            if editor.localMask.mode == .radial { return .radialDrag }
        }
        if activeCategory == .aiTools && activeSub == .aiBgRemove && editor.bgRemoval.enabled && bgRefineMode != .none {
            return bgRefineMode == .keep ? .bgRefineKeep : .bgRefineErase
        }
        if stageZoom > 1.05 && !splitEnabled {
            return .pan
        }
        return .compare
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.04, green: 0.04, blue: 0.05)
                    .ignoresSafeArea()

                VStack(spacing: 8) {
                    statusHeader

                    previewStage
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if isProcessingAI {
                        progressBar
                    }

                    categoryBar

                    toolPanelCard
                        .frame(height: 220)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 10)

                if let banner = savedBanner {
                    VStack {
                        Text(banner)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(Color.black.opacity(0.88))
                            .overlay(Capsule().stroke(accentPink.opacity(0.6), lineWidth: 1))
                            .clipShape(Capsule())
                            .padding(.top, 10)
                        Spacer()
                    }
                    .transition(.opacity)
                    .allowsHitTesting(false)
                }
            }
            .navigationTitle("專業修圖 / AI 工作坊")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("關閉") {
                        aiTask?.cancel()
                        renderTask?.cancel()
                        dismiss()
                    }
                    .foregroundColor(.white.opacity(0.85))
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    if sourceImage != nil {
                        Button("重設") {
                            resetAllEdits()
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.75))

                        Button {
                            exportFullResolution()
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: isExporting ? "hourglass" : "square.and.arrow.down")
                                Text(isExporting ? "匯出中" : "存相簿")
                            }
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(accentPink)
                            .clipShape(Capsule())
                        }
                        .disabled(isExporting || isProcessingAI)
                    } else {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            HStack(spacing: 4) {
                                Image(systemName: "photo.badge.plus")
                                Text("匯入")
                            }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(accentPink)
                        }
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            editParams = camera.filterParams
            selectedPreset = camera.selectedPreset
            selectedScene = camera.selectedScenePreset
            selectedCustomID = camera.selectedCustomPresetID
            applyDateStamp = camera.isDateStampEnabled
            if sourceImage == nil, let img = initialImage ?? camera.lastCapturedImage {
                loadNewSourceImage(img)
            }
        }
        .onChange(of: pickerItem) { newItem in
            guard let newItem = newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let uiImg = UIImage(data: data) {
                    await MainActor.run {
                        loadNewSourceImage(uiImg)
                    }
                }
            }
        }
        .onChange(of: bgPickerItem) { newItem in
            guard let newItem = newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let uiImg = UIImage(data: data) {
                    await MainActor.run {
                        customBgImage = uiImg
                        editor.bgRemoval.enabled = true
                        editor.bgRemoval.mode = .customImage
                        schedulePreviewRender(immediate: true)
                        showBanner("已套用自訂背景圖片")
                    }
                }
            }
        }
        .onChange(of: editor) { _ in
            schedulePreviewRender()
        }
        .onChange(of: editParams) { _ in
            schedulePreviewRender()
        }
        .onChange(of: applyFilter) { _ in
            schedulePreviewRender(immediate: true)
        }
        .onChange(of: applyDateStamp) { _ in
            schedulePreviewRender(immediate: true)
        }
        .alert("儲存自訂調色配方", isPresented: $showSavePresetAlert) {
            TextField("例如：日系清透人像", text: $newPresetName)
            Button("取消", role: .cancel) { newPresetName = "" }
            Button("儲存") {
                let saved = customStore.savePreset(name: newPresetName, params: editParams)
                selectedCustomID = saved.id
                showBanner("已儲存配方：\(saved.name)")
                newPresetName = ""
            }
        } message: {
            Text("將目前光影、白平衡、自然飽和度、HSL 與美顏設定儲存為專屬預設集。")
        }
    }

    // MARK: - 頂部狀態列
    private var statusHeader: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(RealESRGANEngine.shared.isCoreMLAvailable ? Color.green : Color.orange)
                .frame(width: 7, height: 7)
            Text(RealESRGANEngine.shared.backendLabel)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white.opacity(0.85))
                .lineLimit(1)
            Spacer()
            if let img = previewAfterImage ?? sourceImage {
                Text("\(Int(img.size.width * img.scale))×\(Int(img.size.height * img.scale))")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(accentPink)
            }
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Text("換照")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.14))
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.07))
        .clipShape(Capsule())
    }

    // MARK: - 互動預覽畫布區（支援左右滑動對比 ＋ 手指塗抹污點／局部遮罩／徑向拖曳）
    @ViewBuilder
    private var previewStage: some View {
        if let beforeImg = previewBeforeImage ?? sourceImage,
           let afterImg = previewAfterImage ?? sourceImage {
            ZStack {
                if previewIsTransparent {
                    CheckerboardView()
                } else {
                    Color(red: 0.07, green: 0.07, blue: 0.09)
                }

                if activeCanvasMode == .compare {
                    if holdingOriginal {
                        Image(uiImage: beforeImg)
                            .resizable()
                            .scaledToFit()
                    } else if splitEnabled {
                        CompareSliderView(
                            beforeImage: beforeImg,
                            afterImage: afterImg,
                            split: $splitPosition,
                            accentColor: accentPink,
                            rightBadgeText: rightBadgeTitle,
                            isTransparent: previewIsTransparent
                        )
                    } else {
                        Image(uiImage: afterImg)
                            .resizable()
                            .scaledToFit()
                    }
                } else {
                    InteractivePaintCanvasView(
                        image: afterImg,
                        mode: activeCanvasMode,
                        brushRadiusNorm: currentBrushRadiusNorm,
                        livePoints: $liveStrokePoints,
                        radialCenter: CGPoint(x: editor.localMask.centerX, y: editor.localMask.centerY),
                        zoom: $stageZoom,
                        pan: $stagePan,
                        onCommitStroke: { pts in
                            if activeCanvasMode == .healBrush {
                                editor.healStrokes.append(EditorBrushStroke(points: pts, radius: editor.healBrushSize))
                                showBanner("已完成污點／雜物無縫移除")
                            } else if activeCanvasMode == .maskBrush {
                                editor.localMask.strokes.append(EditorBrushStroke(points: pts, radius: editor.localMask.brushSize))
                            } else if activeCanvasMode == .bgRefineKeep || activeCanvasMode == .bgRefineErase {
                                let isKeep = (activeCanvasMode == .bgRefineKeep)
                                editor.bgRemoval.refineStrokes.append(
                                    EditorBrushStroke(points: pts, radius: editor.bgRemoval.refineBrushSize, isKeep: isKeep)
                                )
                            }
                        },
                        onMoveRadial: { pt in
                            editor.localMask.centerX = pt.x
                            editor.localMask.centerY = pt.y
                        }
                    )
                }

                // 頂部筆刷提示
                if activeCanvasMode != .compare {
                    VStack {
                        Text(canvasModeHintText)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.82))
                            .overlay(Capsule().stroke(accentPink.opacity(0.65), lineWidth: 1))
                            .clipShape(Capsule())
                            .padding(.top, 8)
                        Spacer()
                    }
                    .allowsHitTesting(false)
                }

                // 底部快捷浮列：對比滑桿 / 縮放平移（1x~6x）/ 按住原圖
                VStack {
                    Spacer()
                    HStack(spacing: 6) {
                        Button {
                            if stageZoom > 1.05 {
                                stageZoom = 1.0
                                stagePan = .zero
                                stagePanMode = false
                            }
                            if activeCanvasMode != .compare {
                                healBrushActive = false
                                bgRefineMode = .none
                                stagePanMode = false
                                splitEnabled = true
                            } else {
                                splitEnabled.toggle()
                            }
                        } label: {
                            Text(splitEnabled && activeCanvasMode == .compare ? "◧ 對比" : "◧ 對比")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(splitEnabled && activeCanvasMode == .compare ? .black : .white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(splitEnabled && activeCanvasMode == .compare ? accentPink : Color.black.opacity(0.65))
                                .clipShape(Capsule())
                        }

                        Spacer()

                        // 放大精修縮放平移列
                        HStack(spacing: 2) {
                            Button {
                                setStageZoom(stageZoom / 1.45)
                            } label: {
                                Text("－")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 5)
                            }
                            Button {
                                stageZoom = 1.0
                                stagePan = .zero
                                stagePanMode = false
                            } label: {
                                Text(stageZoom >= 1.05 ? String(format: "%.1fx", stageZoom) : "1x")
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(accentPink)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 5)
                            }
                            Button {
                                setStageZoom(stageZoom * 1.45)
                            } label: {
                                Text("＋")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 5)
                            }
                            Button {
                                if stageZoom <= 1.05 { setStageZoom(2.2) }
                                stagePanMode.toggle()
                            } label: {
                                Text("✋")
                                    .font(.system(size: 11))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 5)
                                    .background(stagePanMode ? accentPink : Color.clear)
                                    .clipShape(Capsule())
                            }
                        }
                        .padding(2)
                        .background(Color.black.opacity(0.72))
                        .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
                        .clipShape(Capsule())

                        Spacer()

                        Text("👁 原圖")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(holdingOriginal ? accentPink.opacity(0.55) : Color.black.opacity(0.65))
                            .clipShape(Capsule())
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { _ in
                                        if !holdingOriginal { holdingOriginal = true }
                                    }
                                    .onEnded { _ in
                                        holdingOriginal = false
                                    }
                            )
                    }
                    .padding(9)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )
        } else {
            VStack(spacing: 14) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 42))
                    .foregroundColor(accentPink)
                Text("匯入相簿照片，立即使用\n構圖透視 · 局部遮罩 · 污點移除 · HSL · AI 去背／擴圖／超解析")
                    .font(.system(size: 13.5))
                    .multilineTextAlignment(.center)
                    .foregroundColor(.white.opacity(0.75))

                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Text("從相簿選擇照片")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(accentPink)
                        .clipShape(Capsule())
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private var rightBadgeTitle: String {
        var tags: [String] = []
        if aiBaseImage != nil { tags.append("Real-ESRGAN") }
        if editor.outpaint != .none { tags.append("AI擴圖") }
        if editor.bgRemoval.enabled { tags.append("AI去背") }
        if applyFilter {
            if let sc = selectedScene {
                tags.append(sc.rawValue)
            } else if selectedPreset != .original {
                tags.append(selectedPreset.rawValue)
            }
        }
        return tags.isEmpty ? "編輯後" : tags.joined(separator: " + ")
    }

    private var currentBrushRadiusNorm: CGFloat {
        switch activeCanvasMode {
        case .healBrush: return editor.healBrushSize
        case .maskBrush: return editor.localMask.brushSize
        case .bgRefineKeep, .bgRefineErase: return editor.bgRemoval.refineBrushSize
        default: return 0.04
        }
    }

    private func setStageZoom(_ next: CGFloat) {
        let clamped = max(1.0, min(6.0, next))
        stageZoom = clamped
        if clamped <= 1.02 {
            stageZoom = 1.0
            stagePan = .zero
            stagePanMode = false
        } else {
            splitEnabled = false
        }
    }

    private var canvasModeHintText: String {
        switch activeCanvasMode {
        case .pan: return "✋ 拖曳移動放大畫面（雙指可捏合縮放）"
        case .healBrush: return "🖌 塗抹路人、電線或污點（點 ＋ 放大至 6x 精修）"
        case .maskBrush: return "🖌 塗抹想單獨調色的局部遮罩區域"
        case .radialDrag: return "⭕ 拖曳畫面即可移動徑向遮罩中心"
        case .bgRefineKeep: return "＋ 塗抹保留主體髮絲（點 ＋ 放大、✋ 移動畫面）"
        case .bgRefineErase: return "－ 塗抹擦除多餘背景（點 ＋ 放大、✋ 移動畫面）"
        case .compare: return ""
        }
    }

    private var progressBar: some View {
        VStack(spacing: 5) {
            HStack {
                Text(progressMessage)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.9))
                Spacer()
                Text("\(Int(progressValue * 100))%")
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    .foregroundColor(accentPink)
            }
            ProgressView(value: progressValue)
                .tint(accentPink)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - 四大主分類切換列
    private var categoryBar: some View {
        HStack(spacing: 5) {
            ForEach(StudioCategory.allCases) { cat in
                let active = activeCategory == cat
                Button {
                    activeCategory = cat
                    switch cat {
                    case .compLight: activeSub = .cropPersp
                    case .localRetouch: activeSub = .spotHeal
                    case .colorStyle: activeSub = .sceneGallery
                    case .aiTools: activeSub = .aiBgRemove
                    }
                } label: {
                    Text(cat.rawValue)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(active ? .black : .white.opacity(0.72))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(active ? accentPink : Color.white.opacity(0.07))
                        .clipShape(RoundedRectangle(cornerRadius: 11))
                }
            }
        }
    }

    private var currentSubTools: [StudioSubTool] {
        switch activeCategory {
        case .compLight: return [.cropPersp, .lightTone, .detailSharp]
        case .localRetouch: return [.spotHeal, .localMask, .portraitBeauty]
        case .colorStyle: return [.sceneGallery, .wbSat, .hslMixer, .filterPresets]
        case .aiTools: return [.aiBgRemove, .aiOutpaint, .aiUpscale]
        }
    }

    // MARK: - 工具控制卡片
    private var toolPanelCard: some View {
        VStack(spacing: 8) {
            // 子工具切換膠囊
            HStack(spacing: 6) {
                ForEach(currentSubTools) { sub in
                    let active = activeSub == sub
                    Button {
                        activeSub = sub
                    } label: {
                        Text(sub.rawValue)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(active ? .white : .white.opacity(0.62))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(active ? accentPink.opacity(0.28) : Color.white.opacity(0.05))
                            .overlay(
                                Capsule().stroke(active ? accentPink : Color.white.opacity(0.12), lineWidth: 1)
                            )
                            .clipShape(Capsule())
                    }
                }
            }

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 9) {
                    switch activeSub {
                    case .cropPersp: cropPerspPanel
                    case .lightTone: lightTonePanel
                    case .detailSharp: detailSharpPanel
                    case .spotHeal: spotHealPanel
                    case .localMask: localMaskPanel
                    case .portraitBeauty: portraitBeautyPanel
                    case .sceneGallery: sceneGalleryPanel
                    case .wbSat: wbSatPanel
                    case .hslMixer: hslMixerPanel
                    case .filterPresets: filterPresetsPanel
                    case .aiBgRemove: aiBgRemovePanel
                    case .aiOutpaint: aiOutpaintPanel
                    case .aiUpscale: aiUpscalePanel
                    }
                }
                .padding(.top, 2)
                .padding(.bottom, 4)
            }
        }
        .padding(11)
        .background(Color.white.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - 1. 基礎構圖與光影面板
    private var cropPerspPanel: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(CropAspectOption.allCases) { opt in
                        chipButton(opt.rawValue, active: editor.geometry.aspect == opt) {
                            editor.geometry.aspect = opt
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                miniActionButton("↺ 左轉") { editor.geometry.rotate90 = (editor.geometry.rotate90 + 270) % 360 }
                miniActionButton("↻ 右轉") { editor.geometry.rotate90 = (editor.geometry.rotate90 + 90) % 360 }
                miniActionButton("⇄ 翻轉", active: editor.geometry.flipH) { editor.geometry.flipH.toggle() }
                miniActionButton("⇅ 倒置", active: editor.geometry.flipV) { editor.geometry.flipV.toggle() }
                miniActionButton("重設") { editor.geometry = GeometryParams() }
            }

            studioSlider("水平線拉正", String(format: "%+.1f°", editor.geometry.straighten), $editor.geometry.straighten, -45...45)
            HStack(spacing: 10) {
                studioSlider("垂直透視", String(format: "%+.0f", editor.geometry.perspectiveV), $editor.geometry.perspectiveV, -40...40)
                studioSlider("水平透視", String(format: "%+.0f", editor.geometry.perspectiveH), $editor.geometry.perspectiveH, -40...40)
            }
        }
    }

    private var lightTonePanel: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                studioSlider("曝光 EV", String(format: "%+.2f", editParams.exposure), $editParams.exposure, -1.5...1.5)
                studioSlider("亮度", String(format: "%+.0f", editParams.brightness * 100), $editParams.brightness, -0.5...0.5)
            }
            HStack(spacing: 10) {
                studioSlider("對比度", String(format: "%.2f", editParams.contrast), $editParams.contrast, 0.5...1.6)
                studioSlider("奶油柔光", "\(Int(editParams.bloom * 100))%", $editParams.bloom, 0...0.5)
            }
            HStack(spacing: 10) {
                studioSlider("高光", String(format: "%+.0f", editParams.highlights * 100), $editParams.highlights, -1...1)
                studioSlider("陰影", String(format: "%+.0f", editParams.shadows * 100), $editParams.shadows, -1...1)
            }
        }
    }

    private var detailSharpPanel: some View {
        VStack(spacing: 10) {
            studioSlider("邊緣銳利化", "+\(Int(editParams.sharpen * 100))", $editParams.sharpen, 0...1.0)
            studioSlider("低光源降噪", "\(Int(editParams.denoise * 100))%", $editParams.denoise, 0...1.0)
            Text("銳利化可強化眼眸與細節邊緣；低光降噪使用邊緣保護演算法減少暗部顆粒，保持畫面乾淨。")
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.6))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - 2. 局部微調與修復面板
    private var spotHealPanel: some View {
        VStack(spacing: 9) {
            HStack(spacing: 6) {
                miniActionButton(healBrushActive ? "🖌 消除筆刷：開" : "🖌 消除筆刷：關", active: healBrushActive) {
                    healBrushActive.toggle()
                }
                miniActionButton("↶ 復原一筆") {
                    if !editor.healStrokes.isEmpty { editor.healStrokes.removeLast() }
                }
                miniActionButton("清除全部") {
                    editor.healStrokes.removeAll()
                }
            }
            studioSlider("消除筆刷大小", "\(Int(editor.healBrushSize * 1000))%", Binding(
                get: { Double(editor.healBrushSize) },
                set: { editor.healBrushSize = CGFloat($0) }
            ), 0.015...0.12)
            Text("在上方照片直接塗抹路人、電線、痘痘或灰塵，放開手指即以周圍紋理無縫修補。")
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.6))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var localMaskPanel: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(LocalMaskMode.allCases) { mode in
                        chipButton(mode.rawValue, active: editor.localMask.mode == mode) {
                            editor.localMask.mode = mode
                            if mode != .none && abs(editor.localMask.exposure) < 0.01 && abs(editor.localMask.saturation) < 0.01 {
                                editor.localMask.showOverlay = true
                            }
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                miniActionButton("紅區預覽", active: editor.localMask.showOverlay) { editor.localMask.showOverlay.toggle() }
                miniActionButton("反轉遮罩", active: editor.localMask.invert) { editor.localMask.invert.toggle() }
                if editor.localMask.mode == .brush {
                    miniActionButton("↶ 復原") {
                        if !editor.localMask.strokes.isEmpty { editor.localMask.strokes.removeLast() }
                    }
                    miniActionButton("清空") { editor.localMask.strokes.removeAll() }
                }
                miniActionButton("重設") { editor.localMask = LocalMaskParams() }
            }

            if editor.localMask.mode == .brush {
                studioSlider("遮罩筆刷大小", "\(Int(editor.localMask.brushSize * 100))%", Binding(
                    get: { Double(editor.localMask.brushSize) },
                    set: { editor.localMask.brushSize = CGFloat($0) }
                ), 0.03...0.18)
            } else if editor.localMask.mode == .radial {
                studioSlider("徑向半徑", "\(Int(editor.localMask.radius * 100))%", Binding(
                    get: { Double(editor.localMask.radius) },
                    set: { editor.localMask.radius = CGFloat($0) }
                ), 0.12...0.75)
            } else if editor.localMask.mode == .linear {
                studioSlider("漸層分割高度", "\(Int(editor.localMask.linearSplit * 100))%", Binding(
                    get: { Double(editor.localMask.linearSplit) },
                    set: { editor.localMask.linearSplit = CGFloat($0) }
                ), 0.1...0.9)
            }

            HStack(spacing: 10) {
                studioSlider("局部亮度", String(format: "%+.2f", editor.localMask.exposure), $editor.localMask.exposure, -1.5...1.5)
                studioSlider("局部對比", String(format: "%+.0f%%", editor.localMask.contrast * 100), $editor.localMask.contrast, -0.6...0.6)
            }
            HStack(spacing: 10) {
                studioSlider("局部色溫", String(format: "%+.0f", editor.localMask.temperature * 100), $editor.localMask.temperature, -1...1)
                studioSlider("局部飽和", String(format: "%+.0f%%", editor.localMask.saturation * 100), $editor.localMask.saturation, -1...1)
            }
            HStack(spacing: 10) {
                studioSlider("局部清晰", "\(Int(editor.localMask.clarity * 100))%", $editor.localMask.clarity, 0...1)
                studioSlider("邊緣羽化", "\(Int(editor.localMask.feather * 100))%", $editor.localMask.feather, 0.1...1)
            }
        }
    }

    private var portraitBeautyPanel: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                studioSlider("柔焦磨皮", "\(Int(editParams.skinSmooth * 100))%", $editParams.skinSmooth, 0...1)
                studioSlider("膚色提亮", "\(Int(editParams.skinBrighten * 100))%", $editParams.skinBrighten, 0...1)
            }
            HStack(spacing: 10) {
                studioSlider("氣色紅潤", "\(Int(editParams.rosyTone * 100))%", $editParams.rosyTone, 0...1)
                studioSlider("自然瘦臉", "\(Int(editParams.faceSlim * 100))%", $editParams.faceSlim, 0...1)
            }
            HStack(spacing: 10) {
                studioSlider("大眼明眸", "\(Int(editParams.eyeEnlarge * 100))%", $editParams.eyeEnlarge, 0...1)
                miniActionButton("重設美顏") {
                    editParams.skinSmooth = 0
                    editParams.skinBrighten = 0
                    editParams.rosyTone = 0
                    editParams.faceSlim = 0
                    editParams.eyeEnlarge = 0
                }
            }
        }
    }

    // MARK: - 3. 色彩與風格設定面板
    private var sceneGalleryPanel: some View {
        let cols = [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)]
        return VStack(spacing: 9) {
            LazyVGrid(columns: cols, spacing: 7) {
                ForEach(ScenePreset.allCases) { scene in
                    let active = selectedScene == scene
                    Button {
                        selectedScene = scene
                        selectedCustomID = nil
                        editParams = scene.params
                        applyFilter = true
                        if scene.enableDateStamp {
                            applyDateStamp = true
                        }
                        showBanner("已套用一鍵場景：\(scene.icon) \(scene.rawValue)")
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            ZStack(alignment: .trailing) {
                                LinearGradient(
                                    colors: scene.swatchColors,
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                .frame(height: 24)
                                .clipShape(RoundedRectangle(cornerRadius: 6))

                                Text(scene.icon)
                                    .font(.system(size: 12))
                                    .padding(.trailing, 5)
                            }
                            Text(scene.rawValue)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text(scene.subtitle)
                                .font(.system(size: 9))
                                .foregroundColor(.white.opacity(0.62))
                                .lineLimit(1)
                        }
                        .padding(6)
                        .background(active ? accentPink.opacity(0.28) : Color.white.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(active ? accentPink : Color.white.opacity(0.12), lineWidth: active ? 1.5 : 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }

            HStack(spacing: 10) {
                studioSlider("場景總強度", "\(Int(editParams.intensity * 100))%", $editParams.intensity, 0...1)
                studioSlider("底片顆粒", "\(Int(editParams.grain * 100))%", $editParams.grain, 0...1)
            }
            HStack(spacing: 10) {
                studioSlider("電影暗角", "\(Int(editParams.vignette * 100))%", $editParams.vignette, 0...1)
                studioSlider("復古褪色", "\(Int(editParams.fade * 100))%", $editParams.fade, 0...1)
            }
        }
    }

    private var wbSatPanel: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                studioSlider("色溫", "\(Int(editParams.coolTemp))K", $editParams.coolTemp, 3500...9500)
                studioSlider("色調", String(format: "%+.0f", editParams.pinkTint), $editParams.pinkTint, -50...50)
            }
            HStack(spacing: 10) {
                studioSlider("自然飽和度", String(format: "%+.0f", editParams.vibrance * 100), $editParams.vibrance, -1...1)
                studioSlider("鮮豔飽和度", "\(Int(editParams.saturation * 100))%", $editParams.saturation, 0...2)
            }
            Text("自然飽和度（Vibrance）優先提升低飽和色彩，同時保護人像膚色不發橘失真。")
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.6))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var hslMixerPanel: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(HSLColorChannel.allCases) { ch in
                    let active = activeHSLChannel == ch
                    let modified = !editParams.hsl[ch].isZero
                    Button {
                        activeHSLChannel = ch
                    } label: {
                        VStack(spacing: 2) {
                            Circle()
                                .fill(ch.swatchColor)
                                .frame(width: 15, height: 15)
                                .overlay(Circle().stroke(modified ? Color.white : Color.white.opacity(0.35), lineWidth: modified ? 2 : 1))
                            Text(ch.label)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(active ? .white : .white.opacity(0.65))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(active ? accentPink.opacity(0.28) : Color.white.opacity(0.05))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(active ? accentPink : Color.clear, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }

            let bandBinding = Binding<HSLBand>(
                get: { editParams.hsl[activeHSLChannel] },
                set: { editParams.hsl[activeHSLChannel] = $0 }
            )
            studioSlider("\(activeHSLChannel.label)色 · 色相", String(format: "%+.0f°", bandBinding.wrappedValue.hue), Binding(
                get: { bandBinding.wrappedValue.hue },
                set: { var b = bandBinding.wrappedValue; b.hue = $0; bandBinding.wrappedValue = b }
            ), -30...30)
            HStack(spacing: 10) {
                studioSlider("飽和度", String(format: "%+.0f", bandBinding.wrappedValue.saturation), Binding(
                    get: { bandBinding.wrappedValue.saturation },
                    set: { var b = bandBinding.wrappedValue; b.saturation = $0; bandBinding.wrappedValue = b }
                ), -100...100)
                studioSlider("明度", String(format: "%+.0f", bandBinding.wrappedValue.luminance), Binding(
                    get: { bandBinding.wrappedValue.luminance },
                    set: { var b = bandBinding.wrappedValue; b.luminance = $0; bandBinding.wrappedValue = b }
                ), -100...100)
            }
            HStack(spacing: 8) {
                miniActionButton("重設此色") { editParams.hsl[activeHSLChannel] = HSLBand() }
                miniActionButton("重設全部 HSL") { editParams.hsl = HSLAdjustments() }
            }
        }
    }

    private var filterPresetsPanel: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(customStore.presets) { custom in
                        let isSelected = selectedCustomID == custom.id
                        chipButton("★ \(custom.name)", active: isSelected) {
                            selectedCustomID = custom.id
                            selectedScene = nil
                            editParams = custom.params
                            applyFilter = true
                        }
                    }
                    ForEach(FilterPreset.allCases) { preset in
                        let isSelected = (selectedCustomID == nil && selectedScene == nil && selectedPreset == preset)
                        chipButton(preset.rawValue, active: isSelected) {
                            selectedCustomID = nil
                            selectedScene = nil
                            selectedPreset = preset
                            editParams = preset.defaultParams
                            if preset != .original { applyFilter = true }
                        }
                    }
                }
            }

            studioSlider("濾鏡總強度", "\(Int(editParams.intensity * 100))%", $editParams.intensity, 0...1)

            HStack(spacing: 10) {
                Toggle("套用調色", isOn: $applyFilter)
                    .font(.system(size: 11.5, weight: .semibold))
                    .tint(accentPink)
                Toggle("CCD 日期", isOn: $applyDateStamp)
                    .font(.system(size: 11.5, weight: .semibold))
                    .tint(accentPink)
                Button("★ 存配方") {
                    newPresetName = ""
                    showSavePresetAlert = true
                }
                .font(.system(size: 11.5, weight: .bold))
                .foregroundColor(accentPink)
            }
        }
    }

    // MARK: - 4. 實用 AI 功能面板
    private var aiBgRemovePanel: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Button {
                    editor.bgRemoval.enabled.toggle()
                    if !editor.bgRemoval.enabled {
                        bgRefineMode = .none
                        editor.bgRemoval.showMaskOverlay = false
                    } else {
                        splitEnabled = false
                    }
                    showBanner(editor.bgRemoval.enabled ? "已完成 Apple Vision 一鍵去背（可放大精修髮絲）" : "已關閉去背")
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "scissors")
                        Text(editor.bgRemoval.enabled ? "AI 去背：開" : "一鍵 AI 去背")
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(editor.bgRemoval.enabled ? .white : .black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(editor.bgRemoval.enabled ? accentPink.opacity(0.32) : accentPink)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(accentPink, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                miniActionButton("紅區檢視", active: editor.bgRemoval.showMaskOverlay) {
                    if !editor.bgRemoval.enabled { editor.bgRemoval.enabled = true }
                    editor.bgRemoval.showMaskOverlay.toggle()
                }

                PhotosPicker(selection: $bgPickerItem, matching: .images) {
                    Text("🖼 背景")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(BackgroundReplaceMode.allCases) { mode in
                        chipButton(mode.rawValue, active: editor.bgRemoval.enabled && editor.bgRemoval.mode == mode) {
                            editor.bgRemoval.enabled = true
                            editor.bgRemoval.mode = mode
                            splitEnabled = false
                        }
                    }
                }
            }

            // 放大手繪精修控制列
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    miniActionButton("一般檢視", active: bgRefineMode == .none && !stagePanMode) {
                        bgRefineMode = .none
                        stagePanMode = false
                    }
                    miniActionButton("＋保留主體", active: bgRefineMode == .keep && !stagePanMode) {
                        if !editor.bgRemoval.enabled { editor.bgRemoval.enabled = true }
                        stagePanMode = false
                        splitEnabled = false
                        bgRefineMode = .keep
                    }
                    miniActionButton("－擦除背景", active: bgRefineMode == .erase && !stagePanMode) {
                        if !editor.bgRemoval.enabled { editor.bgRemoval.enabled = true }
                        stagePanMode = false
                        splitEnabled = false
                        bgRefineMode = .erase
                    }
                    miniActionButton("↶ 復原") {
                        if !editor.bgRemoval.refineStrokes.isEmpty {
                            editor.bgRemoval.refineStrokes.removeLast()
                        }
                    }
                    miniActionButton("重設修邊") {
                        editor.bgRemoval.refineStrokes.removeAll()
                    }
                }
            }

            HStack(spacing: 10) {
                studioSlider("精修筆刷", "\(Int(editor.bgRemoval.refineBrushSize * 1000))", Binding(
                    get: { Double(editor.bgRemoval.refineBrushSize) },
                    set: { editor.bgRemoval.refineBrushSize = CGFloat($0) }
                ), 0.005...0.10)
                studioSlider("邊緣羽化", "\(Int(editor.bgRemoval.feather * 100))%", $editor.bgRemoval.feather, 0...1)
            }

            if editor.bgRemoval.mode == .bokeh {
                studioSlider("景深虛化強度", "\(Int(editor.bgRemoval.bokehStrength * 100))%", $editor.bgRemoval.bokehStrength, 0.2...1)
            }
        }
    }

    private var aiOutpaintPanel: some View {
        VStack(spacing: 9) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(OutpaintPreset.allCases) { opt in
                        chipButton(opt.rawValue, active: editor.outpaint == opt) {
                            editor.outpaint = opt
                            if opt != .none { showBanner("已套用 AI 擴圖：\(opt.rawValue)") }
                        }
                    }
                }
            }
            Text("向外智慧生成延伸背景紋理與光影，拯救構圖太擠的照片，免裁切主體即可轉為 1:1、3:4、9:16 或 16:9。")
                .font(.system(size: 11.5))
                .foregroundColor(.white.opacity(0.65))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var aiUpscalePanel: some View {
        VStack(spacing: 8) {
            HStack(spacing: 7) {
                ForEach(AIEnhanceMode.allCases) { mode in
                    let active = selectedAIMode == mode
                    Button {
                        selectedAIMode = mode
                    } label: {
                        Text(mode.rawValue)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(active ? .white : .white.opacity(0.65))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(active ? accentPink.opacity(0.28) : Color.white.opacity(0.06))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(active ? accentPink : Color.white.opacity(0.12), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .disabled(isProcessingAI)
                }
            }

            Text(selectedAIMode.subtitle)
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.62))
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                Button {
                    if isProcessingAI {
                        aiTask?.cancel()
                        isProcessingAI = false
                    } else {
                        runRealESRGAN()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isProcessingAI ? "xmark.circle.fill" : "sparkles")
                        Text(isProcessingAI ? "取消運算" : "開始 Real-ESRGAN 畫質修復")
                    }
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(isProcessingAI ? .white : .black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(isProcessingAI ? Color.red.opacity(0.78) : accentPink)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .disabled(sourceImage == nil)

                if aiBaseImage != nil && !isProcessingAI {
                    miniActionButton("還原 AI 前") {
                        aiBaseImage = nil
                        schedulePreviewRender(immediate: true)
                    }
                }
            }
        }
    }

    // MARK: - 共用小元件
    private func chipButton(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundColor(active ? .white : .white.opacity(0.7))
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(active ? accentPink.opacity(0.30) : Color.white.opacity(0.07))
                .overlay(Capsule().stroke(active ? accentPink : Color.white.opacity(0.12), lineWidth: 1))
                .clipShape(Capsule())
        }
    }

    private func miniActionButton(_ title: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(active ? accentPink : .white.opacity(0.85))
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(active ? accentPink.opacity(0.24) : Color.white.opacity(0.09))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(active ? accentPink : Color.white.opacity(0.12), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 9))
        }
    }

    private func studioSlider(
        _ title: String,
        _ valueText: String,
        _ value: Binding<Double>,
        _ range: ClosedRange<Double>
    ) -> some View {
        VStack(spacing: 1) {
            HStack {
                Text(title)
                    .font(.system(size: 10.5))
                    .foregroundColor(.white.opacity(0.75))
                Spacer()
                Text(valueText)
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
            }
            Slider(value: value, in: range)
                .tint(accentPink)
        }
    }

    // MARK: - 渲染、AI 強化與匯出邏輯
    private func loadNewSourceImage(_ img: UIImage) {
        aiTask?.cancel()
        renderTask?.cancel()
        isProcessingAI = false
        sourceImage = img
        aiBaseImage = nil
        editor = PhotoEditorState()
        bgRefineMode = .none
        stageZoom = 1.0
        stagePan = .zero
        stagePanMode = false
        splitEnabled = true
        splitPosition = 0.5
        schedulePreviewRender(immediate: true)
    }

    private func resetAllEdits() {
        editor = PhotoEditorState()
        aiBaseImage = nil
        bgRefineMode = .none
        stageZoom = 1.0
        stagePan = .zero
        stagePanMode = false
        selectedPreset = .original
        selectedScene = nil
        selectedCustomID = nil
        editParams = FilterPreset.original.defaultParams
        applyDateStamp = false
        schedulePreviewRender(immediate: true)
        showBanner("已還原所有修圖與 AI 變更")
    }

    private func schedulePreviewRender(immediate: Bool = false) {
        guard let base = aiBaseImage ?? sourceImage else { return }
        renderTask?.cancel()

        let edSnapshot = editor
        let paramsSnapshot = editParams
        let filterOn = applyFilter
        let stampOn = applyDateStamp
        let customBg = customBgImage

        renderTask = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 75_000_000)
                if Task.isCancelled { return }
            }

            let rendered = await Task.detached(priority: .userInitiated) {
                PhotoEditorEngine.shared.render(
                    source: base,
                    editorState: edSnapshot,
                    filterParams: paramsSnapshot,
                    applyFilter: filterOn,
                    applyDateStamp: stampOn,
                    customBackground: customBg,
                    maxPreviewDimension: 1080,
                    includeMaskOverlay: true
                )
            }.value

            if Task.isCancelled { return }
            if let res = rendered {
                await MainActor.run {
                    self.previewBeforeImage = res.beforeImage
                    self.previewAfterImage = res.afterImage
                    self.previewIsTransparent = res.isTransparentPNG
                }
            }
        }
    }

    private func runRealESRGAN() {
        guard let input = sourceImage else { return }
        isProcessingAI = true
        progressValue = 0.02
        progressMessage = "初始化 Real-ESRGAN..."

        let mode = selectedAIMode
        aiTask = Task {
            let srResult = await RealESRGANEngine.shared.enhance(
                image: input,
                mode: mode
            ) { pct, msg in
                DispatchQueue.main.async {
                    self.progressValue = pct
                    self.progressMessage = msg
                }
            }

            if Task.isCancelled { return }
            guard let output = srResult else {
                await MainActor.run {
                    self.isProcessingAI = false
                    self.showBanner("AI 運算失敗，請重試")
                }
                return
            }

            await MainActor.run {
                self.aiBaseImage = output
                self.splitEnabled = true
                self.splitPosition = 0.5
                self.isProcessingAI = false
                self.schedulePreviewRender(immediate: true)
                self.showBanner("Real-ESRGAN 畫質修復完成！")
            }
        }
    }

    private func exportFullResolution() {
        guard let base = aiBaseImage ?? sourceImage else { return }
        isExporting = true
        showBanner("正在渲染最高畫質成果...")

        let edSnapshot = editor
        let paramsSnapshot = editParams
        let filterOn = applyFilter
        let stampOn = applyDateStamp
        let customBg = customBgImage

        Task {
            let rendered = await Task.detached(priority: .userInitiated) {
                PhotoEditorEngine.shared.render(
                    source: base,
                    editorState: edSnapshot,
                    filterParams: paramsSnapshot,
                    applyFilter: filterOn,
                    applyDateStamp: stampOn,
                    customBackground: customBg,
                    maxPreviewDimension: nil,
                    includeMaskOverlay: false
                )
            }.value

            await MainActor.run {
                self.isExporting = false
                guard let res = rendered else {
                    self.showBanner("匯出渲染失敗，請重試")
                    return
                }
                let prefix = res.isTransparentPNG ? "透明去背 PNG 已存相簿" : "專業修圖照已存相簿"
                self.camera.saveUIImageToPhotoLibrary(
                    res.afterImage,
                    asPNG: res.isTransparentPNG,
                    toastPrefix: prefix
                )
                self.showBanner("已儲存至 iPhone 系統相簿")
            }
        }
    }

    private func showBanner(_ text: String) {
        withAnimation { savedBanner = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            if savedBanner == text {
                withAnimation { savedBanner = nil }
            }
        }
    }
}

// MARK: - 互動縮放平移、畫筆精修與徑向定位畫布

enum InteractiveCanvasMode {
    case compare
    case pan
    case healBrush
    case maskBrush
    case radialDrag
    case bgRefineKeep
    case bgRefineErase
}

struct InteractivePaintCanvasView: View {
    let image: UIImage
    let mode: InteractiveCanvasMode
    let brushRadiusNorm: CGFloat
    @Binding var livePoints: [CGPoint]
    let radialCenter: CGPoint
    @Binding var zoom: CGFloat
    @Binding var pan: CGSize
    let onCommitStroke: ([CGPoint]) -> Void
    let onMoveRadial: (CGPoint) -> Void

    @State private var dragStartPan: CGSize = .zero
    @State private var isPanning: Bool = false
    @State private var pinchBaseZoom: CGFloat = 1.0

    var body: some View {
        GeometryReader { geo in
            let drawRect = aspectFitRect(imageSize: image.size, containerSize: geo.size)
            let center = CGPoint(x: geo.size.width * 0.5, y: geo.size.height * 0.5)

            ZStack {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: geo.size.width, height: geo.size.height)

                if mode == .radialDrag {
                    let cx = drawRect.minX + radialCenter.x * drawRect.width
                    let cy = drawRect.minY + radialCenter.y * drawRect.height
                    Circle()
                        .stroke(Color(red: 0.96, green: 0.66, blue: 0.77), style: StrokeStyle(lineWidth: 2 / max(1, zoom), dash: [6, 4]))
                        .frame(width: 44 / max(1, zoom), height: 44 / max(1, zoom))
                        .position(x: cx, y: cy)
                        .allowsHitTesting(false)
                }

                if !livePoints.isEmpty {
                    let strokeColor: Color = {
                        switch mode {
                        case .healBrush, .bgRefineErase: return Color.red.opacity(0.60)
                        case .bgRefineKeep: return Color.green.opacity(0.58)
                        default: return Color(red: 0.96, green: 0.66, blue: 0.77).opacity(0.55)
                        }
                    }()
                    let lineWidth = max(4, brushRadiusNorm * min(drawRect.width, drawRect.height) * 2)

                    Path { path in
                        let first = denormalize(livePoints[0], in: drawRect)
                        path.move(to: first)
                        for p in livePoints.dropFirst() {
                            path.addLine(to: denormalize(p, in: drawRect))
                        }
                    }
                    .stroke(strokeColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                    .allowsHitTesting(false)
                }
            }
            .scaleEffect(zoom)
            .offset(pan)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if mode == .pan {
                            if !isPanning {
                                dragStartPan = pan
                                isPanning = true
                            }
                            let maxX = geo.size.width * max(0, zoom - 1) * 0.55
                            let maxY = geo.size.height * max(0, zoom - 1) * 0.55
                            pan = CGSize(
                                width: max(-maxX, min(maxX, dragStartPan.width + value.translation.width)),
                                height: max(-maxY, min(maxY, dragStartPan.height + value.translation.height))
                            )
                            return
                        }

                        // 將螢幕座標反轉平移與縮放，精準對應到放大 6x 下的圖片正規化座標！
                        let untransformed = CGPoint(
                            x: (value.location.x - center.x - pan.width) / max(0.1, zoom) + center.x,
                            y: (value.location.y - center.y - pan.height) / max(0.1, zoom) + center.y
                        )
                        let norm = normalize(untransformed, in: drawRect)
                        if mode == .radialDrag {
                            onMoveRadial(norm)
                        } else {
                            livePoints.append(norm)
                        }
                    }
                    .onEnded { _ in
                        isPanning = false
                        if mode != .pan && mode != .radialDrag && !livePoints.isEmpty {
                            let committed = livePoints
                            livePoints = []
                            onCommitStroke(committed)
                        }
                    }
            )
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { scale in
                        let next = max(1.0, min(6.0, pinchBaseZoom * scale))
                        zoom = next
                        if next <= 1.02 { pan = .zero }
                    }
                    .onEnded { _ in
                        pinchBaseZoom = zoom
                    }
            )
            .onAppear {
                pinchBaseZoom = zoom
            }
            .onChange(of: zoom) { newVal in
                pinchBaseZoom = newVal
            }
        }
    }

    private func aspectFitRect(imageSize: CGSize, containerSize: CGSize) -> CGRect {
        let imgRatio = max(1, imageSize.width) / max(1, imageSize.height)
        let boxRatio = max(1, containerSize.width) / max(1, containerSize.height)
        if imgRatio > boxRatio {
            let h = containerSize.width / imgRatio
            return CGRect(x: 0, y: (containerSize.height - h) * 0.5, width: containerSize.width, height: h)
        } else {
            let w = containerSize.height * imgRatio
            return CGRect(x: (containerSize.width - w) * 0.5, y: 0, width: w, height: containerSize.height)
        }
    }

    private func normalize(_ pt: CGPoint, in rect: CGRect) -> CGPoint {
        CGPoint(
            x: max(0, min(1, (pt.x - rect.minX) / max(1, rect.width))),
            y: max(0, min(1, (pt.y - rect.minY) / max(1, rect.height)))
        )
    }

    private func denormalize(_ norm: CGPoint, in rect: CGRect) -> CGPoint {
        CGPoint(
            x: rect.minX + norm.x * rect.width,
            y: rect.minY + norm.y * rect.height
        )
    }
}

// MARK: - 透明背景棋盤格檢視

struct CheckerboardView: View {
    var body: some View {
        Canvas { context, size in
            let cell: CGFloat = 14
            let cols = Int(ceil(size.width / cell))
            let rows = Int(ceil(size.height / cell))
            let light = Color(red: 0.22, green: 0.22, blue: 0.26)
            let dark = Color(red: 0.14, green: 0.14, blue: 0.18)
            for r in 0..<rows {
                for c in 0..<cols {
                    let rect = CGRect(x: CGFloat(c) * cell, y: CGFloat(r) * cell, width: cell, height: cell)
                    context.fill(Path(rect), with: .color((r + c).isMultiple(of: 2) ? light : dark))
                }
            }
        }
    }
}

// MARK: - 互動式滑動前後對比檢視器（Before / After Split Slider）

struct CompareSliderView: View {
    let beforeImage: UIImage
    let afterImage: UIImage
    @Binding var split: CGFloat
    let accentColor: Color
    var rightBadgeText: String = "編輯後"
    var isTransparent: Bool = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let dividerX = max(16, min(w - 16, w * split))

            ZStack {
                if !isTransparent {
                    Color(red: 0.07, green: 0.07, blue: 0.09)
                }

                // 右側（底層）：修圖／AI 處理後
                Image(uiImage: afterImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: w, height: h)

                // 左側（裁切疊層）：原圖
                Image(uiImage: beforeImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: w, height: h)
                    .mask(
                        HStack(spacing: 0) {
                            Rectangle().frame(width: dividerX)
                            Spacer(minLength: 0)
                        }
                    )

                // 分隔線與圓形拖曳把手
                ZStack {
                    Rectangle()
                        .fill(Color.white.opacity(0.9))
                        .frame(width: 2, height: h)
                        .shadow(color: .black.opacity(0.5), radius: 2)

                    Circle()
                        .fill(Color.black.opacity(0.75))
                        .frame(width: 36, height: 36)
                        .overlay(Circle().stroke(accentColor, lineWidth: 2))
                        .overlay(
                            Image(systemName: "arrow.left.and.right")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                        )
                }
                .position(x: dividerX, y: h * 0.5)

                // 頂部標籤
                VStack {
                    HStack {
                        Text("原圖")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.65))
                            .clipShape(Capsule())
                        Spacer()
                        Text(rightBadgeText)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(accentColor)
                            .clipShape(Capsule())
                    }
                    .padding(10)
                    Spacer()
                }
                .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let ratio = value.location.x / max(1, w)
                        split = max(0.04, min(0.96, ratio))
                    }
            )
        }
    }
}
