import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import PhotosUI
import SwiftUI
import UIKit
import Vision

// MARK: - Universal Multi-Pass QR & 2D Barcode Decoder

enum QRCodeImageDecoder {
    private static let sharedCIContext = CIContext(options: [.useSoftwareRenderer: false])
    private static let supportedSymbologies: [VNBarcodeSymbology] = [
        .qr, .microQR, .aztec, .dataMatrix, .pdf417
    ]

    /// Decodes standard, inverted (white-on-black), colored, gradient, low-contrast,
    /// stylized/rounded, or logo-embedded QR & 2D codes from a UIImage.
    static func decode(from image: UIImage) -> String? {
        if let cgImage = image.cgImage {
            return decode(from: cgImage, orientation: cgOrientation(from: image.imageOrientation))
        }
        if let ciImage = image.ciImage {
            return decode(from: ciImage)
        }
        return nil
    }

    static func decode(from cgImage: CGImage, orientation: CGImagePropertyOrientation = .up) -> String? {
        // Pass 1: Fast native Vision detection on original image
        let directHandler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
        if let payload = runVision(on: directHandler) {
            return payload
        }

        // Pass 2+: Color-inverted, high-contrast grayscale, and CIDetector fallbacks
        let ciImage = CIImage(cgImage: cgImage).oriented(orientation)
        return decodeVariants(from: ciImage)
    }

    static func decode(from ciImage: CIImage) -> String? {
        let directHandler = VNImageRequestHandler(ciImage: ciImage, options: [:])
        if let payload = runVision(on: directHandler) {
            return payload
        }
        return decodeVariants(from: ciImage)
    }

    static func decode(from pixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation = .up) -> String? {
        // Pass 1: Zero-copy Vision pass directly on camera pixel buffer
        let directHandler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: orientation, options: [:])
        if let payload = runVision(on: directHandler) {
            return payload
        }

        // Pass 2+: Inverted / colored / stylized / low-contrast passes
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer).oriented(orientation)
        return decodeVariants(from: ciImage)
    }

    private static func decodeVariants(from ciImage: CIImage) -> String? {
        // Pass 2: Inverted colors (fixes white-on-black & dark-mode screen QR codes)
        if let inverted = applyColorInvert(to: ciImage) {
            if let payload = runVision(on: VNImageRequestHandler(ciImage: inverted, options: [:])) {
                return payload
            }
        }

        // Pass 3: High-contrast grayscale (fixes colored, pastel, gradient & low-contrast QR codes)
        if let highContrast = applyHighContrastGrayscale(to: ciImage) {
            if let payload = runVision(on: VNImageRequestHandler(ciImage: highContrast, options: [:])) {
                return payload
            }
            // Pass 4: Inverted high-contrast grayscale (fixes light-colored-on-dark-colored QR codes)
            if let invertedHighContrast = applyColorInvert(to: highContrast),
               let payload = runVision(on: VNImageRequestHandler(ciImage: invertedHighContrast, options: [:])) {
                return payload
            }
        }

        // Pass 5: CoreImage CIDetector fallback (helps on certain stylized/artistic QR codes)
        if let detector = CIDetector(
            ofType: CIDetectorTypeQRCode,
            context: sharedCIContext,
            options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
        ) {
            if let payload = runCIDetector(detector, on: ciImage) {
                return payload
            }
            if let inverted = applyColorInvert(to: ciImage),
               let payload = runCIDetector(detector, on: inverted) {
                return payload
            }
        }

        return nil
    }

    private static func runVision(on handler: VNImageRequestHandler) -> String? {
        let request = VNDetectBarcodesRequest()
        request.symbologies = supportedSymbologies
        do {
            try handler.perform([request])
            guard let results = request.results else { return nil }
            for observation in results {
                if let value = observation.payloadStringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !value.isEmpty {
                    return value
                }
            }
        } catch {
            return nil
        }
        return nil
    }

    private static func runCIDetector(_ detector: CIDetector, on image: CIImage) -> String? {
        let features = detector.features(in: image)
        for feature in features {
            if let qr = feature as? CIQRCodeFeature,
               let message = qr.messageString?.trimmingCharacters(in: .whitespacesAndNewlines),
               !message.isEmpty {
                return message
            }
        }
        return nil
    }

    private static func applyColorInvert(to image: CIImage) -> CIImage? {
        let filter = CIFilter.colorInvert()
        filter.inputImage = image
        return filter.outputImage
    }

    private static func applyHighContrastGrayscale(to image: CIImage) -> CIImage? {
        let filter = CIFilter.colorControls()
        filter.inputImage = image
        filter.saturation = 0.0
        filter.contrast = 2.4
        filter.brightness = 0.05
        return filter.outputImage
    }

    private static func cgOrientation(from uiOrientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch uiOrientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}

