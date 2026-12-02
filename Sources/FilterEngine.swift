import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

/// 畫幅比例模式（即時相機用）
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

/// 8 色獨立 HSL 單色通道
enum HSLColorChannel: String, CaseIterable, Identifiable, Codable {
    case red, orange, yellow, green, cyan, blue, purple, magenta

    var id: String { rawValue }

    var label: String {
        switch self {
        case .red: return "紅"
        case .orange: return "橙"
        case .yellow: return "黃"
        case .green: return "綠"
        case .cyan: return "青"
        case .blue: return "藍"
        case .purple: return "紫"
        case .magenta: return "洋紅"
        }
    }

    var centerHue: Double {
        switch self {
        case .red: return 0
        case .orange: return 30
        case .yellow: return 60
        case .green: return 120
        case .cyan: return 180
        case .blue: return 230
        case .purple: return 275
        case .magenta: return 325
        }
    }

    var swatchColor: Color {
        switch self {
        case .red: return Color(red: 1.0, green: 0.32, blue: 0.32)
        case .orange: return Color(red: 1.0, green: 0.60, blue: 0.0)
        case .yellow: return Color(red: 1.0, green: 0.84, blue: 0.25)
        case .green: return Color(red: 0.30, green: 0.69, blue: 0.31)
        case .cyan: return Color(red: 0.0, green: 0.74, blue: 0.83)
        case .blue: return Color(red: 0.27, green: 0.54, blue: 1.0)
        case .purple: return Color(red: 0.67, green: 0.28, blue: 0.74)
        case .magenta: return Color(red: 0.94, green: 0.38, blue: 0.57)
        }
    }
}

/// 單一顏色的 HSL 微調值
struct HSLBand: Equatable, Codable {
    var hue: Double = 0.0        // -30 ~ +30 度
    var saturation: Double = 0.0 // -100 ~ +100
    var luminance: Double = 0.0  // -100 ~ +100

    var isZero: Bool {
        abs(hue) < 0.01 && abs(saturation) < 0.01 && abs(luminance) < 0.01
    }
}

/// 完整 8 色 HSL 混色器設定
struct HSLAdjustments: Equatable, Codable {
    var red = HSLBand()
    var orange = HSLBand()
    var yellow = HSLBand()
    var green = HSLBand()
    var cyan = HSLBand()
    var blue = HSLBand()
    var purple = HSLBand()
    var magenta = HSLBand()

    subscript(channel: HSLColorChannel) -> HSLBand {
        get {
            switch channel {
            case .red: return red
            case .orange: return orange
            case .yellow: return yellow
            case .green: return green
            case .cyan: return cyan
            case .blue: return blue
            case .purple: return purple
            case .magenta: return magenta
            }
        }
        set {
            switch channel {
            case .red: red = newValue
            case .orange: orange = newValue
            case .yellow: yellow = newValue
            case .green: green = newValue
            case .cyan: cyan = newValue
            case .blue: blue = newValue
            case .purple: purple = newValue
            case .magenta: magenta = newValue
            }
        }
    }

    var hasChanges: Bool {
        HSLColorChannel.allCases.contains { !self[$0].isZero }
    }
}

