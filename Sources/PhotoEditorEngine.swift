import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit
import Vision

// MARK: - 編輯狀態資料模型

enum CropAspectOption: String, CaseIterable, Identifiable {
    case original = "原比例"
    case r1x1 = "1:1"
    case r3x4 = "3:4"
    case r4x3 = "4:3"
    case r4x5 = "4:5"
    case r9x16 = "9:16"
    case r16x9 = "16:9"

    var id: String { rawValue }

    var ratio: CGFloat? {
        switch self {
        case .original: return nil
        case .r1x1: return 1.0
        case .r3x4: return 3.0 / 4.0
        case .r4x3: return 4.0 / 3.0
        case .r4x5: return 4.0 / 5.0
        case .r9x16: return 9.0 / 16.0
        case .r16x9: return 16.0 / 9.0
        }
    }
}

struct GeometryParams: Equatable {
    var aspect: CropAspectOption = .original
    var rotate90: Int = 0         // 0, 90, 180, 270
    var straighten: Double = 0.0  // -45 ~ +45 度
    var flipH: Bool = false
    var flipV: Bool = false
    var perspectiveV: Double = 0.0 // -40 ~ +40（建築垂直梯形校正）
    var perspectiveH: Double = 0.0 // -40 ~ +40（水平透視校正）

    var hasChanges: Bool {
        aspect != .original ||
        (rotate90 % 360) != 0 ||
        abs(straighten) > 0.05 ||
        flipH ||
        flipV ||
        abs(perspectiveV) > 0.2 ||
        abs(perspectiveH) > 0.2
    }
}

/// 統一手繪筆刷路徑（標準化左上座標 0..1）
struct EditorBrushStroke: Equatable, Identifiable {
    let id = UUID()
    var points: [CGPoint]
    var radius: CGFloat
    var isKeep: Bool = true
}

enum LocalMaskMode: String, CaseIterable, Identifiable {
    case none = "關閉"
    case sky = "天空"
    case face = "人臉"
    case brush = "手繪"
    case radial = "徑向"
    case linear = "漸層"

    var id: String { rawValue }
}

struct LocalMaskParams: Equatable {
    var mode: LocalMaskMode = .none
    var invert: Bool = false
    var showOverlay: Bool = false
    var feather: Double = 0.5
    var brushSize: CGFloat = 0.08
    var strokes: [EditorBrushStroke] = []
    var centerX: CGFloat = 0.5
    var centerY: CGFloat = 0.42
    var radius: CGFloat = 0.34
    var linearSplit: CGFloat = 0.45

    var exposure: Double = 0.0
    var contrast: Double = 0.0
    var temperature: Double = 0.0
    var saturation: Double = 0.0
    var clarity: Double = 0.0

    var hasEffect: Bool {
        guard mode != .none else { return false }
        if showOverlay { return true }
        return abs(exposure) > 0.01 ||
            abs(contrast) > 0.01 ||
            abs(temperature) > 0.01 ||
            abs(saturation) > 0.01 ||
            abs(clarity) > 0.01
    }
}

enum BackgroundReplaceMode: String, CaseIterable, Identifiable {
    case transparent = "透明 PNG"
    case white = "純白電商"
    case idBlue = "證件藍"
    case idRed = "證件紅"
    case studioGray = "質感灰"
    case gradientPink = "粉嫩漸層"
    case bokeh = "AI 景深虛化"
    case customImage = "自訂背景圖"

    var id: String { rawValue }
}

struct BackgroundRemovalParams: Equatable {
    var enabled: Bool = false
    var mode: BackgroundReplaceMode = .transparent
    var feather: Double = 0.25
    var bokehStrength: Double = 0.65
    var showMaskOverlay: Bool = false
    var refineBrushSize: CGFloat = 0.032
    var refineStrokes: [EditorBrushStroke] = []
}

enum OutpaintPreset: String, CaseIterable, Identifiable {
    case none = "關閉"
    case expand120 = "外擴 1.2x"
    case expand135 = "外擴 1.35x"
    case expand150 = "外擴 1.5x"
    case to1x1 = "擴成 1:1"
    case to3x4 = "擴成 3:4"
    case to4x5 = "擴成 4:5"
    case to9x16 = "擴成 9:16"
    case to16x9 = "擴成 16:9"

    var id: String { rawValue }
}

struct PhotoEditorState: Equatable {
    var geometry = GeometryParams()
    var healBrushSize: CGFloat = 0.045
    var healStrokes: [EditorBrushStroke] = []
    var localMask = LocalMaskParams()
    var bgRemoval = BackgroundRemovalParams()
    var outpaint: OutpaintPreset = .none
}

struct PhotoRenderResult {
    let beforeImage: UIImage
    let afterImage: UIImage
    let isTransparentPNG: Bool
}

// MARK: - 全能修圖與實用 AI 引擎（Core Image + Apple Vision）

final class PhotoEditorEngine {
    static let shared = PhotoEditorEngine()

    private let ciContext: CIContext

    private init() {
        self.ciContext = CIContext(options: [
            .useSoftwareRenderer: false,
            .cacheIntermediates: false
        ])
    }

