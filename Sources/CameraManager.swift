import AVFoundation
import CoreImage
import Photos
import SwiftUI
import UIKit
import Vision

/// 倒數自拍秒數
enum TimerMode: Int, CaseIterable, Identifiable {
    case off = 0
    case s3 = 3
    case s10 = 10

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .off: return "關"
        case .s3: return "3s"
        case .s10: return "10s"
        }
    }

    var next: TimerMode {
        switch self {
        case .off: return .s3
        case .s3: return .s10
        case .s10: return .off
        }
    }
}

/// 前鏡頭螢幕柔光環補光模式
enum ScreenFlashMode: String, CaseIterable, Identifiable {
    case off = "關"
    case softPink = "粉嫩柔光"
    case coolWhite = "冷白補光"

    var id: String { rawValue }

    var next: ScreenFlashMode {
        switch self {
        case .off: return .softPink
        case .softPink: return .coolWhite
        case .coolWhite: return .off
        }
    }

    var glowColor: Color {
        switch self {
        case .off: return .clear
        case .softPink: return Color(red: 1.0, green: 0.86, blue: 0.92)
        case .coolWhite: return Color(red: 0.93, green: 0.97, blue: 1.0)
        }
    }
}

/// 原生 AVFoundation 相機控制器（v2.0）：
/// - 1200 萬畫素全解析靜態拍照 + 畫幅裁切（3:4 / 1:1 / 9:16）
/// - 即時 GPU 林襄／G7x2 濾鏡 + 分層人像美肌預覽
/// - Vision 即時人臉偵測與自動人像優先對焦測光
/// - 前鏡頭螢幕柔光環補光（冷白 / 粉嫩）+ 倒數自拍（3s / 10s）
/// - 硬體曝光補償 EV 滑桿 + 復古 CCD 日期戳記
/// - 可選「拍後自動 Real-ESRGAN 超清強化」與直接存進系統相簿
final class CameraManager: NSObject, ObservableObject {
    @Published var previewImage: CGImage?
    @Published var lastSavedThumbnail: UIImage?
    @Published var lastCapturedImage: UIImage?

    @Published var isFlashOn: Bool = false
    @Published var screenFlashMode: ScreenFlashMode = .softPink
    @Published var isScreenFlashing: Bool = false

    @Published var isFrontCamera: Bool = false
    @Published var zoomFactor: CGFloat = 1.0
    @Published var maxZoomFactor: CGFloat = 5.0
    @Published var exposureBias: Float = 0.0
    @Published var minExposureBias: Float = -2.0
    @Published var maxExposureBias: Float = 2.0

    @Published var aspectRatio: AspectRatioMode = .ratio3x4
    @Published var timerMode: TimerMode = .off
    @Published var countdownRemaining: Int = 0
    @Published var isFaceTrackingEnabled: Bool = true
    @Published var detectedFaceBoxes: [CGRect] = [] // Normalized top-left coordinates (0..1)
    @Published var isDateStampEnabled: Bool = false
    @Published var autoAIEnhanceAfterCapture: Bool = false

    @Published var statusMessage: String?
    @Published var isCapturing: Bool = false
    @Published var aiProcessingText: String?
    @Published var permissionDenied: Bool = false

    @Published var selectedPreset: FilterPreset = .linxiangFull {
        didSet {
            selectedCustomPresetID = nil
            selectedScenePreset = nil
            filterParams = selectedPreset.defaultParams
            syncFilterState()
        }
    }
    @Published var selectedScenePreset: ScenePreset?
    @Published var selectedCustomPresetID: UUID?
    @Published var filterParams: FilterParams = FilterPreset.linxiangFull.defaultParams
    @Published var isComparingOriginal: Bool = false

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.g7x2lab.flashcam.session")
    private let videoOutputQueue = DispatchQueue(label: "com.g7x2lab.flashcam.video", qos: .userInteractive)
    private let faceQueue = DispatchQueue(label: "com.g7x2lab.flashcam.face", qos: .utility)

    private var currentDevice: AVCaptureDevice?
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var isConfigured = false

