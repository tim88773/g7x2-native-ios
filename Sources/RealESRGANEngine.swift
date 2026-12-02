import CoreImage
import CoreImage.CIFilterBuiltins
import CoreML
import UIKit

/// Real-ESRGAN AI 強化模式
enum AIEnhanceMode: String, CaseIterable, Identifiable {
    case restore1x = "AI 畫質修復 1x"
    case upscale2x = "AI 超清 2x"
    case upscale4x = "AI 極致 4x"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .restore1x: return "去除模糊、噪點與壓縮痕，維持原尺寸"
        case .upscale2x: return "解析度放大 2 倍，適合人像與微距裁切"
        case .upscale4x: return "Real-ESRGAN 4 倍超解析（安全上限 4096px）"
        }
    }

    var targetScale: CGFloat {
        switch self {
        case .restore1x: return 1.0
        case .upscale2x: return 2.0
        case .upscale4x: return 4.0
        }
    }
}

/// Real-ESRGAN (xinntao/Real-ESRGAN realesr-general-x4v3) 原生 Core ML 分塊推理引擎
///
/// 設計亮點：
/// - 自動載入由 GitHub Actions 轉換打包進 App 的 `RealESRGAN_x4v3.mlmodelc`（使用 Apple Neural Engine + GPU）
/// - 採用 128×128 分塊 + 16px 重疊去接縫（Tiled Inference），即使處理高畫素照片也不會 OOM 閃退
/// - 若本機開發未打包 `.mlmodelc`，自動降級至 Core Image 多層清晰增強，確保 App 仍可完整編譯與運作
final class RealESRGANEngine {
    static let shared = RealESRGANEngine()

    private let tileSize = 128
    private let tilePad = 16
    private let modelScale = 4
    private let maxOutputDimension: CGFloat = 4096

    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private var mlModel: MLModel?
    private let loadLock = NSLock()
    private var hasAttemptedLoad = false

    /// 供介面顯示目前啟用的加速後端
    var backendLabel: String {
        ensureModelLoaded()
        return mlModel != nil
            ? "Real-ESRGAN v3 · Apple Neural Engine"
            : "Core Image 清晰增強（待打包 CoreML 模型）"
    }

    var isCoreMLAvailable: Bool {
        ensureModelLoaded()
        return mlModel != nil
    }

    private func ensureModelLoaded() {
        loadLock.lock()
        defer { loadLock.unlock() }
        guard !hasAttemptedLoad else { return }
        hasAttemptedLoad = true

        guard let modelURL = Bundle.main.url(forResource: "RealESRGAN_x4v3", withExtension: "mlmodelc") else {
            return
        }

        let config = MLModelConfiguration()
        config.computeUnits = .all
        mlModel = try? MLModel(contentsOf: modelURL, configuration: config)
    }

    /// 執行 Real-ESRGAN AI 強化（非同步、支援即時進度回報與取消）
    func enhance(
        image: UIImage,
        mode: AIEnhanceMode,
        progress: @escaping @Sendable (Double, String) -> Void
    ) async -> UIImage? {
        ensureModelLoaded()

        guard let normalized = normalizeOrientation(image),
              let cgImage = normalized.cgImage else {
            return nil
        }

        let origW = CGFloat(cgImage.width)
        let origH = CGFloat(cgImage.height)

        // 計算目標安全輸出尺寸（避免在 iPhone 上建立超大點陣圖導致記憶體耗盡）
        let desiredW = origW * mode.targetScale
        let desiredH = origH * mode.targetScale
        let capRatio = min(1.0, maxOutputDimension / max(desiredW, desiredH))
        let finalOutW = max(1, Int((desiredW * capRatio).rounded()))
        let finalOutH = max(1, Int((desiredH * capRatio).rounded()))

        // 決定送進 Real-ESRGAN (固定 4x) 的最佳工作輸入尺寸：
        // 目標輸出 / 4，且不超過原圖（避免無意義放大再送進去），同時確保小圖不會縮太小
        let idealWorkW = min(origW, max(128, CGFloat(finalOutW) / CGFloat(modelScale)))
        let idealWorkH = min(origH, max(128, CGFloat(finalOutH) / CGFloat(modelScale)))

        let workW: Int
        let workH: Int
        if mode == .restore1x && max(origW, origH) > 1024 {
            // 針對 12MP 照片進行 1x AI 修復：以最長邊 1024 送入 Real-ESRGAN x4v3 -> 產生 4096 級別細節，再與原圖對齊輸出
            let s = 1024.0 / max(origW, origH)
            workW = max(64, Int((origW * s).rounded()))
            workH = max(64, Int((origH * s).rounded()))
        } else {
            workW = max(64, Int(idealWorkW.rounded()))
            workH = max(64, Int(idealWorkH.rounded()))
        }

        if let model = mlModel {
            return await runCoreMLTiledInference(
                model: model,
                sourceCG: cgImage,
                workWidth: workW,
                workHeight: workH,
                finalWidth: finalOutW,
                finalHeight: finalOutH,
                progress: progress
            )
        } else {
            return await runFallbackEnhancement(
                sourceCG: cgImage,
                finalWidth: finalOutW,
                finalHeight: finalOutH,
                progress: progress
            )
        }
    }

