import SwiftUI

struct SyncFromPCSheet: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var service: SendTabService

    @State private var importSettings: Bool = true
    @State private var importBookmarks: Bool = true
    @State private var importQuickDials: Bool = true
    @State private var importHistory: Bool = true
    @State private var importOpenTabs: Bool = false
    @State private var importAllowlist: Bool = true
    @State private var isSyncingDeviceID: String?
    @State private var statusMessage: String?

    var body: some View {
        let lang = model.settings.effectiveLanguageCode
        List {
            Section("What to Import") {
                Toggle("Browser Settings (Engine, Theme, Zoom, Language)", isOn: $importSettings)
                Toggle("Bookmarks", isOn: $importBookmarks)
                Toggle("Quick Dial Shortcuts", isOn: $importQuickDials)
                Toggle("Browsing History", isOn: $importHistory)
                Toggle("Open Tabs", isOn: $importOpenTabs)
                Toggle("Ad-Blocker Allowlist", isOn: $importAllowlist)
            }

            Section("Nearby ParrotWeb Devices (Same Wi-Fi)") {
                if service.allDevices.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("No paired or discovered devices yet.")
                            .font(.subheadline.weight(.medium))
                        Text("Open ParrotWeb on your PC, iPad, or iPhone on the same Wi-Fi, or pair via QR code in Send Tab.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                } else {
                    ForEach(service.allDevices) { device in
                        Button {
                            syncFrom(device)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: device.sfSymbol)
                                    .font(.title3)
                                    .foregroundStyle(model.settings.accentColor)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(device.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text("\(device.platform) • \(device.host):\(device.port)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if isSyncingDeviceID == device.id {
                                    ProgressView()
                                } else {
                                    Text("Import")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(model.settings.accentColor)
                                }
                            }
                        }
                        .disabled(isSyncingDeviceID != nil || (!importSettings && !importBookmarks && !importQuickDials && !importHistory && !importOpenTabs && !importAllowlist))
                    }
                }
            }

            if let statusMessage {
                Section("Status") {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(L10n.t("sync_from_pc", lang: lang))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func syncFrom(_ device: DiscoveredDevice) {
        isSyncingDeviceID = device.id
        statusMessage = nil
        Task {
            if let bundle = await service.fetchDeviceExport(from: device) {
                model.applyDeviceExport(
                    bundle,
                    importSettings: importSettings,
                    importBookmarks: importBookmarks,
                    importQuickDials: importQuickDials,
                    importHistory: importHistory,
                    importOpenTabs: importOpenTabs,
                    importAllowlist: importAllowlist
                )
                statusMessage = "Successfully imported selected items from \(device.name)."
            } else if let snapshot = await service.fetchSettingsSnapshot(from: device) {
                model.applyPCSettingsSnapshot(
                    snapshot,
                    importSettings: importSettings,
                    importBookmarks: importBookmarks,
                    importQuickDials: importQuickDials,
                    importAllowlist: importAllowlist
                )
                statusMessage = "Successfully imported settings & bookmarks from \(device.name)."
            } else {
                statusMessage = "Could not fetch data from \(device.name). Ensure ParrotWeb is running and paired with a valid token."
                model.showToast("Device import failed")
            }
            isSyncingDeviceID = nil
        }
    }
}