    private var countdownTask: Task<Void, Never>?
    private var savedScreenBrightness: CGFloat = 0.6

    // 執行緒安全快照
    private let stateLock = NSLock()
    private var lockedParams: FilterParams = FilterPreset.linxiangFull.defaultParams
    private var lockedBypass: Bool = false
    private var lockedAspect: AspectRatioMode = .ratio3x4
    private var lockedDateStamp: Bool = false
    private var lockedAutoAI: Bool = false
    private var lockedFaceTracking: Bool = true

    // 人臉偵測節流控制
    private var lastFaceDetectTime: CFTimeInterval = 0
    private var lastManualFocusTime: CFTimeInterval = 0
    private var isFaceRequestRunning = false

    func applyCustomPreset(_ preset: CustomFilterPreset) {
        selectedCustomPresetID = preset.id
        selectedScenePreset = nil
        filterParams = preset.params
        syncFilterState()
        showToast("已套用配方：\(preset.name)")
    }

    func applyScenePreset(_ scene: ScenePreset) {
        selectedScenePreset = scene
        selectedCustomPresetID = nil
        filterParams = scene.params
        if scene.enableDateStamp {
            isDateStampEnabled = true
        }
        syncFilterState()
        showToast("已套用一鍵場景：\(scene.icon) \(scene.rawValue)")
    }

    func syncFilterState() {
        stateLock.lock()
        lockedParams = filterParams
        lockedBypass = isComparingOriginal
        lockedAspect = aspectRatio
        lockedDateStamp = isDateStampEnabled
        lockedAutoAI = autoAIEnhanceAfterCapture
        lockedFaceTracking = isFaceTrackingEnabled
        stateLock.unlock()
    }

