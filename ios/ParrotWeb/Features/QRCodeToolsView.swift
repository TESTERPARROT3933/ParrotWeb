import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import PhotosUI
import SwiftUI
import UIKit
import Vision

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

struct QRCodeScannerSheet: View {
    let onScan: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var manualURL: String = ""
    @State private var cameraAuthorized: Bool = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
    @State private var torchEnabled: Bool = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var photoScanError: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                if cameraAuthorized {
                    ZStack(alignment: .bottomTrailing) {
                        CameraQRScannerRepresentable(torchEnabled: torchEnabled, onDetect: onScan)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16)
                                    .strokeBorder(Color.accentColor, lineWidth: 2)
                            )

                        HStack(spacing: 10) {
                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                Label("Photo", systemImage: "photo.on.rectangle")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .liquidGlassCapsule()
                            }
                            .buttonStyle(.plain)

                            Button {
                                torchEnabled.toggle()
                            } label: {
                                Image(systemName: torchEnabled ? "flashlight.on.fill" : "flashlight.off.fill")
                                    .font(.system(size: 15, weight: .semibold))
                                    .frame(width: 36, height: 36)
                                    .liquidGlassCircle(tint: torchEnabled ? .yellow : .clear, tintOpacity: torchEnabled ? 0.2 : 0.05)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(12)
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)
                } else {
                    ContentUnavailableView(
                        "Camera Access Required",
                        systemImage: "qrcode.viewfinder",
                        description: Text("Allow camera access to scan QR codes directly into ParrotWeb.")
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

                if let photoScanError {
                    Text(photoScanError)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                HStack {
                    TextField("Or paste scanned URL", text: $manualURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.default)
                        .padding(10)
                        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                        .environment(\.layoutDirection, .leftToRight)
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
            .onAppear {
                if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                    AVCaptureDevice.requestAccess(for: .video) { granted in
                        DispatchQueue.main.async {
                            cameraAuthorized = granted
                        }
                    }
                }
            }
            .onChange(of: selectedPhotoItem) { _, item in
                guard let item else { return }
                photoScanError = nil
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data),
                       let decoded = QRCodeDetector.detectInImage(image) {
                        await MainActor.run { onScan(decoded) }
                    } else {
                        await MainActor.run { photoScanError = "No QR code found in selected photo." }
                    }
                }
            }
        }
    }
}

/// Vision-backed QR detector supporting standard, stylized, rounded, colored, low-contrast,
/// Micro QR, Aztec, DataMatrix, and inverted (light-on-dark) QR codes.
enum QRCodeDetector {
    private static let ciContext = CIContext()

    static func detectInPixelBuffer(_ pixelBuffer: CVPixelBuffer, tryInverted: Bool) -> String? {
        if let hit = runVision(on: CIImage(cvPixelBuffer: pixelBuffer)) {
            return hit
        }
        if tryInverted {
            let ci = CIImage(cvPixelBuffer: pixelBuffer)
            if let inverted = invertAndBoostContrast(ci), let hit = runVision(on: inverted) {
                return hit
            }
        }
        return nil
    }

    static func detectInImage(_ image: UIImage) -> String? {
        guard let ci = CIImage(image: image) else { return nil }
        if let hit = runVision(on: ci) { return hit }
        if let inverted = invertAndBoostContrast(ci), let hit = runVision(on: inverted) {
            return hit
        }
        return nil
    }

    private static func runVision(on ciImage: CIImage) -> String? {
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr, .microQR, .aztec, .dataMatrix]
        let handler = VNImageRequestHandler(ciImage: ciImage, options: [:])
        try? handler.perform([request])
        for obs in request.results ?? [] {
            if let payload = obs.payloadStringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !payload.isEmpty {
                return payload
            }
        }
        return nil
    }

    private static func invertAndBoostContrast(_ input: CIImage) -> CIImage? {
        let invert = CIFilter.colorInvert()
        invert.inputImage = input
        guard let inverted = invert.outputImage else { return nil }
        let controls = CIFilter.colorControls()
        controls.inputImage = inverted
        controls.saturation = 0
        controls.contrast = 1.65
        return controls.outputImage ?? inverted
    }
}

