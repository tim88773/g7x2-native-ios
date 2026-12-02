import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

/// 畫幅比例模式
enum AspectRatioMode: String, CaseIterable, Identifiable, Codable {
    case ratio3x4 = "3:4"
    case ratio1x1 = "1:1"
    case ratio9x16 = "9:16"

    var id: String { rawValue }

    /// 寬 / 高 比例（直式拍攝）
    var widthOverHeight: CGFloat {
        switch self {
        case .ratio3x4: return 3.0 / 4.0
        case .ratio1x1: return 1.0
        case .ratio9x16: return 9.0 / 16.0
        }
    }

    var next: AspectRatioMode {
        switch self {
        case .ratio3x4: return .ratio1x1
        case .ratio1x1: return .ratio9x16
        case .ratio9x16: return .ratio3x4
        }
    }
}

/// 濾鏡風格預設列舉
enum FilterPreset: String, CaseIterable, Identifiable, Codable {
    case linxiangFull = "林襄完整版"
    case linxiang20 = "林襄 20%"
    case g12 = "閃光 G12"
    case classic = "冷白 F2"
    case pink = "粉嫩 P1"
    case original = "原圖"

    var id: String { rawValue }

    var defaultParams: FilterParams {
        switch self {
        case .linxiangFull:
            return FilterParams(
                intensity: 0.30,
                effectiveScale: 1.95,
                exposure: 0.24,
                shadowLift: 0.42,
                highlightProtect: 0.82,
                coolTemp: 5950,
                pinkTint: 16,
                contrast: 1.05,
                saturation: 0.94,
                bloom: 0.16,
                sharpen: 0.30,
                skinSmooth: 0.32
            )
        case .linxiang20:
            return FilterParams(
                intensity: 0.20,
                effectiveScale: 2.15,
                exposure: 0.20,
                shadowLift: 0.36,
                highlightProtect: 0.84,
                coolTemp: 6050,
                pinkTint: 14,
                contrast: 1.03,
                saturation: 0.95,
                bloom: 0.14,
                sharpen: 0.15,
                skinSmooth: 0.25
            )
        case .g12:
            return FilterParams(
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
                skinSmooth: 0.28
            )
        case .classic:
            return FilterParams(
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
                skinSmooth: 0.22
            )
        case .pink:
            return FilterParams(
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
                skinSmooth: 0.30
            )
        case .original:
            return FilterParams(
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
                skinSmooth: 0.0
            )
        }
    }
}

/// 可即時微調與儲存的濾鏡參數
struct FilterParams: Equatable, Codable {
    var intensity: Double        // 0.0 ~ 1.0（顯示給使用者的強度）
    var effectiveScale: Double   // 內部倍率，讓 20% / 30% 即達黃金效果
    var exposure: Double         // 曝光 EV (-0.5 ~ +0.8)
    var shadowLift: Double       // 暗部背光救援 (0.0 ~ 0.8)
    var highlightProtect: Double // 高光壓制 / 去油光 (0.6 ~ 1.0，越低壓制越強)
    var coolTemp: Double         // 白平衡色溫（基準 6500，越低越冷白）
    var pinkTint: Double         // 洋紅粉嫩度（基準 0，越高越粉嫩）
    var contrast: Double         // 對比度
    var saturation: Double       // 飽和度
    var bloom: Double            // 高光奶油柔光強度
    var sharpen: Double          // 高清細節銳化 (0.0 ~ 0.6)
    var skinSmooth: Double = 0.0 // 人像透亮美肌（保留五官／髮絲細節的分層柔膚 0.0 ~ 1.0）
}

/// 使用者自訂濾鏡配方
struct CustomFilterPreset: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var params: FilterParams

    init(id: UUID = UUID(), name: String, params: FilterParams) {
        self.id = id
        self.name = name
        self.params = params
    }
}

/// 自訂濾鏡配方持久化管理
final class CustomPresetStore: ObservableObject {
    @Published var presets: [CustomFilterPreset] = []