    func start() {
        syncFilterState()
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndStartSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.configureAndStartSession()
                    } else {
                        self?.permissionDenied = true
                    }
                }
            }
        default:
            DispatchQueue.main.async {
                self.permissionDenied = true
            }
        }
    }

    func stop() {
        cancelCountdown()
        sessionQueue.async { [weak self] in
            guard let self = self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    private func configureAndStartSession() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if !self.isConfigured {
                self.setupSession()
                self.isConfigured = true
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    private func setupSession() {
        session.beginConfiguration()
        session.sessionPreset = .photo

        let position: AVCaptureDevice.Position = isFrontCamera ? .front : .back
        guard let device = bestCameraDevice(for: position),
              let input = try? AVCaptureDeviceInput(device: device) else {
            session.commitConfiguration()
            return
        }

        if session.canAddInput(input) {
            session.addInput(input)
            currentDevice = device
            updateDeviceLimits(device)
        }

        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
        }

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        videoOutput.setSampleBufferDelegate(self, queue: videoOutputQueue)
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }

        updateVideoConnectionOrientation()
        session.commitConfiguration()
    }

    private func updateDeviceLimits(_ device: AVCaptureDevice) {
        DispatchQueue.main.async {
            self.maxZoomFactor = min(device.activeFormat.videoMaxZoomFactor, 6.0)
            self.zoomFactor = 1.0
            self.minExposureBias = max(-2.0, device.minExposureTargetBias)
            self.maxExposureBias = min(2.0, device.maxExposureTargetBias)
            self.exposureBias = 0.0
        }
    }

    private func bestCameraDevice(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
    }

    private func updateVideoConnectionOrientation() {
        if let conn = videoOutput.connection(with: .video) {
            if conn.isVideoOrientationSupported {
                conn.videoOrientation = .portrait
            }
            if conn.isVideoMirroringSupported {
                conn.isVideoMirrored = isFrontCamera
            }
        }
        if let photoConn = photoOutput.connection(with: .video) {
            if photoConn.isVideoOrientationSupported {
                photoConn.videoOrientation = .portrait
            }
            if photoConn.isVideoMirroringSupported {
                photoConn.isVideoMirrored = isFrontCamera
            }
        }
    }

    /// 切換前後鏡頭
    func switchCamera() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            self.session.beginConfiguration()

            for input in self.session.inputs {
                self.session.removeInput(input)
            }

            let nextFront = !self.isFrontCamera
            let nextPos: AVCaptureDevice.Position = nextFront ? .front : .back

            if let device = self.bestCameraDevice(for: nextPos),
               let newInput = try? AVCaptureDeviceInput(device: device),
               self.session.canAddInput(newInput) {
                self.session.addInput(newInput)
                self.currentDevice = device
                DispatchQueue.main.async {
                    self.isFrontCamera = nextFront
                    self.detectedFaceBoxes = []
                }
                self.updateDeviceLimits(device)
            }

            self.updateVideoConnectionOrientation()
            self.session.commitConfiguration()
        }
    }

    /// 切換閃光燈（後鏡頭控制硬體閃燈；前鏡頭循環切換螢幕柔光補光色溫）
    func toggleFlash() {
        if isFrontCamera {
            screenFlashMode = screenFlashMode.next
            showToast("自拍螢幕補光：\(screenFlashMode.rawValue)")
        } else {
            isFlashOn.toggle()
            showToast(isFlashOn ? "硬體閃光燈：開" : "硬體閃光燈：關")
        }
    }

    func cycleTimer() {
        timerMode = timerMode.next
        showToast("倒數自拍：\(timerMode.label)")
    }

    func cycleAspectRatio() {
        aspectRatio = aspectRatio.next
        syncFilterState()
        showToast("畫幅比例：\(aspectRatio.rawValue)")
    }

    /// 原生硬體變焦
    func setZoom(_ factor: CGFloat) {
        let clamped = max(1.0, min(factor, maxZoomFactor))
        DispatchQueue.main.async {
            self.zoomFactor = clamped
        }
        sessionQueue.async { [weak self] in
            guard let device = self?.currentDevice else { return }
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = clamped
                device.unlockForConfiguration()
            } catch {
                // 略過鎖定錯誤
            }
        }
    }

    /// 原生硬體曝光補償 EV
    func setExposureBias(_ bias: Float) {
        let clamped = max(minExposureBias, min(bias, maxExposureBias))
        DispatchQueue.main.async {
            self.exposureBias = clamped
        }
        sessionQueue.async { [weak self] in
            guard let device = self?.currentDevice else { return }
            do {
                try device.lockForConfiguration()
                device.setExposureTargetBias(clamped, completionHandler: nil)
                device.unlockForConfiguration()
            } catch {
                // 略過鎖定錯誤
            }
        }
    }

    /// 原生硬體點擊對焦與測光（手動對焦後 5 秒內優先保留使用者選點）
    func focus(at normalizedPoint: CGPoint, isManual: Bool = true) {
        if isManual {
            lastManualFocusTime = CACurrentMediaTime()
        }
        sessionQueue.async { [weak self] in
            guard let device = self?.currentDevice else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = normalizedPoint
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = normalizedPoint
                    device.exposureMode = .autoExpose
                }
                device.unlockForConfiguration()
            } catch {
                // 略過鎖定錯誤
            }
        }
    }

    /// 觸發快門（支援倒數自拍與前鏡頭螢幕柔光補光環）
    func triggerCapture(onShutterFire: @escaping () -> Void) {
        guard !isCapturing else { return }

        if countdownRemaining > 0 {
            cancelCountdown()
            return
        }

        if timerMode == .off {
            fireCaptureWithOptionalScreenFlash(onShutterFire: onShutterFire)
        } else {
            let seconds = timerMode.rawValue
            countdownRemaining = seconds
            countdownTask = Task { @MainActor [weak self] in
                guard let self = self else { return }
                for remaining in stride(from: seconds, through: 1, by: -1) {
                    if Task.isCancelled { return }
                    self.countdownRemaining = remaining
                    let tick = UIImpactFeedbackGenerator(style: .light)
                    tick.impactOccurred()
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                }
                if Task.isCancelled { return }
                self.countdownRemaining = 0
                self.fireCaptureWithOptionalScreenFlash(onShutterFire: onShutterFire)
            }
        }
    }

    func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        DispatchQueue.main.async {
            self.countdownRemaining = 0
        }
    }

    private func fireCaptureWithOptionalScreenFlash(onShutterFire: @escaping () -> Void) {
        if isFrontCamera && screenFlashMode != .off {
            savedScreenBrightness = UIScreen.main.brightness
            UIScreen.main.brightness = 1.0
            isScreenFlashing = true
            // 留 0.28 秒讓螢幕柔光把臉照亮並穩定自動測光
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { [weak self] in
                onShutterFire()
                self?.capturePhoto()
            }
        } else {
            onShutterFire()
            capturePhoto()
        }
    }

    /// 按下快門：拍攝完整 1200 萬畫素靜態照片並套用濾鏡直接存進相簿
    func capturePhoto() {
        guard !isCapturing else { return }
        syncFilterState()
        DispatchQueue.main.async {
            self.isCapturing = true
        }

        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            self.updateVideoConnectionOrientation()

            let settings = AVCapturePhotoSettings()
            if !self.isFrontCamera, let device = self.currentDevice, device.hasFlash {
                settings.flashMode = self.isFlashOn ? .on : .off
            }

            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    /// 供「修圖／AI 修復工作坊」或相機存進系統相簿（支援透明 PNG 去背匯出）
    func saveUIImageToPhotoLibrary(
        _ image: UIImage,
        asPNG: Bool = false,
        toastPrefix: String = "已存進相簿"
    ) {
        let data: Data?
        if asPNG {
            data = FilterEngine.shared.renderPNGData(from: image)
        } else {
            data = FilterEngine.shared.renderJPEGData(from: image, quality: 0.96)
        }
        guard let imageData = data else {
            showToast("圖片編碼失敗")
            return
        }
        let w = Int(image.size.width * image.scale)
        let h = Int(image.size.height * image.scale)
        saveImageDataToPhotoLibrary(
            imageData,
            width: w,
            height: h,
            previewUIImage: image,
            toastPrefix: toastPrefix
        )
    }

    private func saveImageDataToPhotoLibrary(
        _ imageData: Data,
        width: Int,
        height: Int,
        previewUIImage: UIImage? = nil,
        toastPrefix: String = "已存進相簿"
    ) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async {
                    self?.isCapturing = false
                    self?.aiProcessingText = nil
                    self?.showToast("請到設定允許相簿權限才能自動存圖")
                }
                return
            }

            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: imageData, options: nil)
            }) { [weak self] success, error in
                DispatchQueue.main.async {
                    self?.isCapturing = false
                    self?.aiProcessingText = nil
                    if success {
                        if let img = previewUIImage ?? UIImage(data: imageData) {
                            self?.lastSavedThumbnail = img
                            self?.lastCapturedImage = img
                        }
                        self?.showToast("\(toastPrefix)（\(width)×\(height)）")
                    } else {
                        self?.showToast("儲存失敗：\(error?.localizedDescription ?? "未知錯誤")")
                    }
                }
            }
        }
    }

    func showToast(_ message: String) {
        DispatchQueue.main.async {
            self.statusMessage = message
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
                if self?.statusMessage == message {
                    self?.statusMessage = nil
                }
            }
        }
    }
}

