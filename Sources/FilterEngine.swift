import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// 濾鏡風格預設列舉
enum FilterPreset: String, CaseIterable, Identifiable {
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
                sharpen: 0.30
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
                sharpen: 0.15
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
                sharpen: 0.20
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
                sharpen: 0.12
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
                sharpen: 0.10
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
                sharpen: 0.0
            )
        }
    }
}

/// 可即時微調的濾鏡參數
struct FilterParams: Equatable {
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
}

/// Core Image GPU 濾鏡管線（同時支援 30fps 即時預覽與 1200 萬畫素靜態高畫質輸出）
final class FilterEngine {
    static let shared = FilterEngine()

    let context: CIContext

    private init() {
        self.context = CIContext(options: [
            .useSoftwareRenderer: false,
            .cacheIntermediates: false
        ])
    }

    func apply(to input: CIImage, params: FilterParams, bypass: Bool = false) -> CIImage {
        if bypass {
            return input
        }

        let effectiveIntensity = min(1.0, max(0.0, params.intensity * params.effectiveScale))
        if effectiveIntensity <= 0.001 && params.sharpen <= 0.001 {
            return input
        }

        var working = input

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
            bloomFilter.radius = 8.0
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
            sharpFilter.radius = 1.6
            if let out = sharpFilter.outputImage {
                blended = out
            }
        }

        return blended.cropped(to: input.extent)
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
}
