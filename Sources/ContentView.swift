import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var camera = CameraManager()

    @State private var showGrid = false
    @State private var showTunePanel = false
    @State private var shutterFlashOpacity: Double = 0.0
    @State private var focusPoint: CGPoint?
    @State private var lastPinchZoom: CGFloat = 1.0
    @State private var showLastPhotoSheet = false

    private let accentPink = Color(red: 0.96, green: 0.66, blue: 0.77)

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.04, blue: 0.05)
                .ignoresSafeArea()

            VStack(spacing: 10) {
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

            // 快門閃爍動畫
            Color.white
                .ignoresSafeArea()
                .opacity(shutterFlashOpacity)
                .allowsHitTesting(false)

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
        .sheet(isPresented: $showLastPhotoSheet) {
            if let img = camera.lastSavedThumbnail {
                ZStack {
                    Color.black.ignoresSafeArea()
                    VStack(spacing: 16) {
                        HStack {
                            Text("已自動存進系統相簿")
                                .font(.headline)
                                .foregroundColor(.white)
                            Spacer()
                            Button("完成") {
                                showLastPhotoSheet = false
                            }
                            .foregroundColor(accentPink)
                            .fontWeight(.bold)
                        }
                        .padding(.horizontal)
                        .padding(.top, 16)

                        Spacer()
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                            .cornerRadius(14)
                            .padding(.horizontal)
                        Spacer()
                    }
                }
            }
        }
    }

    // MARK: - 頂部工具列
    private var topBar: some View {
        HStack {
            Button {
                camera.toggleFlash()
            } label: {
                Image(systemName: camera.isFlashOn ? "bolt.fill" : "bolt.slash")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(camera.isFlashOn ? accentPink : .white)
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(camera.isFlashOn ? 0.18 : 0.08))
                    .clipShape(Circle())
            }

            Spacer()

            Text("12MP 原生直出")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(.white.opacity(0.85))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.08))
                .clipShape(Capsule())

            Spacer()

            HStack(spacing: 8) {
                Button {
                    showGrid.toggle()
                    camera.showToast(showGrid ? "九宮格：開" : "九宮格：關")
                } label: {
                    Image(systemName: "grid")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(showGrid ? accentPink : .white)
                        .frame(width: 42, height: 42)
                        .background(Color.white.opacity(showGrid ? 0.18 : 0.08))
                        .clipShape(Circle())
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showTunePanel.toggle()
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(showTunePanel ? accentPink : .white)
                        .frame(width: 42, height: 42)
                        .background(Color.white.opacity(showTunePanel ? 0.18 : 0.08))
                        .clipShape(Circle())
                }
            }
        }
        .padding(.top, 4)
    }

    // MARK: - 取景器畫面（支援點擊硬體對焦、雙指變焦、長按對比）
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

                // 原生硬體點擊對焦框
                if let pt = focusPoint {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.yellow, lineWidth: 1.8)
                        .frame(width: 72, height: 72)
                        .position(pt)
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

                // 底部焦段與長按對比列
                VStack {
                    Spacer()
                    HStack {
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
                    }
                    .overlay(alignment: .trailing) {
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
                        camera.focus(at: norm)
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
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.1), lineWidth: 1)
        )
    }

    // MARK: - 濾鏡微調面板
    private var tunePanel: some View {
        VStack(spacing: 8) {
            HStack {
                Text("濾鏡參數微調")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.7))
                Spacer()
                Button("重設") {
                    camera.filterParams = camera.selectedPreset.defaultParams
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(accentPink)
            }

            HStack(spacing: 14) {
                sliderItem(
                    title: "強度",
                    valueText: "\(Int(camera.filterParams.intensity * 100))%",
                    value: $camera.filterParams.intensity,
                    range: 0...1
                )
                sliderItem(
                    title: "清晰銳化",
                    valueText: "+\(Int(camera.filterParams.sharpen * 100))",
                    value: $camera.filterParams.sharpen,
                    range: 0...0.6
                )
            }

            HStack(spacing: 14) {
                sliderItem(
                    title: "畫面亮度",
                    valueText: String(format: "%+.2f", camera.filterParams.exposure),
                    value: $camera.filterParams.exposure,
                    range: -0.4...0.7
                )
                sliderItem(
                    title: "奶油柔光",
                    valueText: "\(Int(camera.filterParams.bloom * 100))%",
                    value: $camera.filterParams.bloom,
                    range: 0...0.5
                )
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func sliderItem(title: String, valueText: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(spacing: 2) {
            HStack {
                Text(title)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.7))
                Spacer()
                Text(valueText)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
            }
            Slider(value: value, in: range)
                .tint(accentPink)
        }
    }

    // MARK: - 濾鏡預設列
    private var presetStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(FilterPreset.allCases) { preset in
                    let isSelected = camera.selectedPreset == preset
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
            // 左下角最近拍攝縮圖
            Button {
                if camera.lastSavedThumbnail != nil {
                    showLastPhotoSheet = true
                }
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

            // 快門按鈕
            Button {
                let haptic = UIImpactFeedbackGenerator(style: .medium)
                haptic.impactOccurred()

                withAnimation(.easeOut(duration: 0.08)) {
                    shutterFlashOpacity = 0.75
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        shutterFlashOpacity = 0.0
                    }
                }
                camera.capturePhoto()
            } label: {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.92), lineWidth: 4)
                        .frame(width: 74, height: 74)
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
        .padding(.top, 4)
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