// MARK: - 即時預覽 Frame 濾鏡渲染 + Vision 人臉偵測優先對焦
extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        stateLock.lock()
        let params = lockedParams
        let bypass = lockedBypass
        let aspect = lockedAspect
        let faceEnabled = lockedFaceTracking
        stateLock.unlock()

        let rawCI = CIImage(cvPixelBuffer: pixelBuffer)
        let croppedCI = FilterEngine.shared.crop(rawCI, to: aspect)
        let filteredCI = FilterEngine.shared.apply(to: croppedCI, params: params, bypass: bypass, isHighRes: false)
        guard let cgImg = FilterEngine.shared.renderCGImage(from: filteredCI) else { return }

        DispatchQueue.main.async {
            self.previewImage = cgImg
        }

        // Vision 人臉偵測（每 0.35 秒執行一次，確保預覽維持流暢 30fps）
        if faceEnabled {
            let now = CACurrentMediaTime()
            if !isFaceRequestRunning && (now - lastFaceDetectTime) > 0.35 {
                lastFaceDetectTime = now
                isFaceRequestRunning = true
                runFaceDetection(on: croppedCI)
            }
        } else if !detectedFaceBoxes.isEmpty {
            DispatchQueue.main.async {
                self.detectedFaceBoxes = []
            }
        }
    }

    private func runFaceDetection(on ciImage: CIImage) {
        faceQueue.async { [weak self] in
            guard let self = self else { return }
            defer { self.isFaceRequestRunning = false }

            let request = VNDetectFaceRectanglesRequest()
            let handler = VNImageRequestHandler(ciImage: ciImage, orientation: .up, options: [:])
            do {
                try handler.perform([request])
                let results = (request.results ?? [])
                // Vision boundingBox 原點在左下 -> 轉為 SwiftUI 左上基準 (0..1)
                let boxes = results.map { obs -> CGRect in
                    let b = obs.boundingBox
                    return CGRect(x: b.origin.x, y: 1.0 - b.origin.y - b.height, width: b.width, height: b.height)
                }

                DispatchQueue.main.async {
                    self.detectedFaceBoxes = boxes
                }

                // 若偵測到人臉且使用者 5 秒內沒有手動點對焦，自動將測光／對焦點微調至最大人臉中心
                if let primary = boxes.max(by: { $0.width * $0.height < $1.width * $1.height }),
                   (CACurrentMediaTime() - self.lastManualFocusTime) > 5.0 {
                    let center = CGPoint(x: primary.midX, y: primary.midY)
                    self.focus(at: center, isManual: false)
                }
            } catch {
                // 忽略單幀偵測失敗
            }
        }
    }
}