/// 濾鏡風格預設列舉（10 組：6 組經典林襄／G7x2 ＋ 4 組進階風格）
enum FilterPreset: String, CaseIterable, Identifiable, Codable {
    case linxiangFull = "林襄完整版"
    case linxiang20 = "林襄 20%"
    case g12 = "閃光 G12"
    case classic = "冷白 F2"
    case pink = "粉嫩 P1"
    case japaneseClean = "日系清透"
    case vintageFilm = "復古底片"
    case tealOrange = "電影青橙"
    case highContrastBW = "高對比黑白"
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
                vibrance: 0.12,
                bloom: 0.16,
                sharpen: 0.30,
                skinSmooth: 0.32,
                skinBrighten: 0.14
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
                vibrance: 0.08,
                bloom: 0.14,
                sharpen: 0.15,
                skinSmooth: 0.25,
                skinBrighten: 0.10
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
                skinSmooth: 0.30,
                rosyTone: 0.16
            )
        case .japaneseClean:
            var hsl = HSLAdjustments()
            hsl.blue = HSLBand(hue: -8, saturation: 18, luminance: 10)
            hsl.cyan = HSLBand(hue: -6, saturation: 20, luminance: 8)
            hsl.green = HSLBand(hue: 10, saturation: -18, luminance: 6)
            return FilterParams(
                intensity: 0.85,
                effectiveScale: 1.0,
                exposure: 0.18,
                brightness: 0.04,
                shadowLift: 0.0,
                highlightProtect: 1.0,
                highlights: -0.22,
                shadows: 0.32,
                coolTemp: 5900,
                pinkTint: 4,
                contrast: 0.94,
                saturation: 0.90,
                vibrance: 0.24,
                bloom: 0.10,
                sharpen: 0.14,
                skinSmooth: 0.0,
                hsl: hsl
            )
        case .vintageFilm:
            var hsl = HSLAdjustments()
            hsl.orange = HSLBand(hue: -6, saturation: 12, luminance: 4)
            hsl.yellow = HSLBand(hue: -10, saturation: 15, luminance: -4)
            hsl.green = HSLBand(hue: -14, saturation: -22, luminance: -8)
            return FilterParams(
                intensity: 0.88,
                effectiveScale: 1.0,
                exposure: 0.06,
                shadowLift: 0.0,
                highlightProtect: 1.0,
                highlights: -0.28,
                shadows: 0.24,
                coolTemp: 7250,
                pinkTint: -4,
                contrast: 1.08,
                saturation: 0.88,
                vibrance: 0.12,
                bloom: 0.12,
                sharpen: 0.10,
                skinSmooth: 0.0,
                hsl: hsl
            )
        case .tealOrange:
            var hsl = HSLAdjustments()
            hsl.orange = HSLBand(hue: -6, saturation: 26, luminance: 6)
            hsl.yellow = HSLBand(hue: -15, saturation: 14, luminance: 0)
            hsl.cyan = HSLBand(hue: 6, saturation: 28, luminance: -6)
            hsl.blue = HSLBand(hue: -14, saturation: 22, luminance: -12)
            return FilterParams(
                intensity: 0.85,
                effectiveScale: 1.0,
                exposure: 0.04,
                shadowLift: 0.0,
                highlightProtect: 1.0,
                highlights: -0.20,
                shadows: 0.15,
                coolTemp: 6350,
                pinkTint: 2,
                contrast: 1.14,
                saturation: 1.02,
                vibrance: 0.22,
                bloom: 0.0,
                sharpen: 0.18,
                skinSmooth: 0.0,
                hsl: hsl
            )
        case .highContrastBW:
            return FilterParams(
                intensity: 1.0,
                effectiveScale: 1.0,
                exposure: 0.05,
                shadowLift: 0.0,
                highlightProtect: 1.0,
                highlights: 0.10,
                shadows: -0.12,
                coolTemp: 6500,
                pinkTint: 0,
                contrast: 1.28,
                saturation: 0.0,
                vibrance: 0.0,
                bloom: 0.0,
                sharpen: 0.24,
                skinSmooth: 0.0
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

/// 12 組一鍵風格場景（復古灰階、萊卡銀鹽、黃金日落、賽博霓虹、王家衛港風等）
enum ScenePreset: String, CaseIterable, Identifiable {
    case vintageGray = "復古灰階"
    case leicaBW = "萊卡銀鹽"
    case goldenSunset = "黃金日落"
    case cyberpunk = "賽博霓虹"
    case cozyCafe = "復古咖啡"
    case sakuraAiry = "櫻花日系"
    case seaside = "海島清藍"
    case rainyForest = "雨天森系"
    case moodyStreet = "街頭暗調"
    case y2kCCD = "千禧 CCD"
    case polaroid = "寶麗來褪色"
    case hkCinema = "王家衛港風"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .vintageGray: return "🎞"
        case .leicaBW: return "📷"
        case .goldenSunset: return "🌅"
        case .cyberpunk: return "🌃"
        case .cozyCafe: return "☕"
        case .sakuraAiry: return "🌸"
        case .seaside: return "🌊"
        case .rainyForest: return "🌧"
        case .moodyStreet: return "🏙"
        case .y2kCCD: return "📼"
        case .polaroid: return "🖼"
        case .hkCinema: return "🎬"
        }
    }

    var subtitle: String {
        switch self {
        case .vintageGray: return "懷舊暖銀黑白 · 顆粒暗角"
        case .leicaBW: return "高對比冷銀黑白 · 紀實質感"
        case .goldenSunset: return "夕陽琥珀暖金 · 奶油逆光"
        case .cyberpunk: return "青藍夜色 · 品紅霓虹光影"
        case .cozyCafe: return "焦糖暖棕膠片 · 溫柔午後"
        case .sakuraAiry: return "粉嫩空氣高調 · 透亮仙氣"
        case .seaside: return "通透蔚藍晴空 · 夏日清新"
        case .rainyForest: return "靜謐冷青綠 · 柔霧電影感"
        case .moodyStreet: return "低調黑金反差 · 聚焦主體"
        case .y2kCCD: return "2000 年閃光數位機"
        case .polaroid: return "濃厚霧感黑階 · 拍立得暖白"
        case .hkCinema: return "90 年代青綠暗部 · 霓虹暖黃"
        }
    }

    var swatchColors: [Color] {
        switch self {
        case .vintageGray: return [Color(red: 0.18, green: 0.16, blue: 0.15), Color(red: 0.85, green: 0.82, blue: 0.76)]
        case .leicaBW: return [Color(red: 0.05, green: 0.06, blue: 0.08), Color(red: 0.90, green: 0.92, blue: 0.94)]
        case .goldenSunset: return [Color(red: 0.30, green: 0.12, blue: 0.25), Color(red: 1.0, green: 0.82, blue: 0.49)]
        case .cyberpunk: return [Color(red: 0.04, green: 0.09, blue: 0.19), Color(red: 1.0, green: 0.16, blue: 0.52)]
        case .cozyCafe: return [Color(red: 0.23, green: 0.14, blue: 0.09), Color(red: 0.90, green: 0.78, blue: 0.63)]
        case .sakuraAiry: return [Color(red: 0.95, green: 0.65, blue: 0.78), Color(red: 1.0, green: 0.95, blue: 0.98)]
        case .seaside: return [Color(red: 0.06, green: 0.42, blue: 0.66), Color(red: 0.84, green: 0.97, blue: 1.0)]
        case .rainyForest: return [Color(red: 0.09, green: 0.16, blue: 0.15), Color(red: 0.65, green: 0.77, blue: 0.74)]
        case .moodyStreet: return [Color(red: 0.05, green: 0.06, blue: 0.08), Color(red: 0.71, green: 0.55, blue: 0.35)]
        case .y2kCCD: return [Color(red: 0.15, green: 0.22, blue: 0.24), Color(red: 0.96, green: 0.90, blue: 0.78)]
        case .polaroid: return [Color(red: 0.31, green: 0.27, blue: 0.25), Color(red: 0.96, green: 0.92, blue: 0.85)]
        case .hkCinema: return [Color(red: 0.04, green: 0.17, blue: 0.14), Color(red: 0.90, green: 0.66, blue: 0.24)]
        }
    }

    var enableDateStamp: Bool {
        self == .y2kCCD
    }

    var params: FilterParams {
        switch self {
        case .vintageGray:
            return FilterParams(
                intensity: 1.0,
                effectiveScale: 1.0,
                exposure: 0.04,
                highlights: -0.22,
                shadows: 0.14,
                contrast: 1.14,
                saturation: 0.0,
                vibrance: 0.0,
                sharpen: 0.18,
                grain: 0.38,
                vignette: 0.42,
                fade: 0.34,
                sepia: 0.24
            )
        case .leicaBW:
            return FilterParams(
                intensity: 1.0,
                effectiveScale: 1.0,
                exposure: 0.02,
                highlights: 0.12,
                shadows: -0.22,
                coolTemp: 5800,
                contrast: 1.34,
                saturation: 0.0,
                sharpen: 0.30,
                grain: 0.26,
                vignette: 0.48,
                fade: 0.08
            )
        case .goldenSunset:
            var hsl = HSLAdjustments()
            hsl.orange = HSLBand(hue: -6, saturation: 24, luminance: 8)
            hsl.yellow = HSLBand(hue: -14, saturation: 22, luminance: 6)
            return FilterParams(
                intensity: 0.92,
                effectiveScale: 1.0,
                exposure: 0.14,
                highlights: -0.24,
                shadows: 0.28,
                coolTemp: 8150,
                pinkTint: 12,
                contrast: 1.06,
                saturation: 1.10,
                vibrance: 0.28,
                bloom: 0.24,
                vignette: 0.28,
                fade: 0.14,
                hsl: hsl
            )
        case .cyberpunk:
            var hsl = HSLAdjustments()
            hsl.cyan = HSLBand(hue: 0, saturation: 42, luminance: 6)
            hsl.blue = HSLBand(hue: -10, saturation: 34, luminance: -8)
            hsl.magenta = HSLBand(hue: 6, saturation: 44, luminance: 8)
            return FilterParams(
                intensity: 0.92,
                effectiveScale: 1.0,
                exposure: 0.04,
                highlights: -0.15,
                shadows: 0.12,
                coolTemp: 5200,
                pinkTint: 22,
                contrast: 1.22,
                saturation: 1.18,
                vibrance: 0.35,
                bloom: 0.22,
                sharpen: 0.22,
                vignette: 0.44,
                hsl: hsl
            )
        case .cozyCafe:
            var hsl = HSLAdjustments()
            hsl.orange = HSLBand(hue: -5, saturation: 12, luminance: 4)
            hsl.green = HSLBand(hue: -18, saturation: -32, luminance: -8)
            hsl.blue = HSLBand(hue: 0, saturation: -26, luminance: -4)
            return FilterParams(
                intensity: 0.90,
                effectiveScale: 1.0,
                exposure: 0.06,
                highlights: -0.26,
                shadows: 0.22,
                coolTemp: 7600,
                pinkTint: 4,
                contrast: 1.04,
                saturation: 0.84,
                vibrance: 0.10,
                bloom: 0.14,
                grain: 0.24,
                vignette: 0.32,
                fade: 0.24,
                sepia: 0.14,
                hsl: hsl
            )
        case .sakuraAiry:
            return FilterParams(
                intensity: 0.88,
                effectiveScale: 1.0,
                exposure: 0.22,
                brightness: 0.05,
                highlights: -0.18,
                shadows: 0.36,
                coolTemp: 6200,
                pinkTint: 24,
                contrast: 0.92,
                saturation: 0.94,
                vibrance: 0.18,
                bloom: 0.22,
                skinSmooth: 0.24,
                skinBrighten: 0.14,
                fade: 0.16
            )
        case .seaside:
            var hsl = HSLAdjustments()
            hsl.cyan = HSLBand(hue: -4, saturation: 36, luminance: 8)
            hsl.blue = HSLBand(hue: -12, saturation: 30, luminance: 6)
            hsl.yellow = HSLBand(hue: 4, saturation: 12, luminance: 4)
            return FilterParams(
                intensity: 0.88,
                effectiveScale: 1.0,
                exposure: 0.16,
                highlights: -0.20,
                shadows: 0.24,
                coolTemp: 5650,
                pinkTint: -2,
                contrast: 1.06,
                saturation: 1.04,
                vibrance: 0.36,
                sharpen: 0.18,
                hsl: hsl
            )
        case .rainyForest:
            var hsl = HSLAdjustments()
            hsl.green = HSLBand(hue: 14, saturation: -12, luminance: -8)
            hsl.yellow = HSLBand(hue: 16, saturation: -24, luminance: -6)
            return FilterParams(
                intensity: 0.90,
                effectiveScale: 1.0,
                exposure: -0.04,
                highlights: -0.30,
                shadows: 0.18,
                coolTemp: 5500,
                pinkTint: -14,
                contrast: 1.08,
                saturation: 0.80,
                vibrance: 0.16,
                grain: 0.20,
                vignette: 0.34,
                fade: 0.24,
                hsl: hsl
            )
        case .moodyStreet:
            var hsl = HSLAdjustments()
            hsl.orange = HSLBand(hue: -4, saturation: 24, luminance: 4)
            hsl.blue = HSLBand(hue: -8, saturation: -18, luminance: -12)
            hsl.green = HSLBand(hue: 0, saturation: -42, luminance: -10)
            return FilterParams(
                intensity: 0.92,
                effectiveScale: 1.0,
                exposure: -0.14,
                highlights: -0.18,
                shadows: -0.26,
                coolTemp: 6150,
                contrast: 1.24,
                saturation: 0.78,
                vibrance: 0.18,
                sharpen: 0.26,
                grain: 0.22,
                vignette: 0.56,
                fade: 0.10,
                hsl: hsl
            )
        case .y2kCCD:
            return FilterParams(
                intensity: 0.90,
                effectiveScale: 1.0,
                exposure: 0.20,
                shadowLift: 0.32,
                highlightProtect: 0.84,
                coolTemp: 5850,
                pinkTint: -8,
                contrast: 1.10,
                saturation: 0.94,
                bloom: 0.24,
                sharpen: 0.22,
                grain: 0.30,
                vignette: 0.26,
                fade: 0.18
            )
        case .polaroid:
            return FilterParams(
                intensity: 0.94,
                effectiveScale: 1.0,
                exposure: 0.12,
                highlights: -0.22,
                shadows: 0.26,
                coolTemp: 7200,
                pinkTint: 8,
                contrast: 0.92,
                saturation: 0.82,
                bloom: 0.16,
                grain: 0.32,
                vignette: 0.36,
                fade: 0.48,
                sepia: 0.16
            )
        case .hkCinema:
            var hsl = HSLAdjustments()
            hsl.red = HSLBand(hue: -6, saturation: 26, luminance: -4)
            hsl.yellow = HSLBand(hue: -10, saturation: 24, luminance: 4)
            hsl.green = HSLBand(hue: 12, saturation: 22, luminance: -6)
            return FilterParams(
                intensity: 0.94,
                effectiveScale: 1.0,
                exposure: 0.02,
                highlights: -0.18,
                shadows: 0.14,
                coolTemp: 7100,
                pinkTint: -18,
                contrast: 1.18,
                saturation: 1.06,
                vibrance: 0.18,
                bloom: 0.18,
                grain: 0.36,
                vignette: 0.44,
                fade: 0.22,
                hsl: hsl
            )
        }
    }
}