private struct CameraQRScannerRepresentable: UIViewControllerRepresentable {
    let torchEnabled: Bool
    let onDetect: (String) -> Void

    func makeUIViewController(context: Context) -> QRScannerViewController {
        let vc = QRScannerViewController()
        vc.onDetect = onDetect
        return vc
    }

    func updateUIViewController(_ uiViewController: QRScannerViewController, context: Context) {
        uiViewController.setTorch(enabled: torchEnabled)
    }
}

private final class QRScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate, AVCaptureVideoDataOutputSampleBufferDelegate {
    var onDetect: ((String) -> Void)?
    private let session = AVCaptureSession()
    private var captureDevice: AVCaptureDevice?
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private let visionQueue = DispatchQueue(label: "com.parrotweb.qr.vision", qos: .userInitiated)
    private var frameCounter: Int = 0
    private var isProcessingFrame: Bool = false
    private var hasDetected = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            return
        }
        self.captureDevice = device
        configureFocus(for: device)

        session.beginConfiguration()
        if session.canSetSessionPreset(.hd1280x720) {
            session.sessionPreset = .hd1280x720
        }
        session.addInput(input)

        // 1. Hardware AVFoundation metadata detector (fast for standard QR & Micro QR)
        let metaOutput = AVCaptureMetadataOutput()
        if session.canAddOutput(metaOutput) {
            session.addOutput(metaOutput)
            metaOutput.setMetadataObjectsDelegate(self, queue: .main)
            let desired: [AVMetadataObject.ObjectType] = [.qr, .microQR, .aztec, .dataMatrix]
            metaOutput.metadataObjectTypes = desired.filter { metaOutput.availableMetadataObjectTypes.contains($0) }
        }

        // 2. Vision frame detector (handles stylized, rounded, colored, low-contrast, and inverted QR codes)
        let videoOutput = AVCaptureVideoDataOutput()
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: visionQueue)
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }

        session.commitConfiguration()

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        previewLayer = layer

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.session.startRunning()
        }
    }

    private func configureFocus(for device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isAutoFocusRangeRestrictionSupported {
                device.autoFocusRangeRestriction = .near
            }
            if device.isSmoothAutoFocusSupported {
                device.isSmoothAutoFocusEnabled = true
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            device.unlockForConfiguration()
        } catch {}
    }

    func setTorch(enabled: Bool) {
        guard let device = captureDevice, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = enabled ? .on : .off
            device.unlockForConfiguration()
        } catch {}
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
        updatePreviewOrientation()
    }

    private func updatePreviewOrientation() {
        guard let connection = previewLayer?.connection else { return }
        let orientation = view.window?.windowScene?.interfaceOrientation ?? .portrait
        let angle: CGFloat
        switch orientation {
        case .landscapeLeft: angle = 180
        case .landscapeRight: angle = 0
        case .portraitUpsideDown: angle = 270
        default: angle = 90
        }
        if connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        setTorch(enabled: false)
        if session.isRunning {
            session.stopRunning()
        }
    }

    private func deliverDetection(_ value: String) {
        guard !hasDetected else { return }
        hasDetected = true
        setTorch(enabled: false)
        session.stopRunning()
        onDetect?(value)
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard !hasDetected,
              let first = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = first.stringValue, !value.isEmpty else { return }
        deliverDetection(value)
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard !isProcessingFrame, let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        frameCounter += 1
        // Sample every 4th frame (~7-8 fps) to keep scanning super responsive with low battery/CPU
        guard frameCounter % 4 == 0 else { return }
        isProcessingFrame = true
        let tryInverted = (frameCounter % 8 == 0)
        let decoded = QRCodeDetector.detectInPixelBuffer(pixelBuffer, tryInverted: tryInverted)
        isProcessingFrame = false
        if let decoded {
            DispatchQueue.main.async { [weak self] in
                self?.deliverDetection(decoded)
            }
        }
    }
}
