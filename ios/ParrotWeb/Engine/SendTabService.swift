import Darwin
import Foundation
import Network
import UIKit

struct DiscoveredDevice: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var name: String
    var platform: String
    var host: String
    var port: Int
    var token: String
    var lastSeen: Date = Date()

    var sfSymbol: String {
        let lower = platform.lowercased()
        if lower.contains("ipad") { return "ipad" }
        if lower.contains("iphone") || lower.contains("ios") || lower.contains("android") { return "iphone" }
        if lower.contains("mac") { return "laptopcomputer" }
        return "desktopcomputer"
    }
}

struct SendTabPayload: Codable, Equatable {
    var url: String
    var title: String
    var senderName: String
    var senderPlatform: String
    var senderDeviceId: String?
    var senderPort: Int?
    var senderToken: String?
    var token: String?
}

struct IncomingTabEvent: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let title: String
    let senderName: String
    let receivedAt: Date = Date()
}

struct PCSettingsSnapshot: Codable, Equatable {
    struct SyncBookmark: Codable, Equatable {
        var title: String
        var urlString: String
        var folder: String
    }

    struct SyncQuickDial: Codable, Equatable {
        var title: String
        var urlString: String
        var sfSymbol: String?
    }

    var version: Int?
    var searchEngine: String?
    var customSearchTemplate: String?
    var themeMode: String?
    var accentPreset: String?
    var customAccentHex: String?
    var adBlockEnabled: Bool?
    var adBlockAllowlist: [String]?
    var httpsOnlyEnabled: Bool?
    var defaultZoom: Double?
    var languageCode: String?
    var selectedAppIconID: String?
    var bookmarks: [SyncBookmark]?
    var quickDials: [SyncQuickDial]?
}

struct PCSettingsSnapshotResponse: Codable {
    var ok: Bool
    var snapshot: PCSettingsSnapshot?
}

struct SyncedTabItem: Codable, Identifiable, Equatable, Hashable {
    var id: String
    var title: String
    var url: String
    var groupName: String?
    var groupColor: String?
}

struct TabsSnapshotResponse: Codable, Equatable {
    var ok: Bool
    var deviceName: String?
    var platform: String?
    var tabs: [SyncedTabItem]?
}

struct SyncedHistoryItem: Codable, Equatable {
    var title: String
    var urlString: String
    var host: String?
}

struct DeviceExportResponse: Codable, Equatable {
    var ok: Bool
    var deviceName: String?
    var platform: String?
    var snapshot: PCSettingsSnapshot?
    var openTabs: [SyncedTabItem]?
    var history: [SyncedHistoryItem]?
}

struct SendTabBeacon: Codable, Equatable {
    var type: String
    var deviceId: String
    var name: String
    var platform: String
    var port: Int
    var token: String
}

@MainActor
final class SendTabService: ObservableObject {
    static let bonjourServiceType = "_parrotweb-tab._tcp"
    static let discoveryUDPPort: UInt16 = 45891
    static let defaultHTTPPort: UInt16 = 45892
    static let deviceNameDefaultsKey = "pw.sendtab.deviceName"

    @Published private(set) var discoveredDevices: [DiscoveredDevice] = []
    @Published var manualDevices: [DiscoveredDevice] = []
    @Published var incomingTab: IncomingTabEvent?
    @Published private(set) var listeningPort: UInt16 = 0
    @Published private(set) var isRunning: Bool = false
    @Published private(set) var deviceName: String

    let deviceId: String
    let defaultDeviceName: String
    let devicePlatform: String
    let pairingToken: String
    private let defaults: UserDefaults