    private let storageKey = "com.g7x2lab.flashcam.customPresets.v1"

    init() {
        load()
    }

    func savePreset(name: String, params: FilterParams) -> CustomFilterPreset {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "我的配方 \(presets.count + 1)" : trimmed
        let preset = CustomFilterPreset(name: finalName, params: params)
        presets.insert(preset, at: 0)
        persist()
        return preset
    }

    func deletePreset(id: UUID) {
        presets.removeAll { $0.id == id }
        persist()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([CustomFilterPreset].self, from: data) else {
            return
        }
        presets = decoded
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(presets) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }
}

/// Core Image GPU 濾鏡管線（同時支援 30fps 即時預覽、分層人像美肌、畫幅裁切、CCD 日期戳記與 1200 萬畫素靜態輸出）
final class FilterEngine {
    static let shared = FilterEngine()

    let context: CIContext

    private init() {
        self.context = CIContext(options: [
            .useSoftwareRenderer: false,
            .cacheIntermediates: false
        ])
    }

    /// 依目標畫幅置中裁切 CIImage
    func crop(_ image: CIImage, to aspect: AspectRatioMode) -> CIImage {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else { return image }

        let targetRatio = aspect.widthOverHeight
        let currentRatio = extent.width / extent.height
        if abs(currentRatio - targetRatio) < 0.005 {
            return image
        }

        let cropRect: CGRect
        if currentRatio > targetRatio {
            // 原圖較寬，裁切左右
            let newW = extent.height * targetRatio
            let dx = (extent.width - newW) * 0.5
            cropRect = CGRect(x: extent.minX + dx, y: extent.minY, width: newW, height: extent.height)
        } else {
            // 原圖較高，裁切上下
            let newH = extent.width / targetRatio
            let dy = (extent.height - newH) * 0.5
            cropRect = CGRect(x: extent.minX, y: extent.minY + dy, width: extent.width, height: newH)
        }

        return image
            .cropped(to: cropRect.integral)
            .transformed(by: CGAffineTransform(translationX: -cropRect.integral.minX, y: -cropRect.integral.minY))
    }