/// 可即時微調與儲存的完整濾鏡／光影／色彩／HSL／場景／美顏參數
struct FilterParams: Equatable, Codable {
    var intensity: Double = 0.30        // 0.0 ~ 1.0
    var effectiveScale: Double = 1.0    // 內部倍率
    var exposure: Double = 0.0          // 曝光 EV (-1.5 ~ +1.5)
    var brightness: Double = 0.0        // 亮度 (-0.5 ~ +0.5)
    var shadowLift: Double = 0.0        // 暗部背光救援 (0.0 ~ 0.8)
    var highlightProtect: Double = 1.0  // 高光油光壓制 (0.6 ~ 1.0)
    var highlights: Double = 0.0        // 高光微調 (-1.0 壓亮 ~ +1.0 提亮)
    var shadows: Double = 0.0           // 陰影微調 (-1.0 壓暗 ~ +1.0 提亮)
    var coolTemp: Double = 6500         // 白平衡色溫（3500K 冷 ~ 9500K 暖）
    var pinkTint: Double = 0            // 白平衡色調（-50 綠 ~ +50 粉嫩洋紅）
    var contrast: Double = 1.0          // 對比度 (0.5 ~ 1.6)
    var saturation: Double = 1.0        // 鮮豔飽和度 (0.0 ~ 2.0)
    var vibrance: Double = 0.0          // 自然飽和度 (-1.0 ~ +1.0，保護膚色)
    var bloom: Double = 0.0             // 高光奶油柔光強度
    var sharpen: Double = 0.0           // 高清細節銳化 (0.0 ~ 1.0)
    var denoise: Double = 0.0           // 低光源降噪 (0.0 ~ 1.0)
    var skinSmooth: Double = 0.0        // 人像柔焦磨皮 (0.0 ~ 1.0)
    var skinBrighten: Double = 0.0      // 人像膚色提亮 (0.0 ~ 1.0)
    var rosyTone: Double = 0.0          // 氣色紅潤 (0.0 ~ 1.0)
    var faceSlim: Double = 0.0          // 自然瘦臉 (0.0 ~ 1.0)
    var eyeEnlarge: Double = 0.0        // 大眼明眸 (0.0 ~ 1.0)
    var grain: Double = 0.0             // 底片顆粒 (0.0 ~ 1.0)
    var vignette: Double = 0.0          // 電影暗角 (0.0 ~ 1.0)
    var fade: Double = 0.0              // 霧感褪色黑階 (0.0 ~ 1.0)
    var sepia: Double = 0.0             // 復古暖棕／銀鹽單色調 (0.0 ~ 1.0)
    var hsl: HSLAdjustments = HSLAdjustments()

