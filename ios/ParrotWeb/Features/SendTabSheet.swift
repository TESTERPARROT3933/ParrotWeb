import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

struct SendTabSheet: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var service: SendTabService
    let targetURL: URL?
    let targetTitle: String?
    @Environment(\.dismiss) private var dismiss

    @State private var sendingDeviceID: String?
    @State private var editableDeviceName: String = ""
    @State private var manualHost: String = ""
    @State private var manualPort: String = "45892"
    @State private var manualName: String = "My PC"
    @State private var manualToken: String = ""
    @State private var showingManualForm: Bool = false
    @State private var qrRefreshTick: Int = 0
    private let ciContext = CIContext()

    init(
        model: BrowserModel,
        service: SendTabService,
        targetURL: URL? = nil,
        targetTitle: String? = nil
    ) {
        self.model = model
        self.service = service
        self.targetURL = targetURL
        self.targetTitle = targetTitle
    }

    private var effectiveURL: URL? {
        targetURL ?? model.activeTab?.url
    }

    private var effectiveTitle: String {
        if let custom = targetTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return custom
        }
        if let targetURL {
            let last = targetURL.lastPathComponent
            if !last.isEmpty && last != "/" { return last }
            return targetURL.host ?? targetURL.absoluteString
        }
        return model.activeTab?.title ?? "Tab"
    }

    private var isCustomTarget: Bool {
        targetURL != nil
    }

    private func generateQRCodeImage(from string: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = ciContext.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("This Device Name") {
                    HStack(spacing: 10) {
                        Image(systemName: service.devicePlatform == "iPadOS" ? "ipad" : "iphone")
                            .foregroundStyle(.tint)
                        TextField("Device display name", text: $editableDeviceName)
                            .submitLabel(.done)
                            .onSubmit { saveDeviceName() }
                        Button("Save") {
                            saveDeviceName()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(editableDeviceName.trimmingCharacters(in: .whitespacesAndNewlines) == service.deviceName)
                    }
                    Text("Shown to nearby PC, iPhone, iPad, and Android devices on the same Wi-Fi.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let url = effectiveURL {
                    Section(isCustomTarget ? "Item to Send" : "Current Tab") {
                        HStack(spacing: 10) {
                            FaviconView(
                                url: url,
                                explicitImage: isCustomTarget ? nil : model.activeTab?.faviconImage,
                                fallbackSymbol: isCustomTarget ? "paperplane" : "globe",
                                size: 22,
                                allowThirdPartyFallback: (model.activeTab?.mode ?? .normal) != .parrotMax
                            )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(effectiveTitle)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                                Text(url.absoluteString)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .environment(\.layoutDirection, .leftToRight)
                            }
                        }
                    }
                }

                Section("Nearby ParrotWeb Devices (Same Wi-Fi)") {
                    if service.allDevices.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Searching local network...", systemImage: "wifi")
                                .font(.subheadline.weight(.medium))
                            Text("Open ParrotWeb on your PC or another iPhone/iPad on the same Wi-Fi, or add your PC below.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    } else {
                        ForEach(service.allDevices) { device in
                            Button {
                                sendTargetItem(to: device)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: device.sfSymbol)
                                        .font(.title3)
                                        .foregroundStyle(.tint)
                                        .frame(width: 28)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(device.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                        Text("\(device.platform) - \(device.host):\(device.port)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if sendingDeviceID == device.id {
                                        ProgressView()
                                    } else {
                                        Image(systemName: "paperplane.fill")
                                            .foregroundStyle(.tint)
                                    }
                                }
                            }
                            .disabled(effectiveURL == nil || sendingDeviceID != nil)
                            .swipeActions {
                                if device.id.hasPrefix("manual-") || device.id.hasPrefix("pair-") {
                                    Button("Remove", role: .destructive) {
                                        service.removeManualDevice(id: device.id)
                                    }
                                }
                            }
                        }
                    }
                }

                Section("Pair Manually") {
                    Button {
                        model.activeSheet = .qrScanner
                    } label: {
                        Label("Scan Pairing QR Code", systemImage: "qrcode.viewfinder")
                    }

                    DisclosureGroup("Add Device by IP Address", isExpanded: $showingManualForm) {
                        TextField("PC Name (e.g. Windows PC)", text: $manualName)
                        TextField("IP Address (e.g. 192.168.1.50)", text: $manualHost)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.default)
                            .environment(\.layoutDirection, .leftToRight)
                        TextField("Port", text: $manualPort)
                            .keyboardType(.numberPad)
                        TextField("Pairing Code (optional)", text: $manualToken)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Save Device") {
                            if let portInt = Int(manualPort) {
                                service.addManualDevice(host: manualHost, port: portInt, name: manualName, token: manualToken)
                                manualHost = ""
                                manualToken = ""
                                showingManualForm = false
                            }
                        }
                        .disabled(manualHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                Section("Pair This Device (QR Code)") {
                    let _ = qrRefreshTick
                    if let uri = service.pairingURI, let qrImage = generateQRCodeImage(from: uri) {
                        VStack(spacing: 12) {
                            Image(uiImage: qrImage)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 196, height: 196)
                                .padding(12)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .shadow(color: .black.opacity(0.1), radius: 6, y: 2)

                            Text("Scan this QR code from ParrotWeb on your PC, Android, or another iPhone/iPad on the same Wi-Fi.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)

                            if let ip = service.localIPAddress {
                                let port = service.listeningPort > 0 ? Int(service.listeningPort) : Int(SendTabService.defaultHTTPPort)
                                Text("\(ip):\(port)")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                    .environment(\.layoutDirection, .leftToRight)
                            }

                            HStack(spacing: 10) {
                                Button {
                                    UIPasteboard.general.string = uri
                                    model.showToast("Pairing link copied")
                                } label: {
                                    Label("Copy Link", systemImage: "doc.on.doc")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)

                                Button {
                                    qrRefreshTick += 1
                                } label: {
                                    Label("Refresh", systemImage: "arrow.clockwise")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Connect to Wi-Fi to generate pairing QR code", systemImage: "wifi.exclamationmark")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)
                            Button {
                                qrRefreshTick += 1
                            } label: {
                                Label("Retry", systemImage: "arrow.clockwise")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("This Device") {
                    LabeledContent("Name", value: service.deviceName)
                    if let ip = service.localIPAddress {
                        LabeledContent("IP Address", value: ip)
                    }
                    LabeledContent("Status", value: service.listeningPort > 0 ? "Listening on port \(service.listeningPort)" : "Starting...")
                }
            }
            .navigationTitle(isCustomTarget ? "Send to Device" : "Send Tab")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                editableDeviceName = service.deviceName
            }
        }
    }

    private func saveDeviceName() {
        service.updateDeviceName(editableDeviceName)
        editableDeviceName = service.deviceName
        model.showToast("Device name updated to \(service.deviceName)")
    }

    private func sendTargetItem(to device: DiscoveredDevice) {
        guard let url = effectiveURL else { return }
        sendingDeviceID = device.id
        Task {
            let ok = await service.sendTab(url: url, title: effectiveTitle, to: device)
            sendingDeviceID = nil
            model.showToast(ok ? "Sent to \(device.name)" : "Could not reach \(device.name)")
            if ok {
                dismiss()
            }
        }
    }
}
