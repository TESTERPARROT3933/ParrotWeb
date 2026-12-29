import CommonCrypto
import Foundation
import Security
import SwiftUI
import UIKit

enum ParrotAccountProvider: String, Codable, CaseIterable, Identifiable {
    case parrot
    case google
    case local
    case guest

    var id: String { rawValue }

    var badgeTitle: String {
        switch self {
        case .parrot: return "ParrotWeb Account"
        case .google: return "Google Account"
        case .local: return "Local Profile"
        case .guest: return "Guest"
        }
    }

    var sfSymbol: String {
        switch self {
        case .parrot: return "person.crop.circle.fill"
        case .google: return "globe"
        case .local: return "person.circle"
        case .guest: return "person.fill.questionmark"
        }
    }
}

struct ParrotAccount: Codable, Identifiable, Equatable, Hashable {
    var id: String
    var name: String
    var email: String
    var handle: String
    var avatar: String
    var photoUrl: String
    var provider: String
    var accent: String
    var passwordHash: String
    var passwordSalt: String
    var hasPassword: Bool
    var createdAt: Double
    var lastUsedAt: Double
    var syncedFromPC: Bool?

    var providerEnum: ParrotAccountProvider {
        ParrotAccountProvider(rawValue: provider.lowercased()) ?? .local
    }

    var accentColor: Color {
        Color(hex: accent.isEmpty ? "#10B981" : accent)
    }

    var displaySubtitle: String {
        if !handle.isEmpty { return handle }
        if !email.isEmpty { return email }
        return providerEnum.badgeTitle
    }

    var initials: String {
        Self.makeInitials(from: name)
    }

    var decodedPhotoImage: UIImage? {
        guard photoUrl.lowercased().hasPrefix("data:image/"),
              let commaRange = photoUrl.range(of: ",") else {
            return nil
        }
        let b64 = String(photoUrl[commaRange.upperBound...])
        guard let data = Data(base64Encoded: b64) else { return nil }
        return UIImage(data: data)
    }

    static func makeInitials(from name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "P" }
        let parts = trimmed.split(whereSeparator: { $0.isWhitespace })
        if parts.count >= 2, let a = parts[0].first, let b = parts[parts.count - 1].first {
            return "\(a)\(b)".uppercased()
        }
        return String(trimmed.prefix(2)).uppercased()
    }

    static func sanitizeHandleOrEmail(_ raw: String, fallbackName: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            let allowed = fallbackName.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "." || $0 == "_" || $0 == "-" }
            let slug = allowed.isEmpty ? "user" : String(allowed.prefix(24))
            return "@\(slug)"
        }
        if trimmed.contains("@") && !trimmed.hasPrefix("@") {
            return String(trimmed.lowercased().prefix(96))
        }
        let clean = trimmed.drop(while: { $0 == "@" }).filter { !$0.isWhitespace }
        return clean.isEmpty ? "@user" : "@\(String(clean.lowercased().prefix(40)))"
    }

    static func makeDefaultLocal() -> ParrotAccount {
        let now = Date().timeIntervalSince1970 * 1000
        return ParrotAccount(
            id: "acct_default",
            name: "Parrot User",
            email: "local@parrotweb",
            handle: "",
            avatar: "parrot",
            photoUrl: "",
            provider: ParrotAccountProvider.local.rawValue,
            accent: "#10B981",
            passwordHash: "",
            passwordSalt: "",
            hasPassword: false,
            createdAt: now,
            lastUsedAt: now,
            syncedFromPC: false
        )
    }

    static func makeGuest() -> ParrotAccount {
        let now = Date().timeIntervalSince1970 * 1000
        return ParrotAccount(
            id: "acct_guest",
            name: "Guest",
            email: "guest@parrotweb",
            handle: "@guest",
            avatar: "G",
            photoUrl: "",
            provider: ParrotAccountProvider.guest.rawValue,
            accent: "#8B5CF6",
            passwordHash: "",
            passwordSalt: "",
            hasPassword: false,
            createdAt: now,
            lastUsedAt: now,
            syncedFromPC: false
        )
    }
}

struct PCAccountsSnapshotResponse: Codable {
    var ok: Bool
    var activeId: String?
    var profiles: [ParrotAccount]?
}

struct PersistedAccountState: Codable, Equatable {
    var activeId: String
    var isGuest: Bool
    var lockedId: String
    var profiles: [ParrotAccount]
}

/// Cryptographically identical to PC ParrotWeb's `hashAccountPassword` / `verifyAccountPassword`
/// (PBKDF2-HMAC-SHA256, 100,000 iterations, 32-byte key, hex-encoded salt & hash).
enum ParrotPasswordHasher {
    static let iterations: UInt32 = 100_000
    static let keyLength: Int = 32

    static func randomSaltHex(byteCount: Int = 16) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        _ = SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    static func hexToData(_ hex: String) -> Data {
        let cleaned = hex.filter { $0.isHexDigit }
        var data = Data(capacity: cleaned.count / 2)
        var idx = cleaned.startIndex
        while idx < cleaned.endIndex {
            let next = cleaned.index(idx, offsetBy: 2, limitedBy: cleaned.endIndex) ?? cleaned.endIndex
            if next > idx, let byte = UInt8(cleaned[idx..<next], radix: 16) {
                data.append(byte)
            }
            idx = next
        }
        return data
    }

    static func hashPassword(_ password: String, saltHex: String = "") -> (hash: String, salt: String) {
        guard !password.isEmpty else { return ("", "") }
        let salt = saltHex.isEmpty ? randomSaltHex(byteCount: 16) : saltHex
        let saltData = hexToData(salt)
        let passwordData = Array(password.utf8)
        var derived = [UInt8](repeating: 0, count: keyLength)

        let status = saltData.withUnsafeBytes { saltPtr -> Int32 in
            guard let saltBase = saltPtr.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
                return Int32(kCCParamError)
            }
            return CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                password,
                passwordData.count,
                saltBase,
                saltData.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                iterations,
                &derived,
                keyLength
            )
        }
        guard status == kCCSuccess else { return ("", "") }
        let hashHex = derived.map { String(format: "%02x", $0) }.joined()
        return (hashHex, salt)
    }

    static func verifyPassword(_ candidate: String, hash: String, salt: String) -> Bool {
        guard !hash.isEmpty && !salt.isEmpty else { return true }
        guard !candidate.isEmpty else { return false }
        let computed = hashPassword(candidate, saltHex: salt).hash
        let a = Array(computed.utf8)
        let b = Array(hash.lowercased().utf8)
        guard a.count == b.count && !a.isEmpty else { return false }
        var diff: UInt8 = 0
        for i in 0..<a.count {
            diff |= a[i] ^ b[i]
        }
        return diff == 0
    }
}