    init(
        intensity: Double = 0.30,
        effectiveScale: Double = 1.0,
        exposure: Double = 0.0,
        brightness: Double = 0.0,
        shadowLift: Double = 0.0,
        highlightProtect: Double = 1.0,
        highlights: Double = 0.0,
        shadows: Double = 0.0,
        coolTemp: Double = 6500,
        pinkTint: Double = 0,
        contrast: Double = 1.0,
        saturation: Double = 1.0,
        vibrance: Double = 0.0,
        bloom: Double = 0.0,
        sharpen: Double = 0.0,
        denoise: Double = 0.0,
        skinSmooth: Double = 0.0,
        skinBrighten: Double = 0.0,
        rosyTone: Double = 0.0,
        faceSlim: Double = 0.0,
        eyeEnlarge: Double = 0.0,
        grain: Double = 0.0,
        vignette: Double = 0.0,
        fade: Double = 0.0,
        sepia: Double = 0.0,
        hsl: HSLAdjustments = HSLAdjustments()
    ) {
        self.intensity = intensity
        self.effectiveScale = effectiveScale
        self.exposure = exposure
        self.brightness = brightness
        self.shadowLift = shadowLift
        self.highlightProtect = highlightProtect
        self.highlights = highlights
        self.shadows = shadows
        self.coolTemp = coolTemp
        self.pinkTint = pinkTint
        self.contrast = contrast
        self.saturation = saturation
        self.vibrance = vibrance
        self.bloom = bloom
        self.sharpen = sharpen
        self.denoise = denoise
        self.skinSmooth = skinSmooth
        self.skinBrighten = skinBrighten
        self.rosyTone = rosyTone
        self.faceSlim = faceSlim
        self.eyeEnlarge = eyeEnlarge
        self.grain = grain
        self.vignette = vignette
        self.fade = fade
        self.sepia = sepia
        self.hsl = hsl
    }