// MARK: - QR Code Generator Sheet

struct QRCodeGeneratorSheet: View {
    let urlString: String
    let title: String
    @Environment(\.dismiss) private var dismiss

    @State private var shareImage: UIImage?

    private var qrImage: UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(urlString.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if let image = qrImage {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 240, height: 240)
                        .padding(16)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                        .shadow(color: .black.opacity(0.12), radius: 10)
                }

                VStack(spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    Text(urlString)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .environment(\.layoutDirection, .leftToRight)
                }
                .padding(.horizontal, 24)

                HStack(spacing: 12) {
                    Button {
                        UIPasteboard.general.string = urlString
                    } label: {
                        Label("Copy URL", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(.bordered)

                    if let image = qrImage {
                        Button {
                            shareImage = image
                        } label: {
                            Label("Share QR", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
            .padding()
            .navigationTitle("QR Code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: Binding(
                get: { shareImage != nil },
                set: { if !$0 { shareImage = nil } }
            )) {
                if let shareImage {
                    ShareActivitySheet(items: [shareImage])
                }
            }
        }
    }
}

// MARK: - QR Code Scanner Sheet

struct QRCodeScannerSheet: View {
    let onScan: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var manualURL: String = ""
    @State private var cameraAuthorized: Bool = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
    @State private var isTorchOn: Bool = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var photoScanError: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                if cameraAuthorized {
                    ZStack {
                        CameraQRScannerRepresentable(isTorchOn: isTorchOn, onDetect: onScan)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                        // Subtle viewfinder frame
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.65), style: StrokeStyle(lineWidth: 2, dash: [18, 12]))
                            .frame(width: 220, height: 220)
                            .allowsHitTesting(false)

                        // Camera overlay controls (Torch + Photo Scan)
                        VStack {
                            HStack {
                                Spacer()
                                Button {
                                    isTorchOn.toggle()
                                } label: {
                                    Image(systemName: isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(isTorchOn ? .yellow : .white)
                                        .frame(width: 38, height: 38)
                                        .background(.black.opacity(0.55), in: Circle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(isTorchOn ? "Turn off flashlight" : "Turn on flashlight")
                            }
                            .padding(12)

                            Spacer()

                            Text("Supports standard, dark/inverted, colored & styled QR codes")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.white.opacity(0.92))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(.black.opacity(0.55), in: Capsule())
                                .padding(.bottom, 12)
                        }
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.accentColor.opacity(0.8), lineWidth: 1.5)
                    )
                    .padding(.horizontal)
                    .padding(.top, 8)
                } else {
                    ContentUnavailableView(
                        "Camera Access Required",
                        systemImage: "qrcode.viewfinder",
                        description: Text("Allow camera access to scan QR codes, or scan a QR code from your Photos.")
                    )
                    Button("Enable Camera") {
                        AVCaptureDevice.requestAccess(for: .video) { granted in
                            DispatchQueue.main.async {
                                cameraAuthorized = granted
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }

                // Scan QR from Photo Library
                HStack(spacing: 10) {
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label("Scan from Photo", systemImage: "photo.on.rectangle")
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.horizontal)

                if let photoScanError {
                    Text(photoScanError)
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .padding(.horizontal)
                }

                HStack {
                    TextField("Or paste scanned URL", text: $manualURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.default)
                        .submitLabel(.go)
                        .padding(10)
                        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                        .environment(\.layoutDirection, .leftToRight)
                        .onSubmit {
                            let trimmed = manualURL.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmed.isEmpty {
                                onScan(trimmed)
                            }
                        }
                    Button("Open") {
                        let trimmed = manualURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            onScan(trimmed)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.horizontal)
                .padding(.bottom)
            }
            .navigationTitle("Scan QR Code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                photoScanError = nil
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        let decoded = await Task.detached(priority: .userInitiated) { () -> String? in
                            guard let image = UIImage(data: data) else { return nil }
                            return QRCodeImageDecoder.decode(from: image)
                        }.value
                        await MainActor.run {
                            if let decoded, !decoded.isEmpty {
                                onScan(decoded)
                            } else {
                                photoScanError = "No QR code found in the selected image."
                            }
                            selectedPhotoItem = nil
                        }
                    } else {
                        await MainActor.run {
                            photoScanError = "Could not load the selected image."
                            selectedPhotoItem = nil
                        }
                    }
                }
            }
            .onAppear {
                if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                    AVCaptureDevice.requestAccess(for: .video) { granted in
                        DispatchQueue.main.async {
                            cameraAuthorized = granted
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Dual-Engine Camera QR Scanner (AVCaptureMetadataOutput + Vision Multi-Pass)

private struct CameraQRScannerRepresentable: UIViewControllerRepresentable {
    let isTorchOn: Bool
    let onDetect: (String) -> Void

    func makeUIViewController(context: Context) -> QRScannerViewController {
        let vc = QRScannerViewController()
        vc.onDetect = onDetect
        return vc
    }

    func updateUIViewController(_ uiViewController: QRScannerViewController, context: Context) {
        uiViewController.setTorch(enabled: isTorchOn)
    }
}

private final class QRDetectionGate: @unchecked Sendable {
    private let lock = NSLock()
    private var hasDetected = false
    private var lastVisionCheck: TimeInterval = 0

    func shouldRunVisionCheck(now: TimeInterval, minInterval: TimeInterval) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if hasDetected || (now - lastVisionCheck) < minInterval {
            return false
        }
        lastVisionCheck = now
        return true
    }

    func claimDetection() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if hasDetected { return false }
        hasDetected = true
        return true
    }
}

private final class QRScannerViewController: UIViewController,
                                             AVCaptureMetadataOutputObjectsDelegate,
                                             AVCaptureVideoDataOutputSampleBufferDelegate {
    var onDetect: ((String) -> Void)?

    private let session = AVCaptureSession()
    private var captureDevice: AVCaptureDevice?
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private let sessionQueue = DispatchQueue(label: "com.parrotweb.qr.session", qos: .userInitiated)
    private let visionQueue = DispatchQueue(label: "com.parrotweb.qr.vision", qos: .userInitiated)
    private let detectionGate = QRDetectionGate()
    private var currentZoomFactor: CGFloat = 1.0

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTapToFocus(_:)))
        view.addGestureRecognizer(tapGesture)

        let pinchGesture = UIPinchGestureRecognizer(target: self, action: #selector(handlePinchZoom(_:)))
        view.addGestureRecognizer(pinchGesture)

        configureSession()
    }

    private func configureSession() {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device) else {
            return
        }
        captureDevice = device

        session.beginConfiguration()
        if session.canSetSessionPreset(.hd1920x1080) {
            session.sessionPreset = .hd1920x1080
        } else if session.canSetSessionPreset(.high) {
            session.sessionPreset = .high
        }

        guard session.canAddInput(input) else {
            session.commitConfiguration()
            return
        }
        session.addInput(input)

        // Engine 1: Hardware-accelerated AVCaptureMetadataOutput for fast standard QR & 2D codes
        let metadataOutput = AVCaptureMetadataOutput()
        if session.canAddOutput(metadataOutput) {
            session.addOutput(metadataOutput)
            metadataOutput.setMetadataObjectsDelegate(self, queue: .main)
            let desired: [AVMetadataObject.ObjectType] = [.qr, .microQR, .aztec, .dataMatrix, .pdf417]
            let supported = desired.filter { metadataOutput.availableMetadataObjectTypes.contains($0) }
            metadataOutput.metadataObjectTypes = supported.isEmpty ? [.qr] : supported
        }

        // Engine 2: Live Video Frame output for Vision + Inverted / Colored / Stylized QR decoding
        let videoOutput = AVCaptureVideoDataOutput()
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
            videoOutput.setSampleBufferDelegate(self, queue: visionQueue)
        }

        session.commitConfiguration()

        // Configure optimal continuous auto-focus & low-light boost for close-up & screen QR codes
        do {
            try device.lockForConfiguration()
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isAutoFocusRangeRestrictionSupported {
                device.autoFocusRangeRestriction = .near
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            if device.isLowLightBoostSupported {
                device.automaticallyEnablesLowLightBoostWhenAvailable = true
            }
            device.unlockForConfiguration()
        } catch {
            // Non-fatal camera configuration fallback
        }

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        previewLayer = layer
        updateVideoOrientation()

        sessionQueue.async { [weak self] in
            self?.session.startRunning()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
        updateVideoOrientation()
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { [weak self] _ in
            self?.previewLayer?.frame = CGRect(origin: .zero, size: size)
            self?.updateVideoOrientation()
        })
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        setTorch(enabled: false)
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    func setTorch(enabled: Bool) {
        guard let device = captureDevice, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            if enabled && device.isTorchModeSupported(.on) {
                try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
            } else if device.isTorchModeSupported(.off) {
                device.torchMode = .off
            }
            device.unlockForConfiguration()
        } catch {
            // Ignore torch errors on devices without flash
        }
    }

    private func updateVideoOrientation() {
        guard let connection = previewLayer?.connection else { return }
        let interfaceOrientation = view.window?.windowScene?.interfaceOrientation ?? .portrait
        let angle: CGFloat
        switch interfaceOrientation {
        case .landscapeRight:
            angle = 0
        case .landscapeLeft:
            angle = 180
        case .portraitUpsideDown:
            angle = 270
        default:
            angle = 90
        }
        if connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
    }

    @objc private func handleTapToFocus(_ gesture: UITapGestureRecognizer) {
        guard let device = captureDevice, let previewLayer else { return }
        let location = gesture.location(in: view)
        let focusPoint = previewLayer.captureDevicePointConverted(fromLayerPoint: location)
        do {
            try device.lockForConfiguration()
            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = focusPoint
                if device.isFocusModeSupported(.autoFocus) {
                    device.focusMode = .autoFocus
                }
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = focusPoint
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
            }
            device.unlockForConfiguration()
        } catch {}
    }

    @objc private func handlePinchZoom(_ gesture: UIPinchGestureRecognizer) {
        guard let device = captureDevice else { return }
        let maxZoom = min(device.activeFormat.videoMaxZoomFactor, 5.0)
        if gesture.state == .began {
            currentZoomFactor = device.videoZoomFactor
        } else if gesture.state == .changed {
            let desired = max(1.0, min(currentZoomFactor * gesture.scale, maxZoom))
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = desired
                device.unlockForConfiguration()
            } catch {}
        }
    }

    private func completeDetection(with value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, detectionGate.claimDetection() else { return }

        setTorch(enabled: false)
        sessionQueue.async { [weak self] in
            self?.session.stopRunning()
        }
        let feedback = UINotificationFeedbackGenerator()
        feedback.notificationOccurred(.success)
        onDetect?(trimmed)
    }

    // MARK: - AVCaptureMetadataOutputObjectsDelegate

    nonisolated func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        for obj in metadataObjects {
            if let readable = obj as? AVMetadataMachineReadableCodeObject,
               let value = readable.stringValue,
               !value.isEmpty {
                DispatchQueue.main.async { [weak self] in
                    self?.completeDetection(with: value)
                }
                return
            }
        }
    }

    // MARK: - AVCaptureVideoDataOutputSampleBufferDelegate (Multi-Pass Vision Fallback)

    nonisolated func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        let now = CACurrentMediaTime()
        guard detectionGate.shouldRunVisionCheck(now: now, minInterval: 0.22) else { return }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        if let decoded = QRCodeImageDecoder.decode(from: pixelBuffer) {
            DispatchQueue.main.async { [weak self] in
                self?.completeDetection(with: decoded)
            }
        }
    }
}