    private var httpListener: NWListener?
    private var udpListener: NWListener?
    private var bonjourBrowser: NWBrowser?
    private var beaconTimer: Timer?
    private var pollTimer: Timer?
    private let queue = DispatchQueue(label: "com.parrotweb.sendtab.network", qos: .utility)
    private nonisolated(unsafe) var cachedHealthData: Data = Data("{\"ok\":true}".utf8)
    private nonisolated(unsafe) var cachedTabsSnapshotData: Data = Data("{\"ok\":true,\"tabs\":[]}".utf8)
    private nonisolated(unsafe) var cachedDeviceExportData: Data = Data("{\"ok\":true,\"openTabs\":[],\"history\":[]}".utf8)
    private let cacheLock = NSLock()

    static func sanitizeDeviceName(_ raw: String, fallback: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let limited = String(cleaned.prefix(64))
        if !limited.isEmpty { return limited }
        let fb = fallback.trimmingCharacters(in: .whitespacesAndNewlines)
        return fb.isEmpty ? "ParrotWeb Device" : String(fb.prefix(64))
    }

    func updateExportSnapshots(tabsData: Data?, deviceExportData: Data?) {
        cacheLock.lock()
        if let tabsData { cachedTabsSnapshotData = tabsData }
        if let deviceExportData { cachedDeviceExportData = deviceExportData }
        cacheLock.unlock()
    }

    private func refreshCachedHealthData() {
        let healthPayload: [String: Any] = [
            "ok": true,
            "deviceId": deviceId,
            "name": deviceName,
            "platform": devicePlatform,
            "port": Int(listeningPort > 0 ? listeningPort : Self.defaultHTTPPort),
            "token": pairingToken
        ]
        let data = (try? JSONSerialization.data(withJSONObject: healthPayload)) ?? Data("{\"ok\":true}".utf8)
        cacheLock.lock()
        cachedHealthData = data
        cacheLock.unlock()
    }

    var allDevices: [DiscoveredDevice] {
        var map: [String: DiscoveredDevice] = [:]
        for d in manualDevices { map[d.id] = d }
        for d in discoveredDevices { map[d.id] = d }
        return map.values.sorted { $0.lastSeen > $1.lastSeen }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let savedId = defaults.string(forKey: "pw.sendtab.deviceId") {
            self.deviceId = savedId
        } else {
            let newId = UUID().uuidString
            defaults.set(newId, forKey: "pw.sendtab.deviceId")
            self.deviceId = newId
        }

        if let savedToken = defaults.string(forKey: "pw.sendtab.token") {
            self.pairingToken = savedToken
        } else {
            let newToken = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(16))
            defaults.set(newToken, forKey: "pw.sendtab.token")
            self.pairingToken = newToken
        }

        let fallbackName = UIDevice.current.name
        self.defaultDeviceName = fallbackName
        let savedName = defaults.string(forKey: Self.deviceNameDefaultsKey) ?? ""
        self.deviceName = Self.sanitizeDeviceName(savedName, fallback: fallbackName)
        self.devicePlatform = UIDevice.current.userInterfaceIdiom == .pad ? "iPadOS" : "iOS"