    /// 向下相容解碼，確保舊版已存的自訂濾鏡配方可正常載入
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        intensity = try c.decodeIfPresent(Double.self, forKey: .intensity) ?? 0.30
        effectiveScale = try c.decodeIfPresent(Double.self, forKey: .effectiveScale) ?? 1.0
        exposure = try c.decodeIfPresent(Double.self, forKey: .exposure) ?? 0.0
        brightness = try c.decodeIfPresent(Double.self, forKey: .brightness) ?? 0.0
        shadowLift = try c.decodeIfPresent(Double.self, forKey: .shadowLift) ?? 0.0
        highlightProtect = try c.decodeIfPresent(Double.self, forKey: .highlightProtect) ?? 1.0
        highlights = try c.decodeIfPresent(Double.self, forKey: .highlights) ?? 0.0
        shadows = try c.decodeIfPresent(Double.self, forKey: .shadows) ?? 0.0
        coolTemp = try c.decodeIfPresent(Double.self, forKey: .coolTemp) ?? 6500
        pinkTint = try c.decodeIfPresent(Double.self, forKey: .pinkTint) ?? 0.0
        contrast = try c.decodeIfPresent(Double.self, forKey: .contrast) ?? 1.0
        saturation = try c.decodeIfPresent(Double.self, forKey: .saturation) ?? 1.0
        vibrance = try c.decodeIfPresent(Double.self, forKey: .vibrance) ?? 0.0
        bloom = try c.decodeIfPresent(Double.self, forKey: .bloom) ?? 0.0
        sharpen = try c.decodeIfPresent(Double.self, forKey: .sharpen) ?? 0.0
        denoise = try c.decodeIfPresent(Double.self, forKey: .denoise) ?? 0.0
        skinSmooth = try c.decodeIfPresent(Double.self, forKey: .skinSmooth) ?? 0.0
        skinBrighten = try c.decodeIfPresent(Double.self, forKey: .skinBrighten) ?? 0.0
        rosyTone = try c.decodeIfPresent(Double.self, forKey: .rosyTone) ?? 0.0
        faceSlim = try c.decodeIfPresent(Double.self, forKey: .faceSlim) ?? 0.0
        eyeEnlarge = try c.decodeIfPresent(Double.self, forKey: .eyeEnlarge) ?? 0.0
        grain = try c.decodeIfPresent(Double.self, forKey: .grain) ?? 0.0
        vignette = try c.decodeIfPresent(Double.self, forKey: .vignette) ?? 0.0
        fade = try c.decodeIfPresent(Double.self, forKey: .fade) ?? 0.0
        sepia = try c.decodeIfPresent(Double.self, forKey: .sepia) ?? 0.0
        hsl = try c.decodeIfPresent(HSLAdjustments.self, forKey: .hsl) ?? HSLAdjustments()
    }

    var hasAnyManualAdjustment: Bool {
        abs(exposure) > 0.001 ||
        abs(brightness) > 0.001 ||
        abs(contrast - 1.0) > 0.001 ||
        abs(highlights) > 0.001 ||
        abs(shadows) > 0.001 ||
        shadowLift > 0.001 ||
        highlightProtect < 0.999 ||
        abs(coolTemp - 6500) > 5 ||
        abs(pinkTint) > 0.1 ||
        abs(saturation - 1.0) > 0.001 ||
        abs(vibrance) > 0.001 ||
        bloom > 0.005 ||
        sharpen > 0.005 ||
        denoise > 0.005 ||
        skinSmooth > 0.005 ||
        skinBrighten > 0.005 ||
        rosyTone > 0.005 ||
        grain > 0.005 ||
        vignette > 0.005 ||
        fade > 0.005 ||
        sepia > 0.005 ||
        hsl.hasChanges
    }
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

/// Core Image GPU 濾鏡、光影、HSL 3D LUT、降噪與人像美顏引擎
final class FilterEngine {
    static let shared = FilterEngine()

    let context: CIContext

