import AVFoundation
import CoreImage
import Photos
import SwiftUI
import UIKit

/// 原生 AVFoundation 相機控制器：
/// - 支援 1200 萬畫素全解析靜態拍照（sessionPreset = .photo）
/// - 即時 GPU 預覽林襄／G7x2 濾鏡
/// - 原生硬體點擊對焦、測光、閃光燈與光學／數位變焦
/// - 拍完 0 秒自動存入 iPhone 系統「照片」相簿
final class CameraManager: NSObject, ObservableObject {
    @Published var previewImage: CGImage?
    @Published var lastSavedThumbnail: UIImage?
    @Published var isFlashOn: Bool = false
    @Published var isFrontCamera: Bool = false
    @Published var zoomFactor: CGFloat = 1.0
    @Published var maxZoomFactor: CGFloat = 5.0
    @Published var statusMessage: String?
    @Published var isCapturing: Bool = false
    @Published var permissionDenied: Bool = false

    @Published var selectedPreset: FilterPreset = .linxiangFull {
        didSet {
            filterParams = selectedPreset.defaultParams
        }
    }
    @Published var filterParams: FilterParams = FilterPreset.linxiangFull.defaultParams
    @Published var isComparingOriginal: Bool = false

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.g7x2lab.flashcam.session")
    private let videoOutputQueue = DispatchQueue(label: "com.g7x2lab.flashcam.video", qos: .userInteractive)

    private var currentDevice: AVCaptureDevice?
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var isConfigured = false

    // 執行緒安全快照（供即時預覽 Queue 讀取）
    private let stateLock = NSLock()
    private var lockedParams: FilterParams = FilterPreset.linxiangFull.defaultParams
    private var lockedBypass: Bool = false

    func syncFilterState() {
        stateLock.lock()
        lockedParams = filterParams
        lockedBypass = isComparingOriginal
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

        // 預設使用後鏡頭廣角（畫質最高 1200 萬畫素），可一鍵切前鏡頭
        let position: AVCaptureDevice.Position = isFrontCamera ? .front : .back
        guard let device = bestCameraDevice(for: position),
              let input = try? AVCaptureDeviceInput(device: device) else {
            session.commitConfiguration()
            return
        }

        if session.canAddInput(input) {
            session.addInput(input)
            currentDevice = device
            DispatchQueue.main.async {
                self.maxZoomFactor = min(device.activeFormat.videoMaxZoomFactor, 6.0)
                self.zoomFactor = 1.0
            }
        }

        // 靜態高畫質拍照輸出
        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            photoOutput.isHighResolutionCaptureEnabled = true
        }

        // 即時預覽畫面輸出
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

    private func bestCameraDevice(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        if position == .back {
            if let triple = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back) {
                return triple
            }
            if let dualWide = AVCaptureDevice.default(.builtInDualWideCamera, for: .video, position: .back) {
                return dualWide
            }
        }
        return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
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
                    self.zoomFactor = 1.0
                    self.maxZoomFactor = min(device.activeFormat.videoMaxZoomFactor, 6.0)
                }
            }

            self.updateVideoConnectionOrientation()
            self.session.commitConfiguration()
        }
    }

    /// 切換原生硬體閃光燈
    func toggleFlash() {
        isFlashOn.toggle()
        showToast(isFlashOn ? "閃光燈：開" : "閃光燈：關")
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

    /// 原生硬體點擊對焦與測光
    func focus(at normalizedPoint: CGPoint) {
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
            settings.isHighResolutionPhotoEnabled = true

            if let device = self.currentDevice, device.hasFlash {
                settings.flashMode = self.isFlashOn ? .on : .off
            }

            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    private func saveJPEGToPhotoLibrary(_ jpegData: Data, width: Int, height: Int) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async {
                    self?.isCapturing = false
                    self?.showToast("請到設定允許相簿權限才能自動存圖")
                }
                return
            }

            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: jpegData, options: nil)
            }) { [weak self] success, error in
                DispatchQueue.main.async {
                    self?.isCapturing = false
                    if success {
                        if let thumb = UIImage(data: jpegData) {
                            self?.lastSavedThumbnail = thumb
                        }
                        self?.showToast("已存進相簿（\(width)×\(height)）")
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
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
                if self?.statusMessage == message {
                    self?.statusMessage = nil
                }
            }
        }
    }
}

// MARK: - 即時預覽 Frame 濾鏡渲染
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
        stateLock.unlock()

        let rawCI = CIImage(cvPixelBuffer: pixelBuffer)
        let filteredCI = FilterEngine.shared.apply(to: rawCI, params: params, bypass: bypass)
        guard let cgImg = FilterEngine.shared.renderCGImage(from: filteredCI) else { return }

        DispatchQueue.main.async {
            self.previewImage = cgImg
        }
    }
}

// MARK: - 1200 萬畫素靜態高畫質照片處理與自動存相簿
extension CameraManager: AVCapturePhotoCaptureDelegate {
    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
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
        stateLock.unlock()

        let filteredCI = FilterEngine.shared.apply(to: rawCI, params: params, bypass: false)
        let outWidth = Int(filteredCI.extent.width)
        let outHeight = Int(filteredCI.extent.height)

        guard let jpegData = FilterEngine.shared.renderJPEGData(from: filteredCI, quality: 0.96) else {
            DispatchQueue.main.async {
                self.isCapturing = false
                self.showToast("圖片編碼失敗")
            }
            return
        }

        saveJPEGToPhotoLibrary(jpegData, width: outWidth, height: outHeight)
    }
}