        if let data = defaults.data(forKey: "pw.sendtab.manualDevices"),
           let saved = try? JSONDecoder().decode([DiscoveredDevice].self, from: data) {
            self.manualDevices = saved
        }
        refreshCachedHealthData()
    }

    func updateDeviceName(_ name: String) {
        let next = Self.sanitizeDeviceName(name, fallback: defaultDeviceName)
        deviceName = next
        defaults.set(next, forKey: Self.deviceNameDefaultsKey)
        refreshCachedHealthData()
        if isRunning {
            httpListener?.service = NWListener.Service(
                name: next,
                type: Self.bonjourServiceType,
                txtRecord: NWTXTRecord([
                    "id": deviceId,
                    "name": next,
                    "platform": devicePlatform,
                    "token": pairingToken
                ])
            )
            broadcastBeacon()
        }
    }

    func updatePeerName(
        deviceId peerId: String? = nil,
        host: String? = nil,
        port: Int? = nil,
        name: String,
        platform: String? = nil,
        token: String? = nil
    ) {
        let cleanName = Self.sanitizeDeviceName(name, fallback: "")
        guard !cleanName.isEmpty else { return }
        let cleanHost = host.map { Self.cleanHostString($0) }
        var manualChanged = false

        for idx in discoveredDevices.indices {
            let dev = discoveredDevices[idx]
            let sameId = (peerId != nil && !peerId!.isEmpty && dev.id == peerId!)
            let sameAddr = (cleanHost != nil && !cleanHost!.isEmpty && dev.host == cleanHost! && (port == nil || port == 0 || dev.port == port!))
            if sameId || sameAddr {
                discoveredDevices[idx].name = cleanName
                if let platform, !platform.isEmpty { discoveredDevices[idx].platform = platform }
                if let token, !token.isEmpty { discoveredDevices[idx].token = token }
                discoveredDevices[idx].lastSeen = Date()
            }
        }

        for idx in manualDevices.indices {
            let dev = manualDevices[idx]
            let sameId = (peerId != nil && !peerId!.isEmpty && dev.id == peerId!)
            let sameAddr = (cleanHost != nil && !cleanHost!.isEmpty && dev.host == cleanHost! && (port == nil || port == 0 || dev.port == port!))
            if sameId || sameAddr {
                if manualDevices[idx].name != cleanName {
                    manualDevices[idx].name = cleanName
                    manualChanged = true
                }
                if let platform, !platform.isEmpty, manualDevices[idx].platform != platform {
                    manualDevices[idx].platform = platform
                    manualChanged = true
                }
                if let token, !token.isEmpty, manualDevices[idx].token != token {
                    manualDevices[idx].token = token
                    manualChanged = true
                }
                manualDevices[idx].lastSeen = Date()
            }
        }

        if manualChanged, let encoded = try? JSONEncoder().encode(manualDevices) {
            defaults.set(encoded, forKey: "pw.sendtab.manualDevices")
        }
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        startHTTPListener()
        startUDPListener()
        startBonjourBrowser()
        startBeaconBroadcast()
        startPendingTabPolling()
    }

    func stop() {
        isRunning = false
        beaconTimer?.invalidate()
        beaconTimer = nil
        pollTimer?.invalidate()
        pollTimer = nil
        httpListener?.cancel()
        httpListener = nil
        udpListener?.cancel()
        udpListener = nil
        bonjourBrowser?.cancel()
        bonjourBrowser = nil
    }

    func addManualDevice(host: String, port: Int, name: String, token: String = "") {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty, port > 0 && port <= 65535 else { return }
        let device = DiscoveredDevice(
            id: "manual-\(trimmedHost):\(port)",
            name: name.isEmpty ? trimmedHost : name,
            platform: "PC",
            host: trimmedHost,
            port: port,
            token: token
        )
        manualDevices.removeAll { $0.id == device.id }
        manualDevices.insert(device, at: 0)
        if let data = try? JSONEncoder().encode(manualDevices) {
            UserDefaults.standard.set(data, forKey: "pw.sendtab.manualDevices")
        }
        Task {
            await notifyPeerOfPairing(device)
        }
    }

    func notifyPeerOfPairing(_ device: DiscoveredDevice) async {
        guard listeningPort > 0,
              let endpoint = URL(string: "http://\(device.host):\(device.port)/pair") else { return }
        let bodyObj: [String: Any] = [
            "senderName": deviceName,
            "senderPlatform": devicePlatform,
            "senderDeviceId": deviceId,
            "senderPort": Int(listeningPort),
            "senderToken": pairingToken,
            "token": device.token
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: bodyObj) else { return }
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !device.token.isEmpty {
            req.setValue(device.token, forHTTPHeaderField: "X-Parrot-Token")
        }
        req.httpBody = body
        req.timeoutInterval = 5
        _ = try? await URLSession.shared.data(for: req)
    }

    func removeManualDevice(id: String) {
        manualDevices.removeAll { $0.id == id }
        if let data = try? JSONEncoder().encode(manualDevices) {
            UserDefaults.standard.set(data, forKey: "pw.sendtab.manualDevices")
        }
    }

    func sendTab(url: URL, title: String, to device: DiscoveredDevice) async -> Bool {
        guard let endpoint = URL(string: "http://\(device.host):\(device.port)/send-tab") else {
            return false
        }
        let payload = SendTabPayload(
            url: url.absoluteString,
            title: title.isEmpty ? (url.host ?? url.absoluteString) : title,
            senderName: deviceName,
            senderPlatform: devicePlatform,
            senderDeviceId: deviceId,
            senderPort: listeningPort > 0 ? Int(listeningPort) : nil,
            senderToken: pairingToken,
            token: device.token.isEmpty ? nil : device.token
        )
        guard let body = try? JSONEncoder().encode(payload) else { return false }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !device.token.isEmpty {
            request.setValue(device.token, forHTTPHeaderField: "X-Parrot-Token")
        }
        request.httpBody = body
        request.timeoutInterval = 8

        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                return true
            }
            return false
        } catch {
            return false
        }
    }

    func refreshDeviceToken(for device: DiscoveredDevice) async -> DiscoveredDevice {
        guard let healthURL = URL(string: "http://\(device.host):\(device.port)/health") else {
            return device
        }
        var req = URLRequest(url: healthURL)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 4
        guard let (data, response) = try? await URLSession.shared.data(for: req),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let freshToken = json["token"] as? String, !freshToken.isEmpty else {
            return device
        }
        var updated = device
        updated.token = freshToken
        if let name = json["name"] as? String, !name.isEmpty { updated.name = name }
        if let platform = json["platform"] as? String, !platform.isEmpty { updated.platform = platform }
        updated.lastSeen = Date()
        if let idx = manualDevices.firstIndex(where: { $0.id == device.id || ($0.host == device.host && $0.port == device.port) }) {
            manualDevices[idx] = updated
            if let encoded = try? JSONEncoder().encode(manualDevices) {
                UserDefaults.standard.set(encoded, forKey: "pw.sendtab.manualDevices")
            }
        }
        if let idx = discoveredDevices.firstIndex(where: { $0.id == device.id || ($0.host == device.host && $0.port == device.port) }) {
            discoveredDevices[idx] = updated
        }
        return updated
    }

    private func authorizedGET(path: String, from device: DiscoveredDevice, timeout: TimeInterval = 8) async -> Data? {
        var target = device
        if target.token.isEmpty {
            target = await refreshDeviceToken(for: target)
        }
        guard let endpoint = URL(string: "http://\(target.host):\(target.port)\(path)") else { return nil }

        func perform(_ dev: DiscoveredDevice) async -> (Data?, Int) {
            var request = URLRequest(url: endpoint)
            request.httpMethod = "GET"
            request.cachePolicy = .reloadIgnoringLocalCacheData
            if !dev.token.isEmpty {
                request.setValue(dev.token, forHTTPHeaderField: "X-Parrot-Token")
            }
            request.timeoutInterval = timeout
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                return (data, code)
            } catch {
                return (nil, 0)
            }
        }

        var (data, status) = await perform(target)
        if status == 403 {
            let refreshed = await refreshDeviceToken(for: target)
            if refreshed.token != target.token && !refreshed.token.isEmpty {
                (data, status) = await perform(refreshed)
            }
        }
        guard (200..<300).contains(status), let data else { return nil }
        return data
    }

    func fetchSettingsSnapshot(from device: DiscoveredDevice) async -> PCSettingsSnapshot? {
        guard let data = await authorizedGET(path: "/settings-snapshot", from: device, timeout: 8),
              let decoded = try? JSONDecoder().decode(PCSettingsSnapshotResponse.self, from: data) else {
            return nil
        }
        return decoded.ok ? decoded.snapshot : nil
    }

    func fetchAccountsSnapshot(from device: DiscoveredDevice) async -> PCAccountsSnapshotResponse? {
        guard let data = await authorizedGET(path: "/accounts-snapshot", from: device, timeout: 8),
              let decoded = try? JSONDecoder().decode(PCAccountsSnapshotResponse.self, from: data) else {
            return nil
        }
        return decoded.ok ? decoded : nil
    }

    func fetchTabsSnapshot(from device: DiscoveredDevice) async -> TabsSnapshotResponse? {
        guard let data = await authorizedGET(path: "/tabs-snapshot", from: device, timeout: 8),
              let decoded = try? JSONDecoder().decode(TabsSnapshotResponse.self, from: data) else {
            return nil
        }
        return decoded.ok ? decoded : nil
    }

    func fetchDeviceExport(from device: DiscoveredDevice) async -> DeviceExportResponse? {
        guard let data = await authorizedGET(path: "/device-export", from: device, timeout: 12),
              let decoded = try? JSONDecoder().decode(DeviceExportResponse.self, from: data) else {
            return nil
        }
        return decoded.ok ? decoded : nil
    }

    nonisolated static func localIPv4Address() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var wifiAddress: String?
        var otherEnAddress: String?
        var fallbackAddress: String?

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let interface = current.pointee
            let flags = Int32(interface.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isRunning = (flags & IFF_RUNNING) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0

            if isUp && isRunning && !isLoopback,
               let addr = interface.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_INET) {
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let res = getnameinfo(
                    addr,
                    socklen_t(addr.pointee.sa_len),
                    &hostname,
                    socklen_t(hostname.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                )
                if res == 0 {
                    let ip = String(cString: hostname)
                    if !ip.isEmpty && !ip.hasPrefix("127.") && !ip.hasPrefix("169.254.") {
                        let name = String(cString: interface.ifa_name)
                        if name == "en0" {
                            wifiAddress = ip
                        } else if name.hasPrefix("en"), otherEnAddress == nil {
                            otherEnAddress = ip
                        } else if fallbackAddress == nil {
                            fallbackAddress = ip
                        }
                    }
                }
            }
            ptr = interface.ifa_next
        }
        return wifiAddress ?? otherEnAddress ?? fallbackAddress
    }

    nonisolated static func buildPairingURI(
        host: String,
        port: Int,
        name: String,
        platform: String,
        token: String
    ) -> String? {
        let cleanHost = cleanHostString(host).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanHost.isEmpty, port > 0 && port <= 65535 else { return nil }
        var components = URLComponents()
        components.scheme = "parrotweb-pair"
        components.host = cleanHost
        components.port = port
        components.queryItems = [
            URLQueryItem(name: "name", value: name),
            URLQueryItem(name: "platform", value: platform),
            URLQueryItem(name: "token", value: token)
        ]
        return components.string
    }

    var localIPAddress: String? {
        Self.localIPv4Address()
    }

    var pairingURI: String? {
        guard let ip = Self.localIPv4Address() else { return nil }
        let port = Int(listeningPort > 0 ? listeningPort : Self.defaultHTTPPort)
        return Self.buildPairingURI(
            host: ip,
            port: port,
            name: deviceName,
            platform: devicePlatform,
            token: pairingToken
        )
    }

    nonisolated static func parsePairingURI(_ raw: String) -> DiscoveredDevice? {
        guard let components = URLComponents(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              components.scheme?.lowercased() == "parrotweb-pair",
              let host = components.host, !host.isEmpty,
              let port = components.port, port > 0 else {
            return nil
        }
        let items = components.queryItems ?? []
        let name = items.first(where: { $0.name == "name" })?.value ?? host
        let token = items.first(where: { $0.name == "token" })?.value ?? ""
        let platform = items.first(where: { $0.name == "platform" })?.value ?? "PC"
        return DiscoveredDevice(
            id: "pair-\(host):\(port)",
            name: name,
            platform: platform,
            host: host,
            port: port,
            token: token
        )
    }

    nonisolated static func parseIncomingHTTPRequest(_ data: Data) -> SendTabPayload? {
        guard let raw = String(data: data, encoding: .utf8),
              let range = raw.range(of: "\r\n\r\n") else {
            return nil
        }
        let bodyString = String(raw[range.upperBound...])
        guard let bodyData = bodyString.data(using: .utf8),
              let payload = try? JSONDecoder().decode(SendTabPayload.self, from: bodyData),
              let parsedURL = URL(string: payload.url),
              let scheme = parsedURL.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return nil
        }
        return payload
    }

    // MARK: - Private Network Setup

    private func startHTTPListener() {
        let params = NWParameters.tcp
        params.includePeerToPeer = true
        params.allowLocalEndpointReuse = true

        let fixedPort = NWEndpoint.Port(rawValue: Self.defaultHTTPPort)
        let listener: NWListener
        if let fixedPort, let fixedListener = try? NWListener(using: params, on: fixedPort) {
            listener = fixedListener
        } else if let fallbackListener = try? NWListener(using: params) {
            listener = fallbackListener
        } else {
            return
        }

        refreshCachedHealthData()

        listener.service = NWListener.Service(
            name: deviceName,
            type: Self.bonjourServiceType,
            txtRecord: NWTXTRecord([
                "id": deviceId,
                "name": deviceName,
                "platform": devicePlatform,
                "token": pairingToken
            ])
        )
        listener.stateUpdateHandler = { [weak self] state in
            if case .ready = state, let port = listener.port?.rawValue {
                Task { @MainActor in
                    self?.listeningPort = port
                    self?.refreshCachedHealthData()
                }
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.handleIncomingHTTPConnection(connection)
        }
        listener.start(queue: queue)
        self.httpListener = listener
    }

    nonisolated private func sendHTTPAndClose(_ connection: NWConnection, data: Data) {
        connection.send(content: data, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    nonisolated private func handleIncomingHTTPConnection(_ connection: NWConnection) {
        let q = self.queue
        connection.start(queue: q)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, _, _ in
            guard let self else {
                connection.cancel()
                return
            }
            guard let data, let raw = String(data: data, encoding: .utf8) else {
                let bad = "HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                self.sendHTTPAndClose(connection, data: Data(bad.utf8))
                return
            }

            var remoteHost: String?
            if case .hostPort(let host, _) = connection.endpoint {
                remoteHost = Self.cleanHostString("\(host)")
            }

            if raw.hasPrefix("GET /health") {
                self.cacheLock.lock()
                let healthData = self.cachedHealthData
                self.cacheLock.unlock()
                let head = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nCache-Control: no-store\r\nContent-Length: \(healthData.count)\r\nConnection: close\r\n\r\n"
                var resp = Data(head.utf8)
                resp.append(healthData)
                self.sendHTTPAndClose(connection, data: resp)
                return
            }

            if raw.hasPrefix("GET /tabs-snapshot") || raw.hasPrefix("GET /device-export") {
                self.cacheLock.lock()
                let bodyData = raw.hasPrefix("GET /tabs-snapshot")
                    ? self.cachedTabsSnapshotData
                    : self.cachedDeviceExportData
                self.cacheLock.unlock()
                let head = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nCache-Control: no-store\r\nContent-Length: \(bodyData.count)\r\nConnection: close\r\n\r\n"
                var resp = Data(head.utf8)
                resp.append(bodyData)
                self.sendHTTPAndClose(connection, data: resp)
                return
            }

            if raw.hasPrefix("POST /pair") {
                self.cacheLock.lock()
                let healthData = self.cachedHealthData
                self.cacheLock.unlock()
                let head = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(healthData.count)\r\nConnection: close\r\n\r\n"
                var resp = Data(head.utf8)
                resp.append(healthData)
                self.sendHTTPAndClose(connection, data: resp)
                if let range = raw.range(of: "\r\n\r\n"),
                   let bodyData = String(raw[range.upperBound...]).data(using: .utf8),
                   let obj = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any],
                   let senderName = obj["senderName"] as? String {
                    let senderPort = obj["senderPort"] as? Int
                    let senderPlatform = obj["senderPlatform"] as? String
                    let senderToken = obj["senderToken"] as? String
                    let senderId = obj["senderDeviceId"] as? String
                    Task { @MainActor in
                        self.updatePeerName(
                            deviceId: senderId,
                            host: remoteHost,
                            port: senderPort,
                            name: senderName,
                            platform: senderPlatform,
                            token: senderToken
                        )
                    }
                }
                return
            }

            guard let payload = Self.parseIncomingHTTPRequest(data),
                  let url = URL(string: payload.url) else {
                let bad = "HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                self.sendHTTPAndClose(connection, data: Data(bad.utf8))
                return
            }

            let ok = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: 11\r\nConnection: close\r\n\r\n{\"ok\":true}"
            self.sendHTTPAndClose(connection, data: Data(ok.utf8))

            Task { @MainActor in
                self.updatePeerName(
                    deviceId: payload.senderDeviceId,
                    host: remoteHost,
                    port: payload.senderPort,
                    name: payload.senderName,
                    platform: payload.senderPlatform,
                    token: payload.senderToken
                )
                self.incomingTab = IncomingTabEvent(
                    url: url,
                    title: payload.title,
                    senderName: payload.senderName
                )
            }
        }
    }

    private func startUDPListener() {
        do {
            let params = NWParameters.udp
            params.allowLocalEndpointReuse = true
            guard let port = NWEndpoint.Port(rawValue: Self.discoveryUDPPort) else { return }
            let listener = try NWListener(using: params, on: port)
            listener.newConnectionHandler = { [weak self] connection in
                connection.start(queue: self?.queue ?? .global())
                connection.receiveMessage { data, _, _, _ in
                    defer { connection.cancel() }
                    guard let data,
                          let beacon = try? JSONDecoder().decode(SendTabBeacon.self, from: data),
                          beacon.type == "parrotweb-send-tab-beacon" else { return }

                    var remoteHost: String?
                    if case .hostPort(let host, _) = connection.endpoint {
                        remoteHost = Self.cleanHostString("\(host)")
                    }
                    guard let host = remoteHost, !host.isEmpty else { return }
                    Task { @MainActor in
                        self?.recordDiscoveredBeacon(beacon, host: host)
                    }
                }
            }
            listener.start(queue: queue)
            self.udpListener = listener
        } catch {
            // UDP discovery listener optional
        }
    }

    private func startBonjourBrowser() {
        let params = NWParameters()
        params.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: Self.bonjourServiceType, domain: nil), using: params)
        let localId = self.deviceId
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            for result in results {
                if case .service(let name, _, _, _) = result.endpoint {
                    var id = name
                    var platform = "Device"
                    var token = ""
                    if case .bonjour(let record) = result.metadata {
                        id = record["id"] ?? name
                        platform = record["platform"] ?? "Device"
                        token = record["token"] ?? ""
                    }
                    self?.resolveBonjourEndpoint(result.endpoint, id: id, localDeviceId: localId, name: name, platform: platform, token: token)
                }
            }
        }
        browser.start(queue: queue)
        self.bonjourBrowser = browser
    }

    nonisolated private func resolveBonjourEndpoint(_ endpoint: NWEndpoint, id: String, localDeviceId: String, name: String, platform: String, token: String) {
        guard id != localDeviceId else { return }
        let conn = NWConnection(to: endpoint, using: .tcp)
        conn.stateUpdateHandler = { [weak self] state in
            if case .ready = state {
                if let remote = conn.currentPath?.remoteEndpoint,
                   case .hostPort(let host, let port) = remote {
                    let clean = Self.cleanHostString("\(host)")
                    Task { @MainActor in
                        self?.upsertDiscovered(
                            DiscoveredDevice(
                                id: id,
                                name: name,
                                platform: platform,
                                host: clean,
                                port: Int(port.rawValue),
                                token: token
                            )
                        )
                    }
                }
                conn.cancel()
            } else if case .failed = state {
                conn.cancel()
            }
        }
        conn.start(queue: self.queue)
    }

    private func startBeaconBroadcast() {
        beaconTimer?.invalidate()
        beaconTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.broadcastBeacon()
            }
        }
    }

    private func startPendingTabPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.pollPairedDevicesForPendingTabs()
            }
        }
    }

    private func pollPairedDevicesForPendingTabs() async {
        let targets = allDevices
        guard !targets.isEmpty else { return }
        for device in targets {
            guard let url = URL(string: "http://\(device.host):\(device.port)/pending-tabs") else { continue }
            var req = URLRequest(url: url)
            req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            req.timeoutInterval = 2.0
            if !device.token.isEmpty {
                req.setValue(device.token, forHTTPHeaderField: "X-Parrot-Token")
            }
            guard let (data, response) = try? await URLSession.shared.data(for: req),
                  let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tabs = root["tabs"] as? [[String: Any]],
                  let first = tabs.first,
                  let urlStr = first["url"] as? String,
                  let parsedURL = URL(string: urlStr) else { continue }

            let title = (first["title"] as? String) ?? urlStr
            let senderName = (first["senderName"] as? String) ?? device.name
            updatePeerName(deviceId: device.id, host: device.host, port: device.port, name: senderName, platform: nil, token: nil)
            self.incomingTab = IncomingTabEvent(url: parsedURL, title: title, senderName: senderName)
            break
        }
    }

    private func broadcastBeacon() {
        guard listeningPort > 0 else { return }
        let beacon = SendTabBeacon(
            type: "parrotweb-send-tab-beacon",
            deviceId: deviceId,
            name: deviceName,
            platform: devicePlatform,
            port: Int(listeningPort),
            token: pairingToken
        )
        guard let data = try? JSONEncoder().encode(beacon),
              let port = NWEndpoint.Port(rawValue: Self.discoveryUDPPort) else { return }

        let connection = NWConnection(host: NWEndpoint.Host("255.255.255.255"), port: port, using: .udp)
        connection.stateUpdateHandler = { state in
            if case .ready = state {
                connection.send(content: data, completion: .contentProcessed { _ in
                    connection.cancel()
                })
            } else if case .failed = state {
                connection.cancel()
            }
        }
        connection.start(queue: queue)
    }

    private func recordDiscoveredBeacon(_ beacon: SendTabBeacon, host: String) {
        guard beacon.deviceId != deviceId else { return }
        upsertDiscovered(
            DiscoveredDevice(
                id: beacon.deviceId,
                name: beacon.name,
                platform: beacon.platform,
                host: host,
                port: beacon.port,
                token: beacon.token
            )
        )
    }

    private func upsertDiscovered(_ device: DiscoveredDevice) {
        var list = discoveredDevices
        if let idx = list.firstIndex(where: { $0.id == device.id || ($0.host == device.host && $0.port == device.port) }) {
            list[idx] = device
        } else {
            list.append(device)
        }
        let cutoff = Date().addingTimeInterval(-45)
        discoveredDevices = list.filter { $0.lastSeen > cutoff }
        updatePeerName(
            deviceId: device.id,
            host: device.host,
            port: device.port,
            name: device.name,
            platform: device.platform,
            token: device.token
        )
    }

    nonisolated private static func cleanHostString(_ raw: String) -> String {
        raw.components(separatedBy: "%").first ?? raw
    }
}