    // 3D LUT HSL 緩存（避免重複於 CPU 計算 24^3 查找表）
    private let cubeLock = NSLock()
    private var cachedHSL: HSLAdjustments?
    private var cachedCubeData: Data?
    private let cubeDimension = 24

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
            let newW = extent.height * targetRatio
            let dx = (extent.width - newW) * 0.5
            cropRect = CGRect(x: extent.minX + dx, y: extent.minY, width: newW, height: extent.height)
        } else {
            let newH = extent.width / targetRatio
            let dy = (extent.height - newH) * 0.5
            cropRect = CGRect(x: extent.minX, y: extent.minY + dy, width: extent.width, height: newH)
        }

        return image
            .cropped(to: cropRect.integral)
            .transformed(by: CGAffineTransform(translationX: -cropRect.integral.minX, y: -cropRect.integral.minY))
    }

    /// 套用完整 GPU 光影、白平衡、自然飽和度、8 色 HSL、降噪、銳化、人像美肌與風格濾鏡管線
    func apply(
        to input: CIImage,
        params: FilterParams,
        bypass: Bool = false,
        isHighRes: Bool = false
    ) -> CIImage {
        if bypass {
            return input
        }

        let rawEff = min(1.0, max(0.0, params.intensity * params.effectiveScale))
        // 若使用者在原圖基礎上手動拉動光影/色彩/HSL/降噪/美顏滑桿，自動啟用混合
        let effectiveIntensity: Double
        if rawEff > 0.001 {
            effectiveIntensity = rawEff
        } else if params.hasAnyManualAdjustment {
            effectiveIntensity = 1.0
        } else {
            return input
        }

        var working = input

        // 0A. 低光源邊緣保護降噪
        if params.denoise > 0.01 {
            let nr = CIFilter.noiseReduction()
            nr.inputImage = working
            nr.noiseLevel = Float(0.01 + params.denoise * 0.085)
            nr.sharpness = Float(max(0.15, 0.65 - params.denoise * 0.40))
            if let out = nr.outputImage {
                working = out.cropped(to: input.extent)
            }
        }

        // 0B. 人像分層透亮美肌 + 膚色提亮 / 氣色紅潤
        if params.skinSmooth > 0.01 {
            working = applyEdgePreservingBeauty(to: working, strength: params.skinSmooth, isHighRes: isHighRes)
        }
        if params.skinBrighten > 0.01 || params.rosyTone > 0.01 {
            working = applySkinToneEnhance(to: working, brighten: params.skinBrighten, rosy: params.rosyTone)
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

        // 2. 高光與陰影（同時支援壓低過曝高光、提亮暗部細節與壓暗陰影）
        let combinedShadowLift = max(0.0, params.shadowLift + max(0.0, params.shadows) * 0.85)
        let combinedHighlight = min(1.0, max(0.25, params.highlightProtect - max(0.0, -params.highlights) * 0.58))
        if combinedShadowLift > 0.001 || combinedHighlight < 0.999 {
            let hsFilter = CIFilter.highlightShadowAdjust()
            hsFilter.inputImage = working
            hsFilter.shadowAmount = Float(min(1.0, combinedShadowLift))
            hsFilter.highlightAmount = Float(combinedHighlight)
            if let out = hsFilter.outputImage {
                working = out
            }
        }
        // 正向高光提亮或負向陰影加深（使用微幅 Gamma / Exposure 輔助）
        if params.highlights > 0.01 || params.shadows < -0.01 {
            let toneCurve = CIFilter(name: "CIToneCurve")
            toneCurve?.setValue(working, forKey: kCIInputImageKey)
            let sShift = CGFloat(params.shadows * 0.14) // negative -> crush shadows
            let hShift = CGFloat(params.highlights * 0.14) // positive -> lift highlights
            toneCurve?.setValue(CIVector(x: 0.0, y: 0.0), forKey: "inputPoint0")
            toneCurve?.setValue(CIVector(x: 0.25, y: max(0.05, 0.25 + sShift)), forKey: "inputPoint1")
            toneCurve?.setValue(CIVector(x: 0.50, y: 0.50), forKey: "inputPoint2")
            toneCurve?.setValue(CIVector(x: 0.75, y: min(0.95, 0.75 + hShift)), forKey: "inputPoint3")
            toneCurve?.setValue(CIVector(x: 1.0, y: 1.0), forKey: "inputPoint4")
            if let out = toneCurve?.outputImage {
                working = out
            }
        }

        // 3. 白平衡（色溫 3500K 冷 ~ 9500K 暖，色調 -50 綠 ~ +50 洋紅）
        if abs(params.coolTemp - 6500) > 5 || abs(params.pinkTint) > 0.1 {
            let tempFilter = CIFilter.temperatureAndTint()
            tempFilter.inputImage = working
            // 注意 CITemperatureAndTint：targetNeutral.x < 6500 畫面變暖，> 6500 畫面變冷
            // 為了維持舊版林襄參數相容（coolTemp = 5950 偏冷白），將 > 6500 轉為偏暖、低於 6500 維持冷白方向
            // 實測：原本程式 neutral=(6500,0), targetNeutral=(5950, 16) 產生清透冷白微粉調
            tempFilter.neutral = CIVector(x: 6500, y: 0)
            tempFilter.targetNeutral = CIVector(x: CGFloat(params.coolTemp), y: CGFloat(params.pinkTint))
            if let out = tempFilter.outputImage {
                working = out
            }
        }

        // 4. 亮度、對比度與鮮豔飽和度
        if abs(params.brightness) > 0.001 || abs(params.contrast - 1.0) > 0.001 || abs(params.saturation - 1.0) > 0.001 {
            let ccFilter = CIFilter.colorControls()
            ccFilter.inputImage = working
            ccFilter.brightness = Float(params.brightness * 0.45)
            ccFilter.contrast = Float(params.contrast)
            ccFilter.saturation = Float(params.saturation)
            if let out = ccFilter.outputImage {
                working = out
            }
        }

        // 5. 自然飽和度（Apple 原生 CIVibrance，自動保護人像膚色不失真）
        if abs(params.vibrance) > 0.005 {
            let vibFilter = CIFilter.vibrance()
            vibFilter.inputImage = working
            vibFilter.amount = Float(params.vibrance)
            if let out = vibFilter.outputImage {
                working = out
            }
        }

        // 6. 8 色獨立 HSL 混色器（GPU 3D LUT CIColorCube）
        if params.hsl.hasChanges {
            working = applyHSLColorCube(to: working, hsl: params.hsl)
        }

        // 7. 高光奶油柔光（CIBloom）
        if params.bloom > 0.01 {
            let bloomFilter = CIFilter.bloom()
            bloomFilter.inputImage = working
            bloomFilter.intensity = Float(params.bloom)
            bloomFilter.radius = isHighRes ? 16.0 : 8.0
            if let out = bloomFilter.outputImage {
                working = out.cropped(to: input.extent)
            }
        }

        // 7B. 復古暖棕／銀鹽單色調（CISepiaTone）
        if params.sepia > 0.005 {
            let sepiaFilter = CIFilter.sepiaTone()
            sepiaFilter.inputImage = working
            sepiaFilter.intensity = Float(params.sepia)
            if let out = sepiaFilter.outputImage {
                working = out.cropped(to: input.extent)
            }
        }

        // 7C. 復古霧感褪色黑階（抬升暗部黑點，呈現膠片／寶麗來柔霧感）
        if params.fade > 0.005 {
            let fadeCurve = CIFilter(name: "CIToneCurve")
            let lift = CGFloat(params.fade * 0.16)
            fadeCurve?.setValue(working, forKey: kCIInputImageKey)
            fadeCurve?.setValue(CIVector(x: 0.0, y: lift), forKey: "inputPoint0")
            fadeCurve?.setValue(CIVector(x: 0.25, y: 0.25 + lift * 0.65), forKey: "inputPoint1")
            fadeCurve?.setValue(CIVector(x: 0.50, y: 0.50 + lift * 0.22), forKey: "inputPoint2")
            fadeCurve?.setValue(CIVector(x: 0.75, y: 0.75), forKey: "inputPoint3")
            fadeCurve?.setValue(CIVector(x: 1.0, y: 1.0 - lift * 0.15), forKey: "inputPoint4")
            if let out = fadeCurve?.outputImage {
                working = out.cropped(to: input.extent)
            }
        }

        // 7D. 電影暗角（CIVignette）
        if params.vignette > 0.005 {
            let vig = CIFilter.vignette()
            vig.inputImage = working
            vig.intensity = Float(params.vignette * 1.9)
            vig.radius = 1.6
            if let out = vig.outputImage {
                working = out.cropped(to: input.extent)
            }
        }

        // 7E. 底片顆粒（GPU CIRandomGenerator 單色雜訊柔光疊加）
        if params.grain > 0.005 {
            if let noiseImg = CIFilter.randomGenerator().outputImage?.cropped(to: input.extent) {
                let monoNoise = CIFilter.colorControls()
                monoNoise.inputImage = noiseImg
                monoNoise.saturation = 0.0
                monoNoise.contrast = 1.15
                if let grayGrain = monoNoise.outputImage?.cropped(to: input.extent) {
                    let softLight = CIFilter.softLightBlendMode()
                    softLight.inputImage = grayGrain
                    softLight.backgroundImage = working
                    if let grained = softLight.outputImage?.cropped(to: input.extent) {
                        let mixGrain = CIFilter.dissolveTransition()
                        mixGrain.inputImage = working
                        mixGrain.targetImage = grained
                        mixGrain.time = Float(min(0.45, params.grain * 0.38))
                        if let out = mixGrain.outputImage {
                            working = out.cropped(to: input.extent)
                        }
                    }
                }
            }
        }

        // 8. 依濾鏡總強度與原圖混合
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

        // 9. 最後一步：高清細節銳化
        if params.sharpen > 0.005 {
            let sharpFilter = CIFilter.sharpenLuminance()
            sharpFilter.inputImage = blended
            sharpFilter.sharpness = Float(params.sharpen * 1.45)
            sharpFilter.radius = isHighRes ? 2.2 : 1.6
            if let out = sharpFilter.outputImage {
                blended = out
            }
        }

        return blended.cropped(to: input.extent)
    }

    // MARK: - 8 色獨立 HSL 3D LUT GPU 加速
    private func applyHSLColorCube(to image: CIImage, hsl: HSLAdjustments) -> CIImage {
        let cubeData: Data
        cubeLock.lock()
        if cachedHSL == hsl, let existing = cachedCubeData {
            cubeData = existing
        } else {
            let built = buildHSLCubeData(hsl: hsl, size: cubeDimension)
            cachedHSL = hsl
            cachedCubeData = built
            cubeData = built
        }
        cubeLock.unlock()

        let cubeFilter = CIFilter.colorCube()
        cubeFilter.inputImage = image
        cubeFilter.cubeDimension = Float(cubeDimension)
        cubeFilter.cubeData = cubeData
        return cubeFilter.outputImage ?? image
    }

    private func buildHSLCubeData(hsl: HSLAdjustments, size: Int) -> Data {
        var activeBands: [(center: Double, h: Double, s: Double, l: Double)] = []
        for ch in HSLColorChannel.allCases {
            let band = hsl[ch]
            if !band.isZero {
                activeBands.append((ch.centerHue, band.hue, band.saturation, band.luminance))
            }
        }

        var floats = [Float](repeating: 0, count: size * size * size * 4)
        let denom = Double(size - 1)
        let halfWidth = 42.0
        var offset = 0

        for bIdx in 0..<size {
            let b = Double(bIdx) / denom
            for gIdx in 0..<size {
                let g = Double(gIdx) / denom
                for rIdx in 0..<size {
                    let r = Double(rIdx) / denom

                    let (h, s, l) = rgbToHsl(r: r, g: g, b: b)
                    var outR = r
                    var outG = g
                    var outB = b

                    if s >= 0.025 {
                        var dH = 0.0
                        var dS = 0.0
                        var dL = 0.0
                        for band in activeBands {
                            var dist = abs(h - band.center)
                            if dist > 180.0 { dist = 360.0 - dist }
                            if dist < halfWidth {
                                let w = 0.5 * (1.0 + cos(.pi * dist / halfWidth))
                                dH += band.h * w
                                dS += band.s * w
                                dL += band.l * w
                            }
                        }
                        if abs(dH) > 1e-4 || abs(dS) > 1e-4 || abs(dL) > 1e-4 {
                            let chromaWeight = min(1.0, s * 4.5)
                            let nextH = (h + dH * chromaWeight + 360.0).truncatingRemainder(dividingBy: 360.0)
                            let nextS = min(1.0, max(0.0, s * (1.0 + dS / 100.0)))
                            let nextL = min(1.0, max(0.0, l + (dL / 100.0) * 0.42 * chromaWeight * (1.0 - abs(2.0 * l - 1.0) * 0.55)))
                            (outR, outG, outB) = hslToRgb(h: nextH, s: nextS, l: nextL)
                        }
                    }

                    floats[offset] = Float(min(1.0, max(0.0, outR)))
                    floats[offset + 1] = Float(min(1.0, max(0.0, outG)))
                    floats[offset + 2] = Float(min(1.0, max(0.0, outB)))
                    floats[offset + 3] = 1.0
                    offset += 4
                }
            }
        }

        return floats.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    private func rgbToHsl(r: Double, g: Double, b: Double) -> (Double, Double, Double) {
        let maxC = max(r, max(g, b))
        let minC = min(r, min(g, b))
        let l = (maxC + minC) * 0.5
        let d = maxC - minC
        if d < 1e-5 { return (0, 0, l) }
        let s = l > 0.5 ? d / (2.0 - maxC - minC) : d / (maxC + minC)
        var h: Double
        if maxC == r {
            h = ((g - b) / d + (g < b ? 6.0 : 0.0)) * 60.0
        } else if maxC == g {
            h = ((b - r) / d + 2.0) * 60.0
        } else {
            h = ((r - g) / d + 4.0) * 60.0
        }
        return (h, s, l)
    }

    private func hueToRgb(p: Double, q: Double, t: Double) -> Double {
        var tt = t
        if tt < 0 { tt += 1 }
        if tt > 1 { tt -= 1 }
        if tt < 1.0 / 6.0 { return p + (q - p) * 6.0 * tt }
        if tt < 0.5 { return q }
        if tt < 2.0 / 3.0 { return p + (q - p) * (2.0 / 3.0 - tt) * 6.0 }
        return p
    }

    private func hslToRgb(h: Double, s: Double, l: Double) -> (Double, Double, Double) {
        let hh = ((h.truncatingRemainder(dividingBy: 360.0) + 360.0).truncatingRemainder(dividingBy: 360.0)) / 360.0
        if s <= 1e-5 { return (l, l, l) }
        let q = l < 0.5 ? l * (1.0 + s) : l + s - l * s
        let p = 2.0 * l - q
        return (
            hueToRgb(p: p, q: q, t: hh + 1.0 / 3.0),
            hueToRgb(p: p, q: q, t: hh),
            hueToRgb(p: p, q: q, t: hh - 1.0 / 3.0)
        )
    }

    /// 膚色提亮與氣色紅潤（透過針對橙／紅膚色色域的 HSL 微調實現，不影響背景色）
    private func applySkinToneEnhance(to image: CIImage, brighten: Double, rosy: Double) -> CIImage {
        var skinHSL = HSLAdjustments()
        skinHSL.orange = HSLBand(
            hue: -rosy * 7.0,
            saturation: rosy * 18.0 - brighten * 8.0,
            luminance: brighten * 36.0
        )
        skinHSL.red = HSLBand(
            hue: rosy * 4.0,
            saturation: rosy * 20.0,
            luminance: brighten * 18.0
        )
        return applyHSLColorCube(to: image, hsl: skinHSL)
    }

    /// 邊緣保護分層美肌：利用 CINoiseReduction + 邊緣遮罩保護五官線條
    private func applyEdgePreservingBeauty(to image: CIImage, strength: Double, isHighRes: Bool) -> CIImage {
        let clamped = min(1.0, max(0.0, strength))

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

        let blend = CIFilter.blendWithMask()
        blend.inputImage = smoothed
        blend.backgroundImage = image
        blend.maskImage = mask

        guard let beautyFull = blend.outputImage?.cropped(to: image.extent) else {
            return image
        }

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
        format.opaque = false

        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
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

    /// 從 UIImage 輸出支援透明通道的 PNG Data（供 AI 去背透明底直存相簿）
    func renderPNGData(from uiImage: UIImage) -> Data? {
        uiImage.pngData()
    }
}
