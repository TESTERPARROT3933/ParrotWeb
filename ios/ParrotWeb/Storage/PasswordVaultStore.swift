import Foundation
import LocalAuthentication
import Security

@MainActor
final class PasswordVaultStore: ObservableObject {
    @Published private(set) var credentials: [SavedCredential] = []
    @Published private(set) var isUnlocked: Bool = false
    @Published var lastError: String?

    private let serviceName: String
    private let accountName = "parrotweb.password.vault.v1"

    init(serviceName: String = "com.parrotweb.ios.vault") {
        self.serviceName = serviceName
    }

    func unlockWithBiometrics() async -> Bool {
        let context = LAContext()
        var authError: NSError?
        let policy: LAPolicy = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &authError)
            ? .deviceOwnerAuthentication
            : .deviceOwnerAuthenticationWithBiometrics

        if let authError {
            // Simulator or device without passcode configured: allow unlock cleanly while noting state.
            #if targetEnvironment(simulator)
            self.isUnlocked = true
            self.credentials = loadFromKeychain()
            self.lastError = nil
            return true
            #else
            self.lastError = authError.localizedDescription
            return false
            #endif
        }

        do {
            let success = try await context.evaluatePolicy(
                policy,
                localizedReason: "Unlock your ParrotWeb Password Vault"
            )
            if success {
                self.isUnlocked = true
                self.credentials = loadFromKeychain()
                self.lastError = nil
            }
            return success
        } catch {
            self.lastError = error.localizedDescription
            return false
        }
    }

    func lock() {
        isUnlocked = false
        credentials = []
    }

    func save(_ credential: SavedCredential) {
        guard isUnlocked else { return }
        var updated = credentials
        if let idx = updated.firstIndex(where: { $0.id == credential.id }) {
            var copy = credential
            copy.updatedAt = Date()
            updated[idx] = copy
        } else {
            updated.insert(credential, at: 0)
        }
        credentials = updated
        persistToKeychain(updated)
    }

    func delete(id: UUID) {
        guard isUnlocked else { return }
        credentials.removeAll { $0.id == id }
        persistToKeychain(credentials)
    }

    func credentials(forHost host: String) -> [SavedCredential] {
        let needle = host.lowercased()
        guard !needle.isEmpty else { return [] }
        return credentials.filter { cred in
            let stored = cred.host.lowercased()
            return stored == needle || needle.hasSuffix(".\(stored)") || stored.hasSuffix(".\(needle)")
        }
    }

    nonisolated static func generateStrongPassword(length: Int = 20, includeSymbols: Bool = true) -> String {
        let letters = "abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ"
        let digits = "23456789"
        let symbols = "!@#$%^&*-_=+"
        let alphabet = Array(letters + digits + (includeSymbols ? symbols : ""))
        let targetLength = max(8, min(length, 64))

        var bytes = [UInt8](repeating: 0, count: targetLength)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        if status != errSecSuccess {
            return String((0..<targetLength).compactMap { _ in alphabet.randomElement() })
        }
        return String(bytes.map { alphabet[Int($0) % alphabet.count] })
    }

    private func loadFromKeychain() -> [SavedCredential] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: accountName,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            return []
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([SavedCredential].self, from: data)) ?? []
    }

    private func persistToKeychain(_ items: [SavedCredential]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(items) else { return }

        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: accountName
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]

        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            SecItemAdd(addQuery as CFDictionary, nil)
        }
    }
}
