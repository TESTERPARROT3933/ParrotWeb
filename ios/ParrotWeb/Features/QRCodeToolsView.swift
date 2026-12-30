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
    @State private var isTorchOn: Bool = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var photoScanMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                if cameraAuthorized {
                    ZStack(alignment: .bottomTrailing) {
                        CameraQRScannerRepresentable(isTorchOn: $isTorchOn, onDetect: onScan)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16)
                                    .strokeBorder(Color.accentColor, lineWidth: 2)
                            )

                        HStack(spacing: 10) {
                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                Image(systemName: "photo.on.rectangle")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 40, height: 40)
                                    .background(Color.black.opacity(0.55), in: Circle())
                            }

                            Button {
                                isTorchOn.toggle()
                            } label: {
                                Image(systemName: isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(isTorchOn ? .yellow : .white)
                                    .frame(width: 40, height: 40)
                                    .background(Color.black.opacity(0.55), in: Circle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(14)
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

                if let photoScanMessage {
                    Text(photoScanMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal)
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
                photoScanMessage = "Scanning image..."
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let detected = await Task.detached(priority: .userInitiated, operation: {
                           VisionQRDecoder.decodeFromImageData(data)
                       }).value {
                        photoScanMessage = nil
                        onScan(detected)
                    } else {
                        photoScanMessage = "No QR code found in that image."
                    }
                }
            }
        }
    }
}

/// Multi-pass Vision + CoreImage QR/2D barcode decoder that handles standard, stylized,
/// rounded-dot, colored, low-contrast, logo-embedded, and inverted (white-on-black) QR codes.
enum VisionQRDecoder {
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private static let symbologies: [VNBarcodeSymbology] = [
        .qr, .microQR, .aztec, .dataMatrix, .pdf417, .code128, .ean13
    ]

    static func decodeFromImageData(_ data: Data) -> String? {
        guard let ciImage = CIImage(data: data) else { return nil }
        return decode(ciImage: ciImage)
    }

    static func decode(pixelBuffer: CVPixelBuffer) -> String? {
        // Pass 1: Direct Vision barcode detection on raw pixel buffer
        if let found = runVisionRequest(on: VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])) {
            return found
        }
        // Pass 2: High-contrast + inverted pass for dark-mode (white-on-black) or colored/styled QR codes
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        return decodeEnhancedAndInverted(ciImage: ciImage)
    }

    static func decode(ciImage: CIImage) -> String? {
        if let found = runVisionRequest(on: VNImageRequestHandler(ciImage: ciImage, options: [:])) {
            return found
        }
        return decodeEnhancedAndInverted(ciImage: ciImage)
    }

    private static func decodeEnhancedAndInverted(ciImage: CIImage) -> String? {
        // High-contrast grayscale
        let mono = ciImage.applyingFilter("CIColorControls", parameters: [
            kCIInputSaturationKey: 0.0,
            kCIInputContrastKey: 1.85
        ])
        if let cg = ciContext.createCGImage(mono, from: mono.extent),
           let found = runVisionRequest(on: VNImageRequestHandler(cgImage: cg, options: [:])) {
            return found
        }
        // Inverted (white-on-black / dark-theme QR codes)
        let inverted = mono.applyingFilter("CIColorInvert")
        if let cg = ciContext.createCGImage(inverted, from: inverted.extent),
           let found = runVisionRequest(on: VNImageRequestHandler(cgImage: cg, options: [:])) {
            return found
        }
        return nil
    }

    private static func runVisionRequest(on handler: VNImageRequestHandler) -> String? {
        let request = VNDetectBarcodesRequest()
        request.symbologies = symbologies
        try? handler.perform([request])
        if let payload = request.results?
            .compactMap({ $0.payloadStringValue?.trimmingCharacters(in: .whitespacesAndNewlines) })
            .first(where: { !$0.isEmpty }) {
            return payload
        }
        return nil
    }
}

private struct CameraQRScannerRepresentable: UIViewControllerRepresentable {
    @Binding var isTorchOn: Bool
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

private final class QRScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate, AVCaptureVideoDataOutputSampleBufferDelegate {
    var onDetect: ((String) -> Void)?
    private let session = AVCaptureSession()
    private let visionQueue = DispatchQueue(label: "com.parrotweb.qr.vision", qos: .userInitiated)
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var videoDevice: AVCaptureDevice?
    private var hasDetected = false
    private var frameCounter = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            return
        }
        self.videoDevice = device

        // Configure continuous autofocus & auto-exposure for crisp close-up & stylized QR scanning
        if (try? device.lockForConfiguration()) != nil {
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isAutoFocusRangeRestrictionSupported {
                device.autoFocusRangeRestriction = .near
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            device.unlockForConfiguration()
        }

        session.beginConfiguration()
        if session.canSetSessionPreset(.high) {
            session.sessionPreset = .high
        }
        session.addInput(input)

        // Output 1: Fast native metadata scanner (supports QR, MicroQR, Aztec, DataMatrix, PDF417)
        let metadataOutput = AVCaptureMetadataOutput()
        if session.canAddOutput(metadataOutput) {
            session.addOutput(metadataOutput)
            metadataOutput.setMetadataObjectsDelegate(self, queue: .main)
            let desired: [AVMetadataObject.ObjectType] = [.qr, .microQR, .aztec, .dataMatrix, .pdf417]
            metadataOutput.metadataObjectTypes = desired.filter { metadataOutput.availableMetadataObjectTypes.contains($0) }
        }

        // Output 2: Vision multi-pass frame analyzer for styled, colored, rounded-dot, and inverted QR codes
        let videoOutput = AVCaptureVideoDataOutput()
        videoOutput.alwaysDiscardsLateVideoFrames = true
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
            videoOutput.setSampleBufferDelegate(self, queue: visionQueue)
        }
        session.commitConfiguration()

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        previewLayer = layer
        updatePreviewOrientation()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.session.startRunning()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
        updatePreviewOrientation()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        setTorch(enabled: false)
        if session.isRunning {
            session.stopRunning()
        }
    }

    func setTorch(enabled: Bool) {
        guard let device = videoDevice, device.hasTorch else { return }
        if (try? device.lockForConfiguration()) != nil {
            device.torchMode = enabled ? .on : .off
            device.unlockForConfiguration()
        }
    }

    private func updatePreviewOrientation() {
        guard let connection = previewLayer?.connection else { return }
        let angle: CGFloat
        switch view.window?.windowScene?.interfaceOrientation {
        case .landscapeLeft: angle = 180
        case .landscapeRight: angle = 0
        case .portraitUpsideDown: angle = 270
        default: angle = 90
        }
        if connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
    }

    private func deliverResult(_ value: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.hasDetected else { return }
            self.hasDetected = true
            self.setTorch(enabled: false)
            self.session.stopRunning()
            self.onDetect?(value)
        }
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard !hasDetected,
              let first = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = first.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else { return }
        deliverResult(value)
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        frameCounter += 1
        guard frameCounter % 4 == 0,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        if let decoded = VisionQRDecoder.decode(pixelBuffer: pixelBuffer) {
            deliverResult(decoded)
        }
    }
}
