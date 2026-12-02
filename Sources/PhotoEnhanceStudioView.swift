import PhotosUI
import SwiftUI
import UIKit

/// Real-ESRGAN AI 相簿修復工作坊：
/// - 支援從 iPhone 相簿匯入任意舊照／糊照，或直接編輯剛剛拍攝的照片
/// - 支援 Real-ESRGAN 1x 畫質修復 / 2x 超清 / 4x 極致超解析
/// - 支援同步套用目前選定的林襄／G7x2 濾鏡、美肌與復古 CCD 日期戳記
/// - 內建互動式「滑動前後對比拉桿（Before / After）」
struct PhotoEnhanceStudioView: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var camera: CameraManager
    let initialImage: UIImage?

    @State private var pickerItem: PhotosPickerItem?
    @State private var sourceImage: UIImage?
    @State private var enhancedImage: UIImage?

    @State private var selectedMode: AIEnhanceMode = .upscale2x
    @State private var applyCurrentFilter: Bool = true
    @State private var applyDateStamp: Bool = false

    @State private var isProcessing: Bool = false
    @State private var progressValue: Double = 0.0
    @State private var progressMessage: String = ""
    @State private var splitPosition: CGFloat = 0.5
    @State private var currentTask: Task<Void, Never>?
    @State private var savedBanner: String?

    private let accentPink = Color(red: 0.96, green: 0.66, blue: 0.77)

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.04, green: 0.04, blue: 0.05)
                    .ignoresSafeArea()

                VStack(spacing: 12) {
                    backendBadge

                    previewCanvas
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if isProcessing {
                        progressBar
                    }

                    controlsCard
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)

                if let banner = savedBanner {
                    VStack {
                        Text(banner)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(Color.black.opacity(0.85))
                            .overlay(Capsule().stroke(accentPink.opacity(0.6), lineWidth: 1))
                            .clipShape(Capsule())
                            .padding(.top, 12)
                        Spacer()
                    }
                    .transition(.opacity)
                }
            }
            .navigationTitle("Real-ESRGAN AI 修復")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("關閉") {
                        currentTask?.cancel()
                        dismiss()
                    }
                    .foregroundColor(.white.opacity(0.85))
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        HStack(spacing: 4) {
                            Image(systemName: "photo.badge.plus")
                            Text("匯入照片")
                        }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(accentPink)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if sourceImage == nil {
                sourceImage = initialImage ?? camera.lastCapturedImage
            }
            applyDateStamp = camera.isDateStampEnabled
        }
        .onChange(of: pickerItem) { newItem in
            guard let newItem = newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let uiImg = UIImage(data: data) {
                    await MainActor.run {
                        currentTask?.cancel()
                        isProcessing = false
                        sourceImage = uiImg
                        enhancedImage = nil
                        splitPosition = 0.5
                    }
                }
            }
        }
    }

    private var backendBadge: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(RealESRGANEngine.shared.isCoreMLAvailable ? Color.green : Color.orange)
                .frame(width: 7, height: 7)
            Text(RealESRGANEngine.shared.backendLabel)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white.opacity(0.85))
            Spacer()
            if let img = enhancedImage ?? sourceImage {
                Text("\(Int(img.size.width * img.scale))×\(Int(img.size.height * img.scale))")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(accentPink)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.white.opacity(0.07))
        .clipShape(Capsule())
    }

    @ViewBuilder
    private var previewCanvas: some View {
        if let src = sourceImage, let dst = enhancedImage {
            CompareSliderView(
                beforeImage: src,
                afterImage: dst,
                split: $splitPosition,
                accentColor: accentPink
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )
        } else if let src = sourceImage {
            ZStack {
                Color(red: 0.08, green: 0.08, blue: 0.10)
                Image(uiImage: src)
                    .resizable()
                    .scaledToFit()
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
                Text("從相簿匯入模糊、低畫質或舊照片\n使用 Real-ESRGAN AI 重建清晰細節")
                    .font(.system(size: 14))
                    .multilineTextAlignment(.center)
                    .foregroundColor(.white.opacity(0.75))

                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Text("選擇相簿照片")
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

    private var progressBar: some View {
        VStack(spacing: 6) {
            HStack {
                Text(progressMessage)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.9))
                Spacer()
                Text("\(Int(progressValue * 100))%")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(accentPink)
            }
            ProgressView(value: progressValue)
                .tint(accentPink)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var controlsCard: some View {
        VStack(spacing: 10) {
            // 模式選擇
            HStack(spacing: 8) {
                ForEach(AIEnhanceMode.allCases) { mode in
                    let active = selectedMode == mode
                    Button {
                        selectedMode = mode
                    } label: {
                        Text(mode.rawValue)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(active ? .white : .white.opacity(0.65))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(active ? accentPink.opacity(0.28) : Color.white.opacity(0.07))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(active ? accentPink : Color.white.opacity(0.12), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .disabled(isProcessing)
                }
            }

            Text(selectedMode.subtitle)
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.6))
                .frame(maxWidth: .infinity, alignment: .leading)

            // 疊加選項
            HStack(spacing: 12) {
                Toggle("同步套用濾鏡美肌", isOn: $applyCurrentFilter)
                    .font(.system(size: 12, weight: .semibold))
                    .tint(accentPink)
                Toggle("CCD 日期", isOn: $applyDateStamp)
                    .font(.system(size: 12, weight: .semibold))
                    .tint(accentPink)
            }

            // 動作按鈕
            HStack(spacing: 10) {
                Button {
                    if isProcessing {
                        currentTask?.cancel()
                        isProcessing = false
                    } else {
                        runEnhancement()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isProcessing ? "xmark.circle.fill" : "sparkles")
                        Text(isProcessing ? "取消運算" : "開始 Real-ESRGAN 強化")
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(isProcessing ? .white : .black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(isProcessing ? Color.red.opacity(0.75) : accentPink)
                    .clipShape(RoundedRectangle(cornerRadius: 13))
                }
                .disabled(sourceImage == nil)

                if let readyImage = enhancedImage, !isProcessing {
                    Button {
                        camera.saveUIImageToPhotoLibrary(readyImage, toastPrefix: "AI 修復照已存相簿")
                        showBanner("已儲存至 iPhone 系統相簿")
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "square.and.arrow.down")
                            Text("存相簿")
                        }
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(Color.white.opacity(0.15))
                        .overlay(
                            RoundedRectangle(cornerRadius: 13)
                                .stroke(accentPink.opacity(0.6), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 13))
                    }
                }
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func runEnhancement() {
        guard let input = sourceImage else { return }
        isProcessing = true
        progressValue = 0.02
        progressMessage = "初始化 Real-ESRGAN..."
        enhancedImage = nil

        let mode = selectedMode
        let params = camera.filterParams
        let shouldFilter = applyCurrentFilter
        let shouldStamp = applyDateStamp

        currentTask = Task {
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
            guard var output = srResult else {
                await MainActor.run {
                    self.isProcessing = false
                    self.showBanner("AI 運算失敗，請重試")
                }
                return
            }

            if shouldFilter, let cg = output.cgImage {
                let ci = CIImage(cgImage: cg)
                let filtered = FilterEngine.shared.apply(to: ci, params: params, bypass: false, isHighRes: true)
                if let filteredCG = FilterEngine.shared.renderCGImage(from: filtered) {
                    output = UIImage(cgImage: filteredCG, scale: 1.0, orientation: .up)
                }
            }

            if shouldStamp {
                output = FilterEngine.shared.overlayCCDDateStamp(on: output)
            }

            await MainActor.run {
                self.enhancedImage = output
                self.splitPosition = 0.5
                self.isProcessing = false
                self.showBanner("強化完成！左右拖曳即可對比前後畫質")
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

/// 互動式滑動前後對比檢視器（Before / After Split Slider）
struct CompareSliderView: View {
    let beforeImage: UIImage
    let afterImage: UIImage
    @Binding var split: CGFloat
    let accentColor: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let dividerX = max(16, min(w - 16, w * split))

            ZStack {
                Color(red: 0.07, green: 0.07, blue: 0.09)

                // 右側（底層）：AI 強化後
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
                        .overlay(
                            Circle().stroke(accentColor, lineWidth: 2)
                        )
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
                        Text("Real-ESRGAN AI")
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