    // MARK: - Core ML 分塊推理（128x128 Tile + 16px Overlap）
    private func runCoreMLTiledInference(
        model: MLModel,
        sourceCG: CGImage,
        workWidth: Int,
        workHeight: Int,
        finalWidth: Int,
        finalHeight: Int,
        progress: @escaping @Sendable (Double, String) -> Void
    ) async -> UIImage? {
        return await Task.detached(priority: .userInitiated) { [self] in
            progress(0.03, "準備 Real-ESRGAN 分塊...")

            guard let workCG = self.resizeCGImage(sourceCG, width: workWidth, height: workHeight) else {
                return nil
            }

            let step = self.tileSize - 2 * self.tilePad // 每個 tile 有效中心區 = 96x96
            let cols = max(1, Int(ceil(Double(workWidth) / Double(step))))
            let rows = max(1, Int(ceil(Double(workHeight) / Double(step))))
            let totalTiles = cols * rows

            let srW = workWidth * self.modelScale
            let srH = workHeight * self.modelScale

            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
            guard let outCtx = CGContext(
                data: nil,
                width: srW,
                height: srH,
                bitsPerComponent: 8,
                bytesPerRow: srW * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else {
                return nil
            }

            var processed = 0
            for row in 0..<rows {
                for col in 0..<cols {
                    if Task.isCancelled { return nil }

                    let contentX = col * step
                    let contentY = row * step
                    let contentW = min(step, workWidth - contentX)
                    let contentH = min(step, workHeight - contentY)

                    // 取出含邊界重疊的 128x128 影像塊（超出原圖邊緣時以邊緣像素延伸避免黑邊）
                    let patchX = contentX - self.tilePad
                    let patchY = contentY - self.tilePad
                    guard let tilePixelBuffer = self.extractPaddedTilePixelBuffer(
                        from: workCG,
                        originX: patchX,
                        originY: patchY,
                        size: self.tileSize
                    ) else {
                        continue
                    }

                    // 呼叫 Core ML 模型（RealESRGAN_x4v3: 128x128 -> 512x512）
                    guard let srTileCG = self.predictTile(model: model, pixelBuffer: tilePixelBuffer) else {
                        continue
                    }

                    // 從 512x512 輸出塊中裁掉重疊區（tilePad * 4 = 64px），只貼上無接縫的核心區
                    let cropRect = CGRect(
                        x: self.tilePad * self.modelScale,
                        y: self.tilePad * self.modelScale,
                        width: contentW * self.modelScale,
                        height: contentH * self.modelScale
                    )

                    if let croppedTile = srTileCG.cropping(to: cropRect) {
                        // CGContext 原點在左下，CGImage.cropping 原點在左上，需做 Y 軸座標轉換
                        let drawX = contentX * self.modelScale
                        let drawY = srH - (contentY + contentH) * self.modelScale
                        outCtx.draw(
                            croppedTile,
                            in: CGRect(
                                x: drawX,
                                y: drawY,
                                width: contentW * self.modelScale,
                                height: contentH * self.modelScale
                            )
                        )
                    }

                    processed += 1
                    let pct = 0.05 + 0.88 * (Double(processed) / Double(totalTiles))
                    progress(pct, "Real-ESRGAN Neural Engine 運算中（\(processed)/\(totalTiles)）")
                }
            }

            guard let stitchedCG = outCtx.makeImage() else { return nil }
            progress(0.96, "精細合成最終畫質...")

            // 若最終尺寸與 4x 縫合尺寸不同（例如 1x / 2x 模式），使用高品質 Lanczos 縮放至精準目標尺寸
            let finalCG: CGImage
            if stitchedCG.width != finalWidth || stitchedCG.height != finalHeight {
                finalCG = self.lanczosResize(stitchedCG, width: finalWidth, height: finalHeight) ?? stitchedCG
            } else {
                finalCG = stitchedCG
            }

            progress(1.0, "Real-ESRGAN 修復完成")
            return UIImage(cgImage: finalCG, scale: 1.0, orientation: .up)
        }.value
    }

    private func predictTile(model: MLModel, pixelBuffer: CVPixelBuffer) -> CGImage? {
        do {
            let inputValue = MLFeatureValue(pixelBuffer: pixelBuffer)
            let provider = try MLDictionaryFeatureProvider(dictionary: ["input": inputValue])
            let result = try model.prediction(from: provider)

            let outFeature = result.featureValue(for: "output")
                ?? result.featureNames.first.flatMap { result.featureValue(for: $0) }

            if let outBuffer = outFeature?.imageBufferValue {
                let ci = CIImage(cvPixelBuffer: outBuffer)
                return ciContext.createCGImage(ci, from: ci.extent)
            }
            return nil
        } catch {
            return nil
        }
    }

    /// 擷取固定 128×128 的 RGBA CVPixelBuffer，超出圖片範圍自動複製邊緣像素防止接縫黑邊
    private func extractPaddedTilePixelBuffer(
        from cgImage: CGImage,
        originX: Int,
        originY: Int,
        size: Int
    ) -> CVPixelBuffer? {
        let ciSource = CIImage(cgImage: cgImage)
        let clamped = ciSource.clampedToExtent()

        // CIImage Y 軸原點在左下，將左上基準的 (originX, originY) 轉為 CI 座標
        let imgH = cgImage.height
        let ciY = imgH - (originY + size)
        let cropRect = CGRect(x: originX, y: ciY, width: size, height: size)
        let cropped = clamped
            .cropped(to: cropRect)
            .transformed(by: CGAffineTransform(translationX: -cropRect.minX, y: -cropRect.minY))

        var pb: CVPixelBuffer?
        let attrs: [String: Any] = [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            size,
            size,
            kCVPixelFormatType_32BGRA,
            attrs as CFDictionary,
            &pb
        )
        guard status == kCVReturnSuccess, let pixelBuffer = pb else { return nil }
        ciContext.render(
            cropped,
            to: pixelBuffer,
            bounds: CGRect(x: 0, y: 0, width: size, height: size),
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        return pixelBuffer
    }

    // MARK: - 備援清晰增強（未打包 CoreML 時仍可正常運作）
    private func runFallbackEnhancement(
        sourceCG: CGImage,
        finalWidth: Int,
        finalHeight: Int,
        progress: @escaping @Sendable (Double, String) -> Void
    ) async -> UIImage? {
        return await Task.detached(priority: .userInitiated) { [self] in
            progress(0.25, "套用降噪與細節重建...")
            var ci = CIImage(cgImage: sourceCG)

            let nr = CIFilter.noiseReduction()
            nr.inputImage = ci
            nr.noiseLevel = 0.025
            nr.sharpness = 0.55
            if let out = nr.outputImage {
                ci = out.cropped(to: ci.extent)
            }

            progress(0.55, "高品質 Lanczos 超解析縮放...")
            let scaleX = CGFloat(finalWidth) / max(1, ci.extent.width)
            let scaleY = CGFloat(finalHeight) / max(1, ci.extent.height)
            let lanczos = CIFilter.lanczosScaleTransform()
            lanczos.inputImage = ci
            lanczos.scale = Float(scaleY)
            lanczos.aspectRatio = Float(scaleX / max(0.0001, scaleY))
            if let out = lanczos.outputImage {
                ci = out
            }

            progress(0.85, "邊緣高清銳化...")
            let unsharp = CIFilter.unsharpMask()
            unsharp.inputImage = ci
            unsharp.radius = 2.0
            unsharp.intensity = 0.65
            if let out = unsharp.outputImage {
                ci = out.cropped(to: ci.extent)
            }

            guard let outCG = self.ciContext.createCGImage(ci, from: ci.extent) else { return nil }
            progress(1.0, "畫質強化完成")
            return UIImage(cgImage: outCG, scale: 1.0, orientation: .up)
        }.value
    }

    // MARK: - 工具函式
    private func normalizeOrientation(_ image: UIImage) -> UIImage? {
        if image.imageOrientation == .up, image.cgImage != nil {
            return image
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let size = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private func resizeCGImage(_ cg: CGImage, width: Int, height: Int) -> CGImage? {
        if cg.width == width && cg.height == height { return cg }
        return lanczosResize(cg, width: width, height: height)
    }

    private func lanczosResize(_ cg: CGImage, width: Int, height: Int) -> CGImage? {
        let ci = CIImage(cgImage: cg)
        let scaleY = CGFloat(height) / max(1, ci.extent.height)
        let scaleX = CGFloat(width) / max(1, ci.extent.width)
        let filter = CIFilter.lanczosScaleTransform()
        filter.inputImage = ci
        filter.scale = Float(scaleY)
        filter.aspectRatio = Float(scaleX / max(0.0001, scaleY))
        guard let out = filter.outputImage else { return nil }
        let targetRect = CGRect(x: 0, y: 0, width: width, height: height)
        return ciContext.createCGImage(out.cropped(to: targetRect), from: targetRect)
    }
}