    /// 套用完整 G7x2 / 林襄 GPU 濾鏡管線（含保留五官細節的分層美肌）
    func apply(
        to input: CIImage,
        params: FilterParams,
        bypass: Bool = false,
        isHighRes: Bool = false
    ) -> CIImage {
        if bypass {
            return input
        }

        let effectiveIntensity = min(1.0, max(0.0, params.intensity * params.effectiveScale))
        if effectiveIntensity <= 0.001 && params.sharpen <= 0.001 && params.skinSmooth <= 0.001 {
            return input
        }

        var working = input

        // 0. 人像分層透亮美肌（邊緣保護平滑：平滑皮膚顆粒，同時用邊緣遮罩完整保留眼睛、睫毛、髮絲銳利度）
        if params.skinSmooth > 0.01 {
            working = applyEdgePreservingBeauty(to: working, strength: params.skinSmooth, isHighRes: isHighRes)
        }

        // 1. 曝光補光
        if abs(params.exposure) > 0.001 {
            let expFilter = CIFilter.exposureAdjust()
            expFilter.inputImage = working
            expFilter.ev = Float(params.exposure)
            if let out = expFilter.outputImage {
                working = out
            }
        }

        // 2. 暗部背光救援 + 高光油光壓制
        if params.shadowLift > 0.001 || params.highlightProtect < 0.999 {
            let hsFilter = CIFilter.highlightShadowAdjust()
            hsFilter.inputImage = working
            hsFilter.shadowAmount = Float(params.shadowLift)
            hsFilter.highlightAmount = Float(params.highlightProtect)
            if let out = hsFilter.outputImage {
                working = out
            }
        }

        // 3. 去黃冷白平衡 + 粉嫩洋紅 Tint
        if abs(params.coolTemp - 6500) > 1 || abs(params.pinkTint) > 0.1 {
            let tempFilter = CIFilter.temperatureAndTint()
            tempFilter.inputImage = working
            tempFilter.neutral = CIVector(x: 6500, y: 0)
            tempFilter.targetNeutral = CIVector(x: CGFloat(params.coolTemp), y: CGFloat(params.pinkTint))
            if let out = tempFilter.outputImage {
                working = out
            }
        }

        // 4. 柔和對比與膚色清透飽和度
        if abs(params.contrast - 1.0) > 0.001 || abs(params.saturation - 1.0) > 0.001 {
            let ccFilter = CIFilter.colorControls()
            ccFilter.inputImage = working
            ccFilter.contrast = Float(params.contrast)
            ccFilter.saturation = Float(params.saturation)
            if let out = ccFilter.outputImage {
                working = out
            }
        }

        // 5. 高光奶油柔光（CIBloom，僅柔和疊加）
        if params.bloom > 0.01 {
            let bloomFilter = CIFilter.bloom()
            bloomFilter.inputImage = working
            bloomFilter.intensity = Float(params.bloom)
            bloomFilter.radius = isHighRes ? 16.0 : 8.0
            if let out = bloomFilter.outputImage {
                working = out.cropped(to: input.extent)
            }
        }

        // 6. 依濾鏡總強度與原圖混合
        var blended = working
        if effectiveIntensity < 0.999 {
            let mixFilter = CIFilter.dissolveTransition()
            mixFilter.inputImage = input
            mixFilter.targetImage = working
            mixFilter.time = Float(effectiveIntensity)
            if let out = mixFilter.outputImage {
                blended = out
            }
        }

        // 7. 最後一步：高清細節銳化（對應林襄「調色 → 細節 → 銳化 +30」）
        if params.sharpen > 0.005 {
            let sharpFilter = CIFilter.sharpenLuminance()
            sharpFilter.inputImage = blended
            sharpFilter.sharpness = Float(params.sharpen * 1.4)
            sharpFilter.radius = isHighRes ? 2.2 : 1.6
            if let out = sharpFilter.outputImage {
                blended = out
            }
        }

        return blended.cropped(to: input.extent)
    }

