import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var camera = CameraManager()
    @StateObject private var customStore = CustomPresetStore()

    @State private var showGrid = false
    @State private var showTunePanel = false
    @State private var shutterFlashOpacity: Double = 0.0
    @State private var focusPoint: CGPoint?
    @State private var lastPinchZoom: CGFloat = 1.0

    @State private var showAIStudioSheet = false
    @State private var studioInitialImage: UIImage?

    @State private var showSavePresetAlert = false
    @State private var newPresetName = ""

    private let accentPink = Color(red: 0.96, green: 0.66, blue: 0.77)

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.04, blue: 0.05)
                .ignoresSafeArea()

            VStack(spacing: 8) {
                topBar
                cameraViewport
                if showTunePanel {
                    tunePanel
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                presetStrip
                shutterRow
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            // 前鏡頭螢幕柔光補光環（自拍拍照瞬間全螢幕亮起柔光）
            if camera.isScreenFlashing {
                ZStack {
                    camera.screenFlashMode.glowColor
                        .ignoresSafeArea()
                    RoundedRectangle(cornerRadius: 36, style: .continuous)
                        .strokeBorder(Color.white, lineWidth: 28)
                        .blur(radius: 14)
                        .ignoresSafeArea()
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }

            // 快門閃爍動畫
            Color.white
                .ignoresSafeArea()
                .opacity(shutterFlashOpacity)
                .allowsHitTesting(false)

            // AI 後處理進度浮層
            if let aiText = camera.aiProcessingText {
                VStack {
                    Spacer()
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(accentPink)
                        Text(aiText)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(Color.black.opacity(0.86))
                    .overlay(Capsule().stroke(accentPink.opacity(0.6), lineWidth: 1))
                    .clipShape(Capsule())
                    .padding(.bottom, 120)
                }
                .allowsHitTesting(false)
            }

            // 狀態提示 Toast
            if let message = camera.statusMessage {
                VStack {
                    Text(message)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Color.black.opacity(0.82))
                        .overlay(
                            Capsule().stroke(accentPink.opacity(0.5), lineWidth: 1)
                        )
                        .clipShape(Capsule())
                        .padding(.top, 56)
                    Spacer()
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                camera.start()
            }
        }
        .onDisappear {
            camera.stop()
        }
        .onChange(of: camera.filterParams) { _ in
            camera.syncFilterState()
        }
        .onChange(of: camera.isComparingOriginal) { _ in
            camera.syncFilterState()
        }
        .onChange(of: camera.isFaceTrackingEnabled) { _ in
            camera.syncFilterState()
        }
        .onChange(of: camera.isDateStampEnabled) { _ in
            camera.syncFilterState()
        }
        .onChange(of: camera.autoAIEnhanceAfterCapture) { _ in
            camera.syncFilterState()
        }
        .sheet(isPresented: $showAIStudioSheet) {
            PhotoEnhanceStudioView(camera: camera, customStore: customStore, initialImage: studioInitialImage)
        }
        .alert("儲存自訂濾鏡配方", isPresented: $showSavePresetAlert) {
            TextField("例如：夜拍冷白美肌", text: $newPresetName)
            Button("取消", role: .cancel) {
                newPresetName = ""
            }
            Button("儲存") {
                let saved = customStore.savePreset(name: newPresetName, params: camera.filterParams)
                camera.selectedCustomPresetID = saved.id
                camera.showToast("已儲存配方：\(saved.name)")
                newPresetName = ""
            }
        } message: {
            Text("將目前的濾鏡強度、美肌、銳化、亮度與柔光參數存為專屬預設。")
        }
    }

    // MARK: - 頂部工具列
    private var topBar: some View {
        HStack(spacing: 6) {
            // 閃光燈 / 自拍螢幕柔光補光
            Button {
                camera.toggleFlash()
            } label: {
                let active = camera.isFrontCamera ? (camera.screenFlashMode != .off) : camera.isFlashOn
                HStack(spacing: 3) {
                    Image(systemName: camera.isFrontCamera
                          ? (active ? "sun.max.fill" : "sun.max")
                          : (active ? "bolt.fill" : "bolt.slash"))
                        .font(.system(size: 14, weight: .semibold))
                    if camera.isFrontCamera && active {
                        Text(camera.screenFlashMode == .softPink ? "粉" : "白")
                            .font(.system(size: 11, weight: .bold))
                    }
                }
                .foregroundColor(active ? accentPink : .white)
                .frame(height: 38)
                .padding(.horizontal, camera.isFrontCamera && active ? 10 : 0)
                .frame(minWidth: 38)
                .background(Color.white.opacity(active ? 0.18 : 0.08))
                .clipShape(Capsule())
            }

            // 倒數自拍（關 / 3s / 10s）
            Button {
                camera.cycleTimer()
            } label: {
                HStack(spacing: 2) {
                    Image(systemName: "timer")
                        .font(.system(size: 13, weight: .semibold))
                    if camera.timerMode != .off {
                        Text(camera.timerMode.label)
                            .font(.system(size: 11, weight: .bold))
                    }
                }
                .foregroundColor(camera.timerMode != .off ? accentPink : .white)
                .frame(height: 38)
                .padding(.horizontal, camera.timerMode != .off ? 9 : 0)
                .frame(minWidth: 38)
                .background(Color.white.opacity(camera.timerMode != .off ? 0.18 : 0.08))
                .clipShape(Capsule())
            }

            // 畫幅比例（3:4 / 1:1 / 9:16）
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    camera.cycleAspectRatio()
                }
            } label: {
                Text(camera.aspectRatio.rawValue)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
                    .frame(height: 38)
                    .padding(.horizontal, 10)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Capsule())
            }

            Spacer()

            // 相簿專業修圖與 AI 工作坊入口
            Button {
                studioInitialImage = nil
                showAIStudioSheet = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .bold))
                    Text("修圖/AI")
                        .font(.system(size: 11, weight: .bold))
                }
                .foregroundColor(.black)
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(accentPink)
                .clipShape(Capsule())
            }

            // 九宮格
            Button {
                showGrid.toggle()
                camera.showToast(showGrid ? "九宮格：開" : "九宮格：關")
            } label: {
                Image(systemName: "grid")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(showGrid ? accentPink : .white)
                    .frame(width: 38, height: 38)
                    .background(Color.white.opacity(showGrid ? 0.18 : 0.08))
                    .clipShape(Circle())
            }

            // 微調面板
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showTunePanel.toggle()
                }
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(showTunePanel ? accentPink : .white)
                    .frame(width: 38, height: 38)
                    .background(Color.white.opacity(showTunePanel ? 0.18 : 0.08))
                    .clipShape(Circle())
            }
        }
        .padding(.top, 2)
    }

    // MARK: - 取景器畫面（支援點擊硬體對焦、人臉追蹤框、雙指變焦、AI 自動超清、長按對比）
    private var cameraViewport: some View {
        GeometryReader { geo in
            ZStack {
                Color(red: 0.08, green: 0.08, blue: 0.10)

                if let cgImage = camera.previewImage {
                    Image(decorative: cgImage, scale: 1.0, orientation: .up)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else if camera.permissionDenied {
                    VStack(spacing: 12) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 36))
                            .foregroundColor(accentPink)
                        Text("請到 iPhone 設定開啟相機權限")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.85))
                    }
                } else {
                    ProgressView()
                        .tint(accentPink)
                }

                // 九宮格構圖輔助線
                if showGrid {
                    GridLinesView()
                        .allowsHitTesting(false)
                }

                // Vision 人臉優先對焦測光框
                if camera.isFaceTrackingEnabled {
                    ForEach(Array(camera.detectedFaceBoxes.enumerated()), id: \.offset) { _, box in
                        let rect = CGRect(
                            x: box.origin.x * geo.size.width,
                            y: box.origin.y * geo.size.height,
                            width: box.size.width * geo.size.width,
                            height: box.size.height * geo.size.height
                        )
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(accentPink.opacity(0.82), style: StrokeStyle(lineWidth: 1.5, dash: [8, 5]))
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                            .animation(.easeOut(duration: 0.18), value: box)
                            .allowsHitTesting(false)
                    }
                }

                // 原生硬體點擊對焦框
                if let pt = focusPoint {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.yellow, lineWidth: 1.8)
                        .frame(width: 72, height: 72)
                        .position(pt)
                        .allowsHitTesting(false)
                }

                // 復古 CCD 日期即時預覽角標
                if camera.isDateStampEnabled {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Text(ccdPreviewDateString)
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundColor(Color(red: 1.0, green: 0.62, blue: 0.24))
                                .shadow(color: Color(red: 1.0, green: 0.36, blue: 0.08).opacity(0.9), radius: 4)
                                .padding(.trailing, 14)
                                .padding(.bottom, 50)
                        }
                    }
                    .allowsHitTesting(false)
                }

                // 按住對比原圖浮標
                if camera.isComparingOriginal {
                    VStack {
                        Text("原圖")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.7))
                            .clipShape(Capsule())
                            .padding(.top, 14)
                        Spacer()
                    }
                    .allowsHitTesting(false)
                }

                // 倒數自拍大數字浮層
                if camera.countdownRemaining > 0 {
                    ZStack {
                        Color.black.opacity(0.28)
                        VStack(spacing: 8) {
                            Text("\(camera.countdownRemaining)")
                                .font(.system(size: 92, weight: .heavy, design: .rounded))
                                .foregroundColor(.white)
                                .shadow(color: accentPink.opacity(0.75), radius: 14)
                            Text("點快門可取消")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white.opacity(0.8))
                        }
                    }
                    .allowsHitTesting(false)
                }

                // 底部快捷列：左「AI 超清開關」· 中「焦段」· 右「長按對比」
                VStack {
                    Spacer()
                    HStack {
                        // 拍後自動 Real-ESRGAN 超清開關
                        Button {
                            camera.autoAIEnhanceAfterCapture.toggle()
                            camera.showToast(
                                camera.autoAIEnhanceAfterCapture
                                ? "拍後 Real-ESRGAN 超清：開"
                                : "拍後 Real-ESRGAN 超清：關"
                            )
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "wand.and.stars")
                                    .font(.system(size: 11, weight: .bold))
                                Text("AI超清")
                                    .font(.system(size: 11, weight: .bold))
                            }
                            .foregroundColor(camera.autoAIEnhanceAfterCapture ? .black : .white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(camera.autoAIEnhanceAfterCapture ? accentPink : Color.black.opacity(0.6))
                            .clipShape(Capsule())
                        }
                        .padding(.leading, 10)

                        Spacer()

                        HStack(spacing: 4) {
                            ForEach([1.0, 1.5, 2.0], id: \.self) { z in
                                Button {
                                    camera.setZoom(CGFloat(z))
                                } label: {
                                    Text(z == 1.5 ? "1.5x" : "\(Int(z))x")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(abs(camera.zoomFactor - CGFloat(z)) < 0.15 ? .white : .white.opacity(0.75))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 6)
                                        .background(abs(camera.zoomFactor - CGFloat(z)) < 0.15 ? accentPink.opacity(0.35) : Color.clear)
                                        .clipShape(Capsule())
                                }
                            }
                        }
                        .padding(3)
                        .background(Color.black.opacity(0.55))
                        .clipShape(Capsule())

                        Spacer()

                        // 長按對比原圖
                        HStack(spacing: 4) {
                            Image(systemName: "rectangle.lefthalf.inset.filled")
                                .font(.system(size: 12, weight: .semibold))
                            Text("對比")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(camera.isComparingOriginal ? accentPink.opacity(0.45) : Color.black.opacity(0.6))
                        .clipShape(Capsule())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { _ in
                                    if !camera.isComparingOriginal {
                                        camera.isComparingOriginal = true
                                    }
                                }
                                .onEnded { _ in
                                    camera.isComparingOriginal = false
                                }
                        )
                        .padding(.trailing, 10)
                    }
                    .padding(.bottom, 10)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture()
                    .onEnded { value in
                        let loc = value.location
                        focusPoint = loc
                        let norm = CGPoint(
                            x: max(0, min(1, loc.x / geo.size.width)),
                            y: max(0, min(1, loc.y / geo.size.height))
                        )
                        camera.focus(at: norm, isManual: true)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                            if focusPoint == loc {
                                focusPoint = nil
                            }
                        }
                    }
            )
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { value in
                        camera.setZoom(lastPinchZoom * value)
                    }
                    .onEnded { _ in
                        lastPinchZoom = camera.zoomFactor
                    }
            )
        }
        .aspectRatio(camera.aspectRatio.widthOverHeight, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.1), lineWidth: 1)
        )
    }

    private var ccdPreviewDateString: String {
        let f = DateFormatter()
        f.dateFormat = "''yy  MM  dd"
        return f.string(from: Date())
    }

    // MARK: - 濾鏡、美肌與相機參數微調面板
    private var tunePanel: some View {
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                Text("濾鏡與相機微調")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.75))
                Spacer()

                Button {
                    camera.isFaceTrackingEnabled.toggle()
                    camera.showToast(camera.isFaceTrackingEnabled ? "人臉優先對焦：開" : "人臉優先對焦：關")
                } label: {
                    Text(camera.isFaceTrackingEnabled ? "人臉對焦 ✓" : "人臉對焦")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(camera.isFaceTrackingEnabled ? .black : .white.opacity(0.75))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(camera.isFaceTrackingEnabled ? accentPink : Color.white.opacity(0.1))
                        .clipShape(Capsule())
                }

                Button {
                    camera.isDateStampEnabled.toggle()
                    camera.showToast(camera.isDateStampEnabled ? "復古 CCD 日期：開" : "復古 CCD 日期：關")
                } label: {
                    Text(camera.isDateStampEnabled ? "CCD日期 ✓" : "CCD日期")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(camera.isDateStampEnabled ? .black : .white.opacity(0.75))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(camera.isDateStampEnabled ? Color.orange : Color.white.opacity(0.1))
                        .clipShape(Capsule())
                }

                Button("存配方") {
                    newPresetName = ""
                    showSavePresetAlert = true
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(accentPink)

                Button("重設") {
                    camera.filterParams = camera.selectedPreset.defaultParams
                    camera.setExposureBias(0.0)
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white.opacity(0.7))
            }

            HStack(spacing: 12) {
                sliderItem(
                    title: "濾鏡強度",
                    valueText: "\(Int(camera.filterParams.intensity * 100))%",
                    value: $camera.filterParams.intensity,
                    range: 0...1
                )
                sliderItem(
                    title: "透亮美肌",
                    valueText: "\(Int(camera.filterParams.skinSmooth * 100))%",
                    value: $camera.filterParams.skinSmooth,
                    range: 0...1
                )
            }

            HStack(spacing: 12) {
                sliderItem(
                    title: "清晰銳化",
                    valueText: "+\(Int(camera.filterParams.sharpen * 100))",
                    value: $camera.filterParams.sharpen,
                    range: 0...0.6
                )
                sliderItem(
                    title: "奶油柔光",
                    valueText: "\(Int(camera.filterParams.bloom * 100))%",
                    value: $camera.filterParams.bloom,
                    range: 0...0.5
                )
            }

            HStack(spacing: 12) {
                sliderItem(
                    title: "畫面亮度",
                    valueText: String(format: "%+.2f", camera.filterParams.exposure),
                    value: $camera.filterParams.exposure,
                    range: -0.4...0.7
                )
                sliderItem(
                    title: "硬體曝光 EV",
                    valueText: String(format: "%+.1f", camera.exposureBias),
                    value: Binding(
                        get: { Double(camera.exposureBias) },
                        set: { camera.setExposureBias(Float($0)) }
                    ),
                    range: Double(camera.minExposureBias)...Double(camera.maxExposureBias)
                )
            }
        }
        .padding(11)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func sliderItem(title: String, valueText: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(spacing: 1) {
            HStack {
                Text(title)
                    .font(.system(size: 10.5))
                    .foregroundColor(.white.opacity(0.72))
                Spacer()
                Text(valueText)
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
            }
            Slider(value: value, in: range)
                .tint(accentPink)
        }
    }

    // MARK: - 濾鏡預設列（內建 6 組 + 自訂儲存配方）
    private var presetStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(customStore.presets) { custom in
                    let isSelected = camera.selectedCustomPresetID == custom.id
                    HStack(spacing: 4) {
                        Button {
                            camera.applyCustomPreset(custom)
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 9))
                                Text(custom.name)
                                    .font(.system(size: 12, weight: .bold))
                            }
                            .foregroundColor(isSelected ? .white : accentPink)
                        }
                        if isSelected {
                            Button {
                                customStore.deletePreset(id: custom.id)
                                camera.selectedCustomPresetID = nil
                                camera.showToast("已刪除自訂配方")
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 12))
                                    .foregroundColor(.white.opacity(0.75))
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(isSelected ? accentPink.opacity(0.32) : Color.white.opacity(0.07))
                    .overlay(
                        Capsule().stroke(isSelected ? accentPink : accentPink.opacity(0.4), lineWidth: 1)
                    )
                    .clipShape(Capsule())
                }

                ForEach(ScenePreset.allCases) { scene in
                    let isSelected = (camera.selectedCustomPresetID == nil && camera.selectedScenePreset == scene)
                    Button {
                        camera.applyScenePreset(scene)
                    } label: {
                        Text("\(scene.icon) \(scene.rawValue)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(isSelected ? .white : .white.opacity(0.75))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(isSelected ? accentPink.opacity(0.28) : Color.white.opacity(0.07))
                            .overlay(
                                Capsule().stroke(isSelected ? accentPink : Color.white.opacity(0.14), lineWidth: 1)
                            )
                            .clipShape(Capsule())
                    }
                }

                ForEach(FilterPreset.allCases) { preset in
                    let isSelected = (camera.selectedCustomPresetID == nil && camera.selectedScenePreset == nil && camera.selectedPreset == preset)
                    Button {
                        camera.selectedPreset = preset
                    } label: {
                        Text(preset.rawValue)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(isSelected ? .white : .white.opacity(0.65))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(isSelected ? accentPink.opacity(0.26) : Color.white.opacity(0.07))
                            .overlay(
                                Capsule().stroke(isSelected ? accentPink : Color.white.opacity(0.12), lineWidth: 1)
                            )
                            .clipShape(Capsule())
                    }
                }
            }
            .padding(.horizontal, 4)
        }
    }

    // MARK: - 底部快門列
    private var shutterRow: some View {
        HStack {
            // 左下角最近拍攝縮圖（點擊直接進入 Real-ESRGAN AI 修復工作坊）
            Button {
                studioInitialImage = camera.lastCapturedImage
                showAIStudioSheet = true
            } label: {
                Group {
                    if let thumb = camera.lastSavedThumbnail {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(systemName: "photo.on.rectangle")
                            .font(.system(size: 20))
                            .foregroundColor(.white.opacity(0.75))
                    }
                }
                .frame(width: 50, height: 50)
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.22), lineWidth: 1.2)
                )
            }

            Spacer()

            // 快門按鈕（倒數中可點取消）
            Button {
                camera.triggerCapture {
                    let haptic = UIImpactFeedbackGenerator(style: .medium)
                    haptic.impactOccurred()

                    withAnimation(.easeOut(duration: 0.08)) {
                        shutterFlashOpacity = 0.72
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
                        withAnimation(.easeOut(duration: 0.18)) {
                            shutterFlashOpacity = 0.0
                        }
                    }
                }
            } label: {
                ZStack {
                    Circle()
                        .stroke(camera.countdownRemaining > 0 ? Color.red : Color.white.opacity(0.92), lineWidth: 4)
                        .frame(width: 74, height: 74)
                    if camera.countdownRemaining > 0 {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.red)
                            .frame(width: 28, height: 28)
                    } else {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [.white, Color(red: 0.99, green: 0.88, blue: 0.93)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 60, height: 60)
                            .scaleEffect(camera.isCapturing ? 0.86 : 1.0)
                    }
                }
            }
            .disabled(camera.isCapturing)

            Spacer()

            // 切換前後鏡頭
            Button {
                lastPinchZoom = 1.0
                camera.switchCamera()
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath.camera")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 50, height: 50)
                    .background(Color.white.opacity(0.1))
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 2)
    }
}

/// 三分九宮格輔助線
struct GridLinesView: View {
    var body: some View {
        GeometryReader { geo in
            Path { path in
                let w = geo.size.width
                let h = geo.size.height
                path.move(to: CGPoint(x: w / 3, y: 0))
                path.addLine(to: CGPoint(x: w / 3, y: h))
                path.move(to: CGPoint(x: 2 * w / 3, y: 0))
                path.addLine(to: CGPoint(x: 2 * w / 3, y: h))
                path.move(to: CGPoint(x: 0, y: h / 3))
                path.addLine(to: CGPoint(x: w, y: h / 3))
                path.move(to: CGPoint(x: 0, y: 2 * h / 3))
                path.addLine(to: CGPoint(x: w, y: 2 * h / 3))
            }
            .stroke(Color.white.opacity(0.32), lineWidth: 0.8)
        }
    }
}