    /// 完整非破壞性修圖與實用 AI 管線（支援即時預覽與全解析度匯出）
    func render(
        source: UIImage,
        editorState: PhotoEditorState,
        filterParams: FilterParams,
        applyFilter: Bool,
        applyDateStamp: Bool,
        customBackground: UIImage?,
        maxPreviewDimension: CGFloat?,
        includeMaskOverlay: Bool
    ) -> PhotoRenderResult? {
        guard let normalized = normalizeOrientation(source) else { return nil }
        var workingUI = maxPreviewDimension.map { downscaleUIImage(normalized, maxEdge: $0) } ?? normalized

        // 1. AI 擴圖（生成式邊緣填充）
        if editorState.outpaint != .none {
            workingUI = applyOutpaint(to: workingUI, preset: editorState.outpaint)
        }

        guard let workCG = workingUI.cgImage else { return nil }
        var workingCI = CIImage(cgImage: workCG)

        // 2. 構圖幾何變換（旋轉、翻轉、水平拉正、垂直/水平透視校正、比例裁切）
        if editorState.geometry.hasChanges {
            workingCI = applyGeometry(to: workingCI, geo: editorState.geometry)
        }

        // 建立對齊後的原圖參考供 Before / After 對比拉桿使用
        guard let alignedBeforeCG = ciContext.createCGImage(workingCI, from: workingCI.extent) else {
            return nil
        }
        let alignedBeforeUI = UIImage(cgImage: alignedBeforeCG, scale: 1.0, orientation: .up)

        // 3. 污點／雜物移除（多尺度邊界推進修補）
        if !editorState.healStrokes.isEmpty {
            if let healedUI = applySpotRemoval(to: alignedBeforeUI, strokes: editorState.healStrokes),
               let healedCG = healedUI.cgImage {
                workingCI = CIImage(cgImage: healedCG)
            }
        }

        // 4. 人像五官微調（Apple Vision 人臉特徵點自動定位：自然瘦臉 ＋ 大眼明眸）
        if applyFilter && (filterParams.faceSlim > 0.01 || filterParams.eyeEnlarge > 0.01) {
            workingCI = applyPortraitWarp(
                to: workingCI,
                faceSlim: filterParams.faceSlim,
                eyeEnlarge: filterParams.eyeEnlarge
            )
        }

        // 5. 光影、白平衡、自然飽和度、8 色 HSL、降噪、銳化、人像磨皮提亮與風格濾鏡
        if applyFilter {
            let isHighRes = maxPreviewDimension == nil
            workingCI = FilterEngine.shared.apply(
                to: workingCI,
                params: filterParams,
                bypass: false,
                isHighRes: isHighRes
            )
        }

        // 6. 局部調整／遮罩（天空、人臉、手繪筆刷、徑向、線性漸層）
        var maskParams = editorState.localMask
        if !includeMaskOverlay {
            maskParams.showOverlay = false
        }
        if maskParams.hasEffect {
            workingCI = applyLocalMask(to: workingCI, params: maskParams)
        }

        // 7. 一鍵 AI 去背與換背景（Apple Vision 前景分離 ＋ 放大手繪精修）
        var isTransparent = false
        if editorState.bgRemoval.enabled {
            var bgParams = editorState.bgRemoval
            if !includeMaskOverlay {
                bgParams.showMaskOverlay = false
            }
            workingCI = applyBackgroundReplacement(
                to: workingCI,
                params: bgParams,
                customBackground: customBackground
            )
            isTransparent = (bgParams.mode == .transparent && !bgParams.showMaskOverlay)
        }

        guard let finalCG = ciContext.createCGImage(workingCI, from: workingCI.extent) else {
            return nil
        }
        var finalUI = UIImage(cgImage: finalCG, scale: 1.0, orientation: .up)

        // 8. 復古 CCD 日期戳記
        if applyDateStamp {
            finalUI = FilterEngine.shared.overlayCCDDateStamp(on: finalUI)
        }

        return PhotoRenderResult(
            beforeImage: alignedBeforeUI,
            afterImage: finalUI,
            isTransparentPNG: isTransparent
        )
    }

    // MARK: - 1. 裁切、旋轉、翻轉與透視校正

    func applyGeometry(to input: CIImage, geo: GeometryParams) -> CIImage {
        var img = normalizeOrigin(input)

        // 1A. 90 度旋轉與翻轉
        let rotSteps = ((geo.rotate90 % 360) + 360) % 360
        if rotSteps != 0 {
            let radians = -CGFloat(rotSteps) * .pi / 180.0
            img = normalizeOrigin(img.transformed(by: CGAffineTransform(rotationAngle: radians)))
        }
        if geo.flipH {
            img = normalizeOrigin(img.transformed(by: CGAffineTransform(scaleX: -1, y: 1)))
        }
        if geo.flipV {
            img = normalizeOrigin(img.transformed(by: CGAffineTransform(scaleX: 1, y: -1)))
        }

        // 1B. 水平拉正（自動內接縮放避免黑角）
        if abs(geo.straighten) > 0.05 {
            let w = img.extent.width
            let h = img.extent.height
            let rad = -CGFloat(geo.straighten) * .pi / 180.0
            let absSin = abs(sin(rad))
            let absCos = abs(cos(rad))
            let zoom = max(absCos + (h / max(1, w)) * absSin, absCos + (w / max(1, h)) * absSin)

            let cx = w * 0.5
            let cy = h * 0.5
            var t = CGAffineTransform(translationX: cx, y: cy)
            t = t.rotated(by: rad)
            t = t.scaledBy(x: zoom, y: zoom)
            t = t.translatedBy(x: -cx, y: -cy)

            img = normalizeOrigin(img.transformed(by: t).cropped(to: CGRect(x: 0, y: 0, width: w, height: h)))
        }

        // 1C. 垂直與水平透視校正（CIPerspectiveCorrection，無黑邊安全內縮）
        if abs(geo.perspectiveV) > 0.2 || abs(geo.perspectiveH) > 0.2 {
            let w = img.extent.width
            let h = img.extent.height
            let kv = CGFloat(geo.perspectiveV / 40.0) * 0.22
            let kh = CGFloat(geo.perspectiveH / 40.0) * 0.22

            let topInset = kv > 0 ? kv : 0
            let botInset = kv < 0 ? -kv : 0
            let leftInset = kh > 0 ? kh : 0
            let rightInset = kh < 0 ? -kh : 0

            // CIImage 座標原點在左下角
            let tl = CGPoint(x: w * topInset, y: h * (1.0 - leftInset))
            let tr = CGPoint(x: w * (1.0 - topInset), y: h * (1.0 - rightInset))
            let br = CGPoint(x: w * (1.0 - botInset), y: h * rightInset)
            let bl = CGPoint(x: w * botInset, y: h * leftInset)

            let persp = CIFilter.perspectiveCorrection()
            persp.inputImage = img
            persp.topLeft = tl
            persp.topRight = tr
            persp.bottomRight = br
            persp.bottomLeft = bl
            if let out = persp.outputImage {
                img = normalizeOrigin(out)
            }
        }

        // 1D. 畫面比例裁切
        if let targetRatio = geo.aspect.ratio {
            let w = img.extent.width
            let h = img.extent.height
            let cur = w / max(1, h)
            if abs(cur - targetRatio) > 0.004 {
                let rect: CGRect
                if cur > targetRatio {
                    let cw = h * targetRatio
                    rect = CGRect(x: (w - cw) * 0.5, y: 0, width: cw, height: h)
                } else {
                    let ch = w / targetRatio
                    rect = CGRect(x: 0, y: (h - ch) * 0.5, width: w, height: ch)
                }
                img = normalizeOrigin(img.cropped(to: rect.integral))
            }
        }

        return img
    }

    // MARK: - 2. 污點／雜物移除（洋蔥皮邊界推進修補 ＋ 微紋理顆粒融合）

