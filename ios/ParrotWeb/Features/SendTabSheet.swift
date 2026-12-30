import SwiftUI

struct SendTabSheet: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var service: SendTabService
    @Environment(\.dismiss) private var dismiss

    @State private var sendingDeviceID: String?
    @State private var manualHost: String = ""
    @State private var manualPort: String = "45892"
    @State private var manualName: String = "My PC"
    @State private var manualToken: String = ""
    @State private var showingManualForm: Bool = false

    var body: some View {
        NavigationStack {
            List {
                if let tab = model.activeTab, let url = tab.url {
                    Section("Current Tab") {
                        HStack(spacing: 10) {
                            FaviconView(
                                url: url,
                                explicitImage: tab.faviconImage,
                                fallbackSymbol: "globe",
                                size: 22,
                                allowThirdPartyFallback: tab.mode != .parrotMax
                            )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tab.title)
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
                                sendActiveTab(to: device)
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
                            .disabled(model.activeTab?.url == nil || sendingDeviceID != nil)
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
                        Label("Scan PC Pairing QR Code", systemImage: "qrcode.viewfinder")
                    }

                    DisclosureGroup("Add PC by IP Address", isExpanded: $showingManualForm) {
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

                Section("This Device") {
                    LabeledContent("Name", value: service.deviceName)
                    LabeledContent("Status", value: service.listeningPort > 0 ? "Listening on port \(service.listeningPort)" : "Starting...")
                }
            }
            .navigationTitle("Send Tab")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func sendActiveTab(to device: DiscoveredDevice) {
        guard let tab = model.activeTab, let url = tab.url else { return }
        sendingDeviceID = device.id
        Task {
            let ok = await service.sendTab(url: url, title: tab.title, to: device)
            sendingDeviceID = nil
            model.showToast(ok ? "Sent to \(device.name)" : "Could not reach \(device.name)")
            if ok {
                dismiss()
            }
        }
    }
}