    /// 邊緣保護分層美肌：利用 CINoiseReduction + 邊緣遮罩保護五官線條
    private func applyEdgePreservingBeauty(to image: CIImage, strength: Double, isHighRes: Bool) -> CIImage {
        let clamped = min(1.0, max(0.0, strength))

        // 1. 建立低頻柔膚層（NoiseReduction + 微幅透亮）
        let nr = CIFilter.noiseReduction()
        nr.inputImage = image
        nr.noiseLevel = Float(0.015 + clamped * 0.045)
        nr.sharpness = Float(max(0.15, 0.55 - clamped * 0.35))
        guard var smoothed = nr.outputImage?.cropped(to: image.extent) else {
            return image
        }

        if isHighRes && clamped > 0.25 {
            let blur = CIFilter.gaussianBlur()
            blur.inputImage = smoothed
            blur.radius = Float(1.2 + clamped * 2.4)
            if let softBlur = blur.outputImage?.cropped(to: image.extent) {
                let mix = CIFilter.dissolveTransition()
                mix.inputImage = smoothed
                mix.targetImage = softBlur
                mix.time = Float(clamped * 0.42)
                if let mixed = mix.outputImage {
                    smoothed = mixed.cropped(to: image.extent)
                }
            }
        }

        // 2. 建立邊緣遮罩（五官、睫毛、髮絲為亮區 -> 還原原圖細節；平滑皮膚區 -> 套用柔膚層）
        let edges = CIFilter.edges()
        edges.inputImage = image
        edges.intensity = Float(isHighRes ? 4.2 : 3.2)

        guard let edgeImg = edges.outputImage?.cropped(to: image.extent) else {
            let fallback = CIFilter.dissolveTransition()
            fallback.inputImage = image
            fallback.targetImage = smoothed
            fallback.time = Float(clamped * 0.65)
            return fallback.outputImage?.cropped(to: image.extent) ?? image
        }

        // 將邊緣遮罩輕微羽化並反相：平滑區接近白(1) -> 顯示柔膚層；邊緣區接近黑(0) -> 保留銳利原圖
        let edgeInvert = CIFilter.colorInvert()
        edgeInvert.inputImage = edgeImg

        let maskBlur = CIFilter.gaussianBlur()
        maskBlur.inputImage = edgeInvert.outputImage ?? edgeImg
        maskBlur.radius = Float(isHighRes ? 3.0 : 1.5)

        let maskContrast = CIFilter.colorControls()
        maskContrast.inputImage = maskBlur.outputImage?.cropped(to: image.extent)
        maskContrast.saturation = 0.0
        maskContrast.contrast = 1.6

        guard let mask = maskContrast.outputImage?.cropped(to: image.extent) else {
            return smoothed
        }

        // 使用 CIBlendWithMask：mask 越亮處取 inputImage (smoothed)，越暗處取 backgroundImage (image)
        let blend = CIFilter.blendWithMask()
        blend.inputImage = smoothed
        blend.backgroundImage = image
        blend.maskImage = mask

        guard let beautyFull = blend.outputImage?.cropped(to: image.extent) else {
            return image
        }

        // 按強度與原圖融合
        let finalMix = CIFilter.dissolveTransition()
        finalMix.inputImage = image
        finalMix.targetImage = beautyFull
        finalMix.time = Float(min(0.82, clamped * 0.78))
        return finalMix.outputImage?.cropped(to: image.extent) ?? beautyFull
    }

    /// 疊加復古 CCD 橘紅發光日期戳記（例：'26 12 02）
    func overlayCCDDateStamp(on uiImage: UIImage, date: Date = Date()) -> UIImage {
        let formatter = DateFormatter()
        formatter.dateFormat = "''yy  MM  dd"
        let text = formatter.string(from: date)

        let size = uiImage.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = uiImage.scale
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { ctx in
            uiImage.draw(in: CGRect(origin: .zero, size: size))

            let shortEdge = min(size.width, size.height)
            let fontSize = max(18, shortEdge * 0.036)
            let font = UIFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .bold)

            let glow = NSShadow()
            glow.shadowColor = UIColor(red: 1.0, green: 0.36, blue: 0.08, alpha: 0.85)
            glow.shadowBlurRadius = fontSize * 0.36
            glow.shadowOffset = .zero

            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: UIColor(red: 1.0, green: 0.62, blue: 0.24, alpha: 0.94),
                .shadow: glow,
                .kern: fontSize * 0.08
            ]

            let attrStr = NSAttributedString(string: text, attributes: attrs)
            let textSize = attrStr.size()
            let marginX = size.width * 0.055
            let marginY = size.height * 0.045
            let drawRect = CGRect(
                x: size.width - textSize.width - marginX,
                y: size.height - textSize.height - marginY,
                width: textSize.width,
                height: textSize.height
            )
            attrStr.draw(in: drawRect)
        }
    }

    /// 產生即時預覽 CGImage
    func renderCGImage(from ciImage: CIImage) -> CGImage? {
        context.createCGImage(ciImage, from: ciImage.extent)
    }

    /// 產生最高品質 JPG Data（供 1200 萬畫素直接存入系統相簿）
    func renderJPEGData(from ciImage: CIImage, quality: CGFloat = 0.96) -> Data? {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        return context.jpegRepresentation(
            of: ciImage,
            colorSpace: colorSpace,
            options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: quality]
        )
    }

    /// 從 UIImage 輸出高品質 JPG Data
    func renderJPEGData(from uiImage: UIImage, quality: CGFloat = 0.96) -> Data? {
        uiImage.jpegData(compressionQuality: quality)
    }
}