    func applySpotRemoval(to image: UIImage, strokes: [EditorBrushStroke]) -> UIImage? {
        guard !strokes.isEmpty, let srcCG = image.cgImage else { return image }
        let fullW = srcCG.width
        let fullH = srcCG.height

        let maxWork: CGFloat = 900
        let scale = min(1.0, maxWork / CGFloat(max(fullW, fullH)))
        let ww = max(16, Int((CGFloat(fullW) * scale).rounded()))
        let wh = max(16, Int((CGFloat(fullH) * scale).rounded()))

        // 準備工作像素陣列 RGBA
        var pixels = [UInt8](repeating: 0, count: ww * wh * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let drawSrcOK: Bool = pixels.withUnsafeMutableBytes { buf in
            guard let ptr = buf.baseAddress,
                  let ctx = CGContext(
                    data: ptr,
                    width: ww,
                    height: wh,
                    bitsPerComponent: 8,
                    bytesPerRow: ww * 4,
                    space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(srcCG, in: CGRect(x: 0, y: 0, width: ww, height: wh))
            return true
        }
        guard drawSrcOK else { return image }

        // 建立塗抹遮罩（使用 UIGraphicsImageRenderer 以左上座標對齊手指筆畫）
        let maskImg = renderStrokeMaskUIImage(strokes: strokes, size: CGSize(width: ww, height: wh), featherRadius: 0)
        guard let maskCG = maskImg.cgImage else { return image }

        var maskBytes = [UInt8](repeating: 0, count: ww * wh * 4)
        let drawMaskOK: Bool = maskBytes.withUnsafeMutableBytes { buf in
            guard let ptr = buf.baseAddress,
                  let mCtx = CGContext(
                    data: ptr,
                    width: ww,
                    height: wh,
                    bitsPerComponent: 8,
                    bytesPerRow: ww * 4,
                    space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else { return false }
            mCtx.draw(maskCG, in: CGRect(x: 0, y: 0, width: ww, height: wh))
            return true
        }
        guard drawMaskOK else { return image }

        var mask = [UInt8](repeating: 0, count: ww * wh)
        var minX = ww, minY = wh, maxX = 0, maxY = 0
        var unknownCount = 0

        for y in 0..<wh {
            for x in 0..<ww {
                let idx = y * ww + x
                if maskBytes[idx * 4] > 120 {
                    mask[idx] = 1
                    unknownCount += 1
                    if x < minX { minX = x }
                    if y < minY { minY = y }
                    if x > maxX { maxX = x }
                    if y > maxY { maxY = y }
                }
            }
        }
        guard unknownCount > 0 else { return image }

        let pad = 10
        minX = max(1, minX - pad)
        minY = max(1, minY - pad)
        maxX = min(ww - 2, maxX + pad)
        maxY = min(wh - 2, maxY + pad)

        let origMask = mask
        var rBuf = [Float](repeating: 0, count: ww * wh)
        var gBuf = [Float](repeating: 0, count: ww * wh)
        var bBuf = [Float](repeating: 0, count: ww * wh)
        for i in 0..<(ww * wh) {
            rBuf[i] = Float(pixels[i * 4])
            gBuf[i] = Float(pixels[i * 4 + 1])
            bBuf[i] = Float(pixels[i * 4 + 2])
        }

        // 洋蔥皮邊界推進
        var remaining = unknownCount
        var iter = 0
        let maxIter = max(ww, wh)
        var frontier: [Int] = []
        frontier.reserveCapacity(1024)

        while remaining > 0 && iter < maxIter {
            iter += 1
            frontier.removeAll(keepingCapacity: true)
            for y in minY...maxY {
                let row = y * ww
                for x in minX...maxX {
                    let idx = row + x
                    if mask[idx] != 1 { continue }
                    if mask[idx - 1] == 0 || mask[idx + 1] == 0 || mask[idx - ww] == 0 || mask[idx + ww] == 0 {
                        frontier.append(idx)
                    }
                }
            }
            if frontier.isEmpty { break }

            for idx in frontier {
                let x = idx % ww
                let y = idx / ww
                var sR: Float = 0, sG: Float = 0, sB: Float = 0, sW: Float = 0
                for dy in -2...2 {
                    let ny = y + dy
                    if ny < 0 || ny >= wh { continue }
                    for dx in -2...2 {
                        let nx = x + dx
                        if nx < 0 || nx >= ww { continue }
                        let nIdx = ny * ww + nx
                        if mask[nIdx] == 0 {
                            let w = 1.0 / Float(dx * dx + dy * dy)
                            sR += rBuf[nIdx] * w
                            sG += gBuf[nIdx] * w
                            sB += bBuf[nIdx] * w
                            sW += w
                        }
                    }
                }
                if sW > 0 {
                    rBuf[idx] = sR / sW
                    gBuf[idx] = sG / sW
                    bBuf[idx] = sB / sW
                }
            }

            for idx in frontier { mask[idx] = 0 }
            remaining -= frontier.count
        }

        // 拉普拉斯平滑消除接縫
        for _ in 0..<10 {
            for y in minY...maxY {
                let row = y * ww
                for x in minX...maxX {
                    let idx = row + x
                    if origMask[idx] != 1 { continue }
                    rBuf[idx] = (rBuf[idx - 1] + rBuf[idx + 1] + rBuf[idx - ww] + rBuf[idx + ww]) * 0.25
                    gBuf[idx] = (gBuf[idx - 1] + gBuf[idx + 1] + gBuf[idx - ww] + gBuf[idx + ww]) * 0.25
                    bBuf[idx] = (bBuf[idx - 1] + bBuf[idx + 1] + bBuf[idx - ww] + bBuf[idx + ww]) * 0.25
                }
            }
        }

        // 估算周圍環境微雜訊標準差並補上自然顆粒
        var noiseSum: Float = 0
        var noiseCount = 0
        for y in stride(from: minY, through: maxY, by: 2) {
            for x in stride(from: minX, through: maxX, by: 2) {
                let idx = y * ww + x
                if origMask[idx] == 0 && x > 1 {
                    noiseSum += abs(Float(pixels[idx * 4]) - Float(pixels[(idx - 1) * 4]))
                    noiseCount += 1
                }
            }
        }
        let grainAmp = min(6.5, (noiseCount > 0 ? noiseSum / Float(noiseCount) : 2.0) * 0.5)

        for y in minY...maxY {
            let row = y * ww
            for x in minX...maxX {
                let idx = row + x
                if origMask[idx] != 1 { continue }
                let hVal = sin(Double(x) * 12.9898 + Double(y) * 78.233) * 43758.5453
                let frac = Float(hVal - floor(hVal))
                let noise = (frac - 0.5) * 2.0 * grainAmp
                pixels[idx * 4] = UInt8(max(0, min(255, Int((rBuf[idx] + noise).rounded()))))
                pixels[idx * 4 + 1] = UInt8(max(0, min(255, Int((gBuf[idx] + noise).rounded()))))
                pixels[idx * 4 + 2] = UInt8(max(0, min(255, Int((bBuf[idx] + noise).rounded()))))
            }
        }

        let healedWorkCG: CGImage? = pixels.withUnsafeMutableBytes { buf in
            guard let ptr = buf.baseAddress,
                  let ctx = CGContext(
                    data: ptr,
                    width: ww,
                    height: wh,
                    bitsPerComponent: 8,
                    bytesPerRow: ww * 4,
                    space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else { return nil }
            return ctx.makeImage()
        }
        guard let healedWorkCG = healedWorkCG else { return image }

        // 用羽化遮罩將修補結果無縫回貼原尺寸照片
        let fullExtent = CGRect(x: 0, y: 0, width: fullW, height: fullH)
        let origCI = CIImage(cgImage: srcCG)
        let healedCI = CIImage(cgImage: healedWorkCG)
            .transformed(by: CGAffineTransform(scaleX: CGFloat(fullW) / CGFloat(ww), y: CGFloat(fullH) / CGFloat(wh)))
            .cropped(to: fullExtent)

        let featherMaskUI = renderStrokeMaskUIImage(
            strokes: strokes,
            size: CGSize(width: fullW, height: fullH),
            featherRadius: max(2, CGFloat(min(fullW, fullH)) * 0.004)
        )
        guard let fCG = featherMaskUI.cgImage else { return image }
        let blend = CIFilter.blendWithMask()
        blend.inputImage = healedCI
        blend.backgroundImage = origCI
        blend.maskImage = CIImage(cgImage: fCG)

        guard let outCI = blend.outputImage?.cropped(to: fullExtent),
              let outCG = ciContext.createCGImage(outCI, from: fullExtent) else {
            return image
        }
        return UIImage(cgImage: outCG, scale: 1.0, orientation: .up)
    }

    // MARK: - 3. 人像五官微調（Apple Vision 人臉特徵點自動定位：瘦臉 ＋ 大眼）

    func applyPortraitWarp(to input: CIImage, faceSlim: Double, eyeEnlarge: Double) -> CIImage {
        let extent = input.extent
        let w = extent.width
        let h = extent.height
        guard w > 16, h > 16 else { return input }

        let request = VNDetectFaceLandmarksRequest()
        let handler = VNImageRequestHandler(ciImage: input, orientation: .up, options: [:])
        try? handler.perform([request])
        guard let faces = request.results, !faces.isEmpty else { return input }

        var working = input
        for face in faces.prefix(3) {
            let box = face.boundingBox // Vision 原點在左下 (0..1)，剛好與 CIImage 同向！
            let faceRect = CGRect(
                x: extent.minX + box.origin.x * w,
                y: extent.minY + box.origin.y * h,
                width: box.size.width * w,
                height: box.size.height * h
            )
            let faceDim = min(faceRect.width, faceRect.height)

            // 大眼明眸（使用左眼、右眼特徵點重心做自然微幅 BumpDistortion）
            if eyeEnlarge > 0.01 {
                let eyeRadius = Float(faceDim * 0.22)
                let eyeScale = Float(min(0.28, eyeEnlarge * 0.24))

                if let leftEye = face.landmarks?.leftEye,
                   let center = landmarkCentroid(leftEye, in: faceRect) {
                    let bump = CIFilter.bumpDistortion()
                    bump.inputImage = working
                    bump.center = center
                    bump.radius = eyeRadius
                    bump.scale = eyeScale
                    if let out = bump.outputImage { working = out.cropped(to: extent) }
                }
                if let rightEye = face.landmarks?.rightEye,
                   let center = landmarkCentroid(rightEye, in: faceRect) {
                    let bump = CIFilter.bumpDistortion()
                    bump.inputImage = working
                    bump.center = center
                    bump.radius = eyeRadius
                    bump.scale = eyeScale
                    if let out = bump.outputImage { working = out.cropped(to: extent) }
                }
            }

            // 自然瘦臉（在左右臉頰外側輕微向內微收）
            if faceSlim > 0.01 {
                let cheekR = Float(faceDim * 0.44)
                let slimScale = Float(-min(0.22, faceSlim * 0.18))
                let cheekY = faceRect.minY + faceRect.height * 0.34
                let leftCheek = CGPoint(x: faceRect.minX + faceRect.width * 0.16, y: cheekY)
                let rightCheek = CGPoint(x: faceRect.maxX - faceRect.width * 0.16, y: cheekY)

                let leftPinch = CIFilter.bumpDistortion()
                leftPinch.inputImage = working
                leftPinch.center = leftCheek
                leftPinch.radius = cheekR
                leftPinch.scale = slimScale
                if let out = leftPinch.outputImage { working = out.cropped(to: extent) }

                let rightPinch = CIFilter.bumpDistortion()
                rightPinch.inputImage = working
                rightPinch.center = rightCheek
                rightPinch.radius = cheekR
                rightPinch.scale = slimScale
                if let out = rightPinch.outputImage { working = out.cropped(to: extent) }
            }
        }

        return working.cropped(to: extent)
    }

    private func landmarkCentroid(_ region: VNFaceLandmarkRegion2D, in faceRect: CGRect) -> CGPoint? {
        let pts = region.normalizedPoints
        guard !pts.isEmpty else { return nil }
        var sx: CGFloat = 0
        var sy: CGFloat = 0
        for p in pts {
            sx += p.x
            sy += p.y
        }
        let mx = sx / CGFloat(pts.count)
        let my = sy / CGFloat(pts.count)
        return CGPoint(
            x: faceRect.origin.x + mx * faceRect.width,
            y: faceRect.origin.y + my * faceRect.height
        )
    }

    // MARK: - 4. 局部調整／遮罩（天空、人臉、手繪、徑向、漸層）

    func applyLocalMask(to input: CIImage, params: LocalMaskParams) -> CIImage {
        let extent = input.extent
        guard var maskCI = buildLocalMaskCIImage(for: input, params: params) else {
            return input
        }

        if params.invert {
            let inv = CIFilter.colorInvert()
            inv.inputImage = maskCI
            if let out = inv.outputImage {
                maskCI = out.cropped(to: extent)
            }
        }

        // 對整圖建立局部調整後版本，再以 maskCI 與原圖精準混合
        var adjusted = input

        if abs(params.exposure) > 0.01 {
            let exp = CIFilter.exposureAdjust()
            exp.inputImage = adjusted
            exp.ev = Float(params.exposure * 0.85)
            if let out = exp.outputImage { adjusted = out }
        }

        if abs(params.temperature) > 0.01 {
            let wb = CIFilter.temperatureAndTint()
            wb.inputImage = adjusted
            wb.neutral = CIVector(x: 6500, y: 0)
            // 正值暖黃、負值冷藍
            wb.targetNeutral = CIVector(x: CGFloat(6500 - params.temperature * 1600), y: 0)
            if let out = wb.outputImage { adjusted = out }
        }

        if abs(params.contrast) > 0.01 || abs(params.saturation) > 0.01 {
            let cc = CIFilter.colorControls()
            cc.inputImage = adjusted
            cc.contrast = Float(1.0 + params.contrast)
            cc.saturation = Float(max(0.0, 1.0 + params.saturation))
            if let out = cc.outputImage { adjusted = out }
        }

        if params.clarity > 0.01 {
            let unsharp = CIFilter.unsharpMask()
            unsharp.inputImage = adjusted
            unsharp.radius = Float(max(3.0, min(extent.width, extent.height) * 0.012))
            unsharp.intensity = Float(params.clarity * 0.75)
            if let out = unsharp.outputImage { adjusted = out.cropped(to: extent) }
        }

        let blend = CIFilter.blendWithMask()
        blend.inputImage = adjusted.cropped(to: extent)
        blend.backgroundImage = input
        blend.maskImage = maskCI.cropped(to: extent)
        var result = blend.outputImage?.cropped(to: extent) ?? input

        // 若開啟「紅區預覽」，將遮罩區域疊加半透明粉紅提示色
        if params.showOverlay {
            let redTint = CIImage(color: CIColor(red: 0.98, green: 0.24, blue: 0.52, alpha: 0.44)).cropped(to: extent)
            let over = CIFilter.sourceOverCompositing()
            over.inputImage = redTint
            over.backgroundImage = result
            if let tinted = over.outputImage?.cropped(to: extent) {
                let ovBlend = CIFilter.blendWithMask()
                ovBlend.inputImage = tinted
                ovBlend.backgroundImage = result
                ovBlend.maskImage = maskCI.cropped(to: extent)
                if let out = ovBlend.outputImage {
                    result = out.cropped(to: extent)
                }
            }
        }

        return result
    }

    private func buildLocalMaskCIImage(for image: CIImage, params: LocalMaskParams) -> CIImage? {
        let extent = image.extent
        let w = extent.width
        let h = extent.height
        let feather = CGFloat(max(0.08, params.feather))

        switch params.mode {
        case .none:
            return nil

        case .sky:
            // 上方漸層優先遮罩（CI 原點在左下，上方 y = h）
            let grad = CIFilter.linearGradient()
            grad.point0 = CGPoint(x: w * 0.5, y: h * 0.92)
            grad.point1 = CGPoint(x: w * 0.5, y: h * (0.34 - feather * 0.12))
            grad.color0 = CIColor(red: 1, green: 1, blue: 1, alpha: 1)
            grad.color1 = CIColor(red: 0, green: 0, blue: 0, alpha: 1)
            guard let topMask = grad.outputImage?.cropped(to: extent) else { return nil }

            // 結合亮度權重（偏亮區域如天空雲層權重較高，前景暗物權重低）
            let luma = CIFilter.colorControls()
            luma.inputImage = image
            luma.saturation = 0.0
            luma.contrast = 1.45
            luma.brightness = 0.12
            if let lumaImg = luma.outputImage?.cropped(to: extent),
               let mult = CIFilter(name: "CIMultiplyCompositing") {
                mult.setValue(topMask, forKey: kCIInputImageKey)
                mult.setValue(lumaImg, forKey: kCIInputBackgroundImageKey)
                if let combined = mult.outputImage?.cropped(to: extent) {
                    let blur = CIFilter.gaussianBlur()
                    blur.inputImage = combined
                    blur.radius = Float(min(w, h) * 0.015 * feather)
                    return blur.outputImage?.cropped(to: extent) ?? combined
                }
            }
            return topMask

        case .face:
            let request = VNDetectFaceRectanglesRequest()
            let handler = VNImageRequestHandler(ciImage: image, orientation: .up, options: [:])
            try? handler.perform([request])
            let faces = request.results ?? []

            let format = UIGraphicsImageRendererFormat()
            format.scale = 1.0
            format.opaque = true
            let renderSize = CGSize(width: max(64, min(512, w)), height: max(64, min(512, h)))
            let renderer = UIGraphicsImageRenderer(size: renderSize, format: format)
            let maskUI = renderer.image { ctx in
                UIColor.black.setFill()
                ctx.fill(CGRect(origin: .zero, size: renderSize))
                UIColor.white.setFill()
                if faces.isEmpty {
                    // 未偵測到正臉時預設人像中心橢圓
                    let rx = renderSize.width * 0.22
                    let ry = renderSize.height * 0.24
                    let rect = CGRect(x: renderSize.width * 0.5 - rx, y: renderSize.height * 0.36 - ry, width: rx * 2, height: ry * 2)
                    ctx.cgContext.fillEllipse(in: rect)
                } else {
                    for obs in faces {
                        let b = obs.boundingBox
                        // Vision 左下 -> UIKit 左上
                        let rect = CGRect(
                            x: b.origin.x * renderSize.width,
                            y: (1.0 - b.origin.y - b.height) * renderSize.height,
                            width: b.width * renderSize.width,
                            height: b.height * renderSize.height
                        ).insetBy(dx: -b.width * renderSize.width * 0.14, dy: -b.height * renderSize.height * 0.18)
                        ctx.cgContext.fillEllipse(in: rect)
                    }
                }
            }
            guard let cg = maskUI.cgImage else { return nil }
            let scaled = CIImage(cgImage: cg)
                .transformed(by: CGAffineTransform(scaleX: w / renderSize.width, y: h / renderSize.height))
                .cropped(to: extent)
            let blur = CIFilter.gaussianBlur()
            blur.inputImage = scaled
            blur.radius = Float(min(w, h) * 0.04 * feather)
            return blur.outputImage?.cropped(to: extent) ?? scaled

        case .brush:
            let maskUI = renderStrokeMaskUIImage(
                strokes: params.strokes,
                size: CGSize(width: w, height: h),
                featherRadius: max(4, min(w, h) * 0.018 * feather)
            )
            guard let cg = maskUI.cgImage else { return nil }
            return CIImage(cgImage: cg).cropped(to: extent)

        case .radial:
            let cx = params.centerX * w
            let cy = (1.0 - params.centerY) * h // UIKit 左上 -> CI 左下
            let r = max(24, params.radius * min(w, h))
            let rad = CIFilter.radialGradient()
            rad.center = CGPoint(x: cx, y: cy)
            rad.radius0 = Float(r * max(0.1, 1.0 - feather * 0.8))
            rad.radius1 = Float(r * (1.0 + feather * 0.35))
            rad.color0 = CIColor(red: 1, green: 1, blue: 1, alpha: 1)
            rad.color1 = CIColor(red: 0, green: 0, blue: 0, alpha: 1)
            return rad.outputImage?.cropped(to: extent)

        case .linear:
            let splitY = (1.0 - params.linearSplit) * h
            let band = max(20, h * (0.12 + feather * 0.36))
            let grad = CIFilter.linearGradient()
            grad.point0 = CGPoint(x: w * 0.5, y: splitY + band * 0.5)
            grad.point1 = CGPoint(x: w * 0.5, y: splitY - band * 0.5)
            grad.color0 = CIColor(red: 1, green: 1, blue: 1, alpha: 1)
            grad.color1 = CIColor(red: 0, green: 0, blue: 0, alpha: 1)
            return grad.outputImage?.cropped(to: extent)
        }
    }

    // MARK: - 5. 實用 AI：一鍵去背與換背景（Apple Vision 前景實例分離 ＋ iOS 16 備援）

    func applyBackgroundReplacement(
        to input: CIImage,
        params: BackgroundRemovalParams,
        customBackground: UIImage?
    ) -> CIImage {
        let extent = input.extent
        guard var subjectMask = generateForegroundMask(for: input) else {
            return input
        }

        // 邊緣羽化讓髮絲與商品邊緣自然過渡
        if params.feather > 0.02 {
            let blur = CIFilter.gaussianBlur()
            blur.inputImage = subjectMask
            blur.radius = Float(max(0.5, min(extent.width, extent.height) * 0.004 * params.feather))
            if let soft = blur.outputImage {
                subjectMask = soft.cropped(to: extent)
            }
        }

        // 套用使用者放大手繪精修筆刷（依筆畫先後順序精準保留主體或擦除背景）
        if !params.refineStrokes.isEmpty {
            let whiteCI = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: 1)).cropped(to: extent)
            let blackCI = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 1)).cropped(to: extent)
            let minDim = min(extent.width, extent.height)
            for stroke in params.refineStrokes {
                let featherR = max(1.5, stroke.radius * minDim * 0.35)
                let strokeMaskUI = renderStrokeMaskUIImage(
                    strokes: [stroke],
                    size: CGSize(width: extent.width, height: extent.height),
                    featherRadius: featherR
                )
                if let sCG = strokeMaskUI.cgImage {
                    let sBlend = CIFilter.blendWithMask()
                    sBlend.inputImage = stroke.isKeep ? whiteCI : blackCI
                    sBlend.backgroundImage = subjectMask
                    sBlend.maskImage = CIImage(cgImage: sCG).cropped(to: extent)
                    if let updated = sBlend.outputImage {
                        subjectMask = updated.cropped(to: extent)
                    }
                }
            }
        }

        // 紅區遮罩檢視模式（半透明紅色標示被去除背景，方便放大 6x 檢查髮絲與誤擦邊緣）
        if params.showMaskOverlay {
            let redTint = CIImage(color: CIColor(red: 1.0, green: 0.18, blue: 0.38, alpha: 0.54)).cropped(to: extent)
            let over = CIFilter.sourceOverCompositing()
            over.inputImage = redTint
            over.backgroundImage = input
            let bgRed = over.outputImage?.cropped(to: extent) ?? input

            let ovBlend = CIFilter.blendWithMask()
            ovBlend.inputImage = input
            ovBlend.backgroundImage = bgRed
            ovBlend.maskImage = subjectMask
            return ovBlend.outputImage?.cropped(to: extent) ?? input
        }

        // 建立透明背景（透明 PNG 模式）或指定替換背景
        let bgCI: CIImage
        switch params.mode {
        case .transparent:
            bgCI = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: extent)
        case .white:
            bgCI = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: 1)).cropped(to: extent)
        case .idBlue:
            bgCI = makeGradientCI(
                extent: extent,
                topColor: CIColor(red: 0.29, green: 0.56, blue: 0.85, alpha: 1),
                bottomColor: CIColor(red: 0.17, green: 0.42, blue: 0.69, alpha: 1)
            )
        case .idRed:
            bgCI = makeGradientCI(
                extent: extent,
                topColor: CIColor(red: 0.85, green: 0.22, blue: 0.23, alpha: 1),
                bottomColor: CIColor(red: 0.66, green: 0.11, blue: 0.13, alpha: 1)
            )
        case .studioGray:
            bgCI = makeGradientCI(
                extent: extent,
                topColor: CIColor(red: 0.88, green: 0.89, blue: 0.91, alpha: 1),
                bottomColor: CIColor(red: 0.62, green: 0.65, blue: 0.70, alpha: 1)
            )
        case .gradientPink:
            bgCI = makeGradientCI(
                extent: extent,
                topColor: CIColor(red: 1.0, green: 0.84, blue: 0.91, alpha: 1),
                bottomColor: CIColor(red: 0.85, green: 0.89, blue: 1.0, alpha: 1)
            )
        case .bokeh:
            let blur = CIFilter.gaussianBlur()
            blur.inputImage = input.clampedToExtent()
            blur.radius = Float(max(6, min(extent.width, extent.height) * (0.015 + params.bokehStrength * 0.032)))
            bgCI = (blur.outputImage ?? input).cropped(to: extent)
        case .customImage:
            if let custom = customBackground, let cg = normalizeOrientation(custom)?.cgImage {
                let rawBg = CIImage(cgImage: cg)
                let scale = max(extent.width / max(1, rawBg.extent.width), extent.height / max(1, rawBg.extent.height))
                let scaled = rawBg.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                let dx = (scaled.extent.width - extent.width) * 0.5
                let dy = (scaled.extent.height - extent.height) * 0.5
                bgCI = scaled
                    .transformed(by: CGAffineTransform(translationX: -dx, y: -dy))
                    .cropped(to: extent)
            } else {
                bgCI = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: 1)).cropped(to: extent)
            }
        }

        let blend = CIFilter.blendWithMask()
        blend.inputImage = input
        blend.backgroundImage = bgCI
        blend.maskImage = subjectMask
        return blend.outputImage?.cropped(to: extent) ?? input
    }

    private func generateForegroundMask(for input: CIImage) -> CIImage? {
        let extent = input.extent
        let handler = VNImageRequestHandler(ciImage: input, orientation: .up, options: [:])

        // iOS 17+：使用 Apple 原生 VNGenerateForegroundInstanceMaskRequest（支援人像、商品、寵物與任意主體！）
        if #available(iOS 17.0, *) {
            let fgRequest = VNGenerateForegroundInstanceMaskRequest()
            do {
                try handler.perform([fgRequest])
                if let result = fgRequest.results?.first, !result.allInstances.isEmpty {
                    let maskBuffer = try result.generateScaledMaskForImage(
                        forInstances: result.allInstances,
                        from: handler
                    )
                    let maskCI = CIImage(cvPixelBuffer: maskBuffer)
                    let sx = extent.width / max(1, maskCI.extent.width)
                    let sy = extent.height / max(1, maskCI.extent.height)
                    return maskCI
                        .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
                        .cropped(to: extent)
                }
            } catch {
                // 失敗時自動降級至人像分割
            }
        }

        // iOS 16 備援：使用 VNGeneratePersonSegmentationRequest（高精準人像去背）
        let personReq = VNGeneratePersonSegmentationRequest()
        personReq.qualityLevel = .accurate
        personReq.outputPixelFormat = kCVPixelFormatType_OneComponent8
        do {
            try handler.perform([personReq])
            if let maskBuffer = personReq.results?.first?.pixelBuffer {
                let maskCI = CIImage(cvPixelBuffer: maskBuffer)
                let sx = extent.width / max(1, maskCI.extent.width)
                let sy = extent.height / max(1, maskCI.extent.height)
                return maskCI
                    .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
                    .cropped(to: extent)
            }
        } catch {
            // 忽略
        }

        return nil
    }

    private func makeGradientCI(extent: CGRect, topColor: CIColor, bottomColor: CIColor) -> CIImage {
        let grad = CIFilter.linearGradient()
        grad.point0 = CGPoint(x: extent.midX, y: extent.maxY)
        grad.point1 = CGPoint(x: extent.midX, y: extent.minY)
        grad.color0 = topColor
        grad.color1 = bottomColor
        return (grad.outputImage ?? CIImage(color: topColor)).cropped(to: extent)
    }

    // MARK: - 6. 實用 AI：AI 擴圖（生成式邊緣紋理延伸）

    func applyOutpaint(to image: UIImage, preset: OutpaintPreset) -> UIImage {
        guard preset != .none, let srcCG = image.cgImage else { return image }

        let w = CGFloat(srcCG.width)
        let h = CGFloat(srcCG.height)
        let targetDims = computeOutpaintSize(width: w, height: h, preset: preset)
        guard let dims = targetDims else { return image }

        let maxOut: CGFloat = 2800
        let cap = min(1.0, maxOut / max(dims.width, dims.height))
        let outW = max(16, Int((dims.width * cap).rounded()))
        let outH = max(16, Int((dims.height * cap).rounded()))
        let innerW = max(8, Int((w * cap).rounded()))
        let innerH = max(8, Int((h * cap).rounded()))
        let ox = (outW - innerW) / 2
        let oy = (outH - innerH) / 2

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var srcPx = [UInt8](repeating: 0, count: innerW * innerH * 4)
        let innerScaledCG: CGImage? = srcPx.withUnsafeMutableBytes { buf in
            guard let ptr = buf.baseAddress,
                  let iCtx = CGContext(
                    data: ptr,
                    width: innerW,
                    height: innerH,
                    bitsPerComponent: 8,
                    bytesPerRow: innerW * 4,
                    space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else { return nil }
            iCtx.interpolationQuality = .high
            iCtx.draw(srcCG, in: CGRect(x: 0, y: 0, width: innerW, height: innerH))
            return iCtx.makeImage()
        }
        guard let innerScaledCG = innerScaledCG else { return image }

        // 建立柔和低頻氛圍層
        let innerCI = CIImage(cgImage: srcCG)
        let sx = CGFloat(outW) * 1.14 / max(1, innerCI.extent.width)
        let sy = CGFloat(outH) * 1.14 / max(1, innerCI.extent.height)
        let stretched = innerCI
            .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
            .transformed(by: CGAffineTransform(translationX: -CGFloat(outW) * 0.07, y: -CGFloat(outH) * 0.07))
            .clampedToExtent()
        let blur = CIFilter.gaussianBlur()
        blur.inputImage = stretched
        blur.radius = Float(max(12, CGFloat(min(outW, outH)) * 0.03))
        let softRect = CGRect(x: 0, y: 0, width: outW, height: outH)
        guard let softCG = ciContext.createCGImage((blur.outputImage ?? stretched).cropped(to: softRect), from: softRect) else {
            return image
        }

        var softPx = [UInt8](repeating: 0, count: outW * outH * 4)
        let softDrawOK: Bool = softPx.withUnsafeMutableBytes { buf in
            guard let ptr = buf.baseAddress,
                  let sCtx = CGContext(
                    data: ptr,
                    width: outW,
                    height: outH,
                    bitsPerComponent: 8,
                    bytesPerRow: outW * 4,
                    space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else { return false }
            sCtx.draw(softCG, in: softRect)
            return true
        }
        guard softDrawOK else { return image }

        // 結構感知鏡像延拓 ＋ 低頻氛圍融合 ＋ 自然顆粒
        var outPx = [UInt8](repeating: 255, count: outW * outH * 4)
        let maxPad = max(16.0, Double(max(ox, oy)))

        func mirrorCoord(_ v: Int, _ limit: Int) -> Int {
            var m = v
            while m < 0 || m >= limit {
                if m < 0 { m = -m }
                if m >= limit { m = 2 * limit - 1 - m }
            }
            return max(0, min(limit - 1, m))
        }

        for y in 0..<outH {
            let iy = y - oy
            let distY = iy < 0 ? -iy : (iy >= innerH ? iy - (innerH - 1) : 0)
            let clampY = max(0, min(innerH - 1, iy))

            for x in 0..<outW {
                let ix = x - ox
                let distX = ix < 0 ? -ix : (ix >= innerW ? ix - (innerW - 1) : 0)
                let oIdx = (y * outW + x) * 4

                if distX == 0 && distY == 0 {
                    let sIdx = (iy * innerW + ix) * 4
                    outPx[oIdx] = srcPx[sIdx]
                    outPx[oIdx + 1] = srcPx[sIdx + 1]
                    outPx[oIdx + 2] = srcPx[sIdx + 2]
                    outPx[oIdx + 3] = 255
                    continue
                }

                let clampX = max(0, min(innerW - 1, ix))
                let edgeIdx = (clampY * innerW + clampX) * 4
                let dist = hypot(Double(distX), Double(distY))
                let wave = sin(Double(x) * 0.045 + Double(y) * 0.035) * min(8.0, dist * 0.12)
                let mx = mirrorCoord(Int((Double(ix) + (distX > 0 ? wave * 0.6 : wave)).rounded()), innerW)
                let my = mirrorCoord(Int((Double(iy) + (distY > 0 ? wave * 0.6 : wave)).rounded()), innerH)
                let mirIdx = (my * innerW + mx) * 4

                let t = min(1.0, dist / (maxPad * 0.92))
                let smoothT = t * t * (3.0 - 2.0 * t)
                let edgeW = (1.0 - smoothT) * 0.42
                let mirW = (1.0 - smoothT * 0.65) * 0.46
                let softW = 1.0 - edgeW - mirW

                let hash = sin(Double(x) * 12.9898 + Double(y) * 78.233) * 43758.5453
                let grain = ((hash - floor(hash)) - 0.5) * 7.0 * smoothT

                let r = Double(srcPx[edgeIdx]) * edgeW + Double(srcPx[mirIdx]) * mirW + Double(softPx[oIdx]) * softW + grain
                let g = Double(srcPx[edgeIdx + 1]) * edgeW + Double(srcPx[mirIdx + 1]) * mirW + Double(softPx[oIdx + 1]) * softW + grain
                let b = Double(srcPx[edgeIdx + 2]) * edgeW + Double(srcPx[mirIdx + 2]) * mirW + Double(softPx[oIdx + 2]) * softW + grain

                outPx[oIdx] = UInt8(max(0, min(255, Int(r.rounded()))))
                outPx[oIdx + 1] = UInt8(max(0, min(255, Int(g.rounded()))))
                outPx[oIdx + 2] = UInt8(max(0, min(255, Int(b.rounded()))))
                outPx[oIdx + 3] = 255
            }
        }

        let rawOutCG: CGImage? = outPx.withUnsafeMutableBytes { buf in
            guard let ptr = buf.baseAddress,
                  let oCtx = CGContext(
                    data: ptr,
                    width: outW,
                    height: outH,
                    bitsPerComponent: 8,
                    bytesPerRow: outW * 4,
                    space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else { return nil }
            return oCtx.makeImage()
        }
        guard let rawOutCG = rawOutCG else { return image }

        // 對外擴區域柔和混合，再以羽化遮罩將清晰原圖貼回中央消除任何接縫
        let rawOutCI = CIImage(cgImage: rawOutCG)
        let extBlur = CIFilter.gaussianBlur()
        extBlur.inputImage = rawOutCI.clampedToExtent()
        extBlur.radius = Float(max(3, CGFloat(min(outW, outH)) * 0.008))
        let softExt = (extBlur.outputImage ?? rawOutCI).cropped(to: softRect)

        let mixExt = CIFilter.dissolveTransition()
        mixExt.inputImage = rawOutCI
        mixExt.targetImage = softExt
        mixExt.time = 0.52
        let bgMerged = mixExt.outputImage?.cropped(to: softRect) ?? rawOutCI

        // 建立原圖中央羽化遮罩
        let feather = max(4, CGFloat(min(innerW, innerH)) * 0.015)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let maskUI = UIGraphicsImageRenderer(size: CGSize(width: outW, height: outH), format: format).image { ctx in
            UIColor.black.setFill()
            ctx.fill(softRect)
            UIColor.white.setFill()
            let innerRect = CGRect(
                x: CGFloat(ox) + feather,
                y: CGFloat(oy) + feather,
                width: max(2, CGFloat(innerW) - feather * 2),
                height: max(2, CGFloat(innerH) - feather * 2)
            )
            ctx.fill(innerRect)
        }

        guard let maskCG = maskUI.cgImage else {
            return UIImage(cgImage: rawOutCG, scale: 1.0, orientation: .up)
        }

        let maskBlur = CIFilter.gaussianBlur()
        maskBlur.inputImage = CIImage(cgImage: maskCG)
        maskBlur.radius = Float(feather)
        let featheredMask = (maskBlur.outputImage ?? CIImage(cgImage: maskCG)).cropped(to: softRect)

        let placedInner = CIImage(cgImage: innerScaledCG)
            .transformed(by: CGAffineTransform(translationX: CGFloat(ox), y: CGFloat(oy)))

        let finalBlend = CIFilter.blendWithMask()
        finalBlend.inputImage = placedInner
        finalBlend.backgroundImage = bgMerged
        finalBlend.maskImage = featheredMask

        guard let finalCI = finalBlend.outputImage?.cropped(to: softRect),
              let finalCG = ciContext.createCGImage(finalCI, from: softRect) else {
            return UIImage(cgImage: rawOutCG, scale: 1.0, orientation: .up)
        }
        return UIImage(cgImage: finalCG, scale: 1.0, orientation: .up)
    }

    private func computeOutpaintSize(width: CGFloat, height: CGFloat, preset: OutpaintPreset) -> CGSize? {
        switch preset {
        case .none: return nil
        case .expand120: return CGSize(width: width * 1.2, height: height * 1.2)
        case .expand135: return CGSize(width: width * 1.35, height: height * 1.35)
        case .expand150: return CGSize(width: width * 1.5, height: height * 1.5)
        case .to1x1: return expandToRatio(width: width, height: height, target: 1.0)
        case .to3x4: return expandToRatio(width: width, height: height, target: 3.0 / 4.0)
        case .to4x5: return expandToRatio(width: width, height: height, target: 4.0 / 5.0)
        case .to9x16: return expandToRatio(width: width, height: height, target: 9.0 / 16.0)
        case .to16x9: return expandToRatio(width: width, height: height, target: 16.0 / 9.0)
        }
    }

    private func expandToRatio(width: CGFloat, height: CGFloat, target: CGFloat) -> CGSize {
        let cur = width / max(1, height)
        if abs(cur - target) < 0.01 {
            return CGSize(width: width * 1.18, height: height * 1.18)
        } else if cur < target {
            return CGSize(width: height * target, height: height)
        } else {
            return CGSize(width: width, height: width / target)
        }
    }

    // MARK: - 輔助函式

    private func renderStrokeMaskUIImage(
        strokes: [EditorBrushStroke],
        size: CGSize,
        featherRadius: CGFloat
    ) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let rawMask = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.black.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let cg = ctx.cgContext
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            UIColor.white.setStroke()
            UIColor.white.setFill()

            let minDim = min(size.width, size.height)
            for stroke in strokes {
                guard !stroke.points.isEmpty else { continue }
                let rad = max(3, stroke.radius * minDim)
                cg.setLineWidth(rad * 2)
                if stroke.points.count == 1 {
                    let p = CGPoint(x: stroke.points[0].x * size.width, y: stroke.points[0].y * size.height)
                    cg.fillEllipse(in: CGRect(x: p.x - rad, y: p.y - rad, width: rad * 2, height: rad * 2))
                } else {
                    cg.beginPath()
                    cg.move(to: CGPoint(x: stroke.points[0].x * size.width, y: stroke.points[0].y * size.height))
                    for pt in stroke.points.dropFirst() {
                        cg.addLine(to: CGPoint(x: pt.x * size.width, y: pt.y * size.height))
                    }
                    cg.strokePath()
                }
            }
        }

        if featherRadius <= 0.5 { return rawMask }
        guard let cg = rawMask.cgImage else { return rawMask }
        let ci = CIImage(cgImage: cg)
        let blur = CIFilter.gaussianBlur()
        blur.inputImage = ci
        blur.radius = Float(featherRadius)
        let rect = CGRect(origin: .zero, size: size)
        if let out = blur.outputImage?.cropped(to: rect),
           let outCG = ciContext.createCGImage(out, from: rect) {
            return UIImage(cgImage: outCG, scale: 1.0, orientation: .up)
        }
        return rawMask
    }

    private func normalizeOrigin(_ ci: CIImage) -> CIImage {
        let e = ci.extent
        if abs(e.origin.x) < 0.01 && abs(e.origin.y) < 0.01 { return ci }
        return ci.transformed(by: CGAffineTransform(translationX: -e.origin.x, y: -e.origin.y))
    }

    func normalizeOrientation(_ image: UIImage) -> UIImage? {
        if image.imageOrientation == .up, image.cgImage != nil {
            return image
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        let size = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private func downscaleUIImage(_ image: UIImage, maxEdge: CGFloat) -> UIImage {
        let w = image.size.width * image.scale
        let h = image.size.height * image.scale
        let scale = min(1.0, maxEdge / max(1, max(w, h)))
        if scale >= 0.999 { return image }
        let newSize = CGSize(width: max(1, (w * scale).rounded()), height: max(1, (h * scale).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        return UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