// MARK: - 1200 萬畫素靜態高畫質照片處理、可選 Real-ESRGAN AI 修復與自動存相簿
extension CameraManager: AVCapturePhotoCaptureDelegate {
    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        // 還原前鏡頭螢幕補光亮度
        if isScreenFlashing {
            DispatchQueue.main.async {
                self.isScreenFlashing = false
                UIScreen.main.brightness = self.savedScreenBrightness
            }
        }

        if let error = error {
            DispatchQueue.main.async {
                self.isCapturing = false
                self.showToast("拍攝失敗：\(error.localizedDescription)")
            }
            return
        }

        guard let rawData = photo.fileDataRepresentation(),
              let rawCI = CIImage(data: rawData, options: [.applyOrientationProperty: true]) else {
            DispatchQueue.main.async {
                self.isCapturing = false
                self.showToast("無法讀取照片資料")
            }
            return
        }

        stateLock.lock()
        let params = lockedParams
        let aspect = lockedAspect
        let useDateStamp = lockedDateStamp
        let useAutoAI = lockedAutoAI
        stateLock.unlock()

        let croppedCI = FilterEngine.shared.crop(rawCI, to: aspect)
        let filteredCI = FilterEngine.shared.apply(to: croppedCI, params: params, bypass: false, isHighRes: true)

        guard let baseCG = FilterEngine.shared.renderCGImage(from: filteredCI) else {
            DispatchQueue.main.async {
                self.isCapturing = false
                self.showToast("圖片渲染失敗")
            }
            return
        }

        let baseUIImage = UIImage(cgImage: baseCG, scale: 1.0, orientation: .up)

        if useAutoAI {
            Task { [weak self] in
                guard let self = self else { return }
                let enhanced = await RealESRGANEngine.shared.enhance(
                    image: baseUIImage,
                    mode: .restore1x
                ) { pct, msg in
                    DispatchQueue.main.async {
                        self.aiProcessingText = "\(msg) \(Int(pct * 100))%"
                    }
                }
                let processed = enhanced ?? baseUIImage
                let finalImage = useDateStamp
                    ? FilterEngine.shared.overlayCCDDateStamp(on: processed)
                    : processed
                self.saveUIImageToPhotoLibrary(finalImage, toastPrefix: "AI 超清已存相簿")
            }
        } else {
            let finalImage = useDateStamp
                ? FilterEngine.shared.overlayCCDDateStamp(on: baseUIImage)
                : baseUIImage
            saveUIImageToPhotoLibrary(finalImage, toastPrefix: "已存進相簿")
        }
    }
}
