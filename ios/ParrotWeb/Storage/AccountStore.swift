import Foundation
import SwiftUI
import UIKit

@MainActor
final class AccountStore: ObservableObject {
    @Published private(set) var profiles: [ParrotAccount] = []
    @Published var activeAccountID: String = "acct_default"
    @Published var isGuest: Bool = false
    @Published var lockedAccountID: String = ""

    private let fileURL: URL

    var activeAccount: ParrotAccount {
        if isGuest { return .makeGuest() }
        return profiles.first(where: { $0.id == activeAccountID }) ?? profiles.first ?? .makeDefaultLocal()
    }

    var isActiveAccountLocked: Bool {
        !isGuest && !lockedAccountID.isEmpty && lockedAccountID == activeAccount.id && activeAccount.hasPassword
    }

    init(baseDirectory: URL? = nil) {
        let dir: URL
        if let baseDirectory {
            dir = baseDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            dir = appSupport.appendingPathComponent("ParrotWeb", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("accounts.json")
        load()
    }

    private func load() {
        if let data = try? Data(contentsOf: fileURL),
           let state = try? JSONDecoder().decode(PersistedAccountState.self, from: data),
           !state.profiles.isEmpty {
            self.profiles = state.profiles
            self.activeAccountID = state.profiles.contains(where: { $0.id == state.activeId }) ? state.activeId : state.profiles[0].id
            self.isGuest = state.isGuest
            self.lockedAccountID = state.lockedId
        } else {
            let def = ParrotAccount.makeDefaultLocal()
            self.profiles = [def]
            self.activeAccountID = def.id
            self.isGuest = false
            self.lockedAccountID = ""
            save()
        }
    }

    private func save() {
        let state = PersistedAccountState(
            activeId: activeAccountID,
            isGuest: isGuest,
            lockedId: lockedAccountID,
            profiles: profiles
        )
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: fileURL, options: [.atomic])
        }
    }

    @discardableResult
    func createAccount(
        name: String,
        emailOrHandle: String,
        password: String = "",
        accentHex: String = "#10B981",
        photoData: Data? = nil
    ) -> Result<ParrotAccount, AccountError> {
        let cleanName = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48))
        guard !cleanName.isEmpty else { return .failure(.nameRequired) }
        if !password.isEmpty && password.count < 4 {
            return .failure(.passwordTooShort)
        }
        let handle = ParrotAccount.sanitizeHandleOrEmail(emailOrHandle, fallbackName: cleanName)
        if profiles.contains(where: {
            $0.provider == ParrotAccountProvider.parrot.rawValue
                && ($0.handle.caseInsensitiveCompare(handle) == .orderedSame
                    || $0.email.caseInsensitiveCompare(handle) == .orderedSame)
        }) {
            return .failure(.accountExists)
        }

        let hashed = ParrotPasswordHasher.hashPassword(password)
        let photoUrl = Self.encodeAvatarPhotoData(photoData)
        let now = Date().timeIntervalSince1970 * 1000
        let created = ParrotAccount(
            id: "parrot_\(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12).lowercased())",
            name: cleanName,
            email: handle,
            handle: handle,
            avatar: ParrotAccount.makeInitials(from: cleanName),
            photoUrl: photoUrl,
            provider: ParrotAccountProvider.parrot.rawValue,
            accent: accentHex.hasPrefix("#") ? accentHex : "#10B981",
            passwordHash: hashed.hash,
            passwordSalt: hashed.salt,
            hasPassword: !hashed.hash.isEmpty,
            createdAt: now,
            lastUsedAt: now,
            syncedFromPC: false
        )

        if profiles.count == 1 && profiles[0].id == "acct_default" && profiles[0].provider == "local" && profiles[0].name == "Parrot User" {
            profiles = [created]
        } else {
            profiles.append(created)
        }
        activeAccountID = created.id
        isGuest = false
        lockedAccountID = ""
        save()
        return .success(created)
    }

    @discardableResult
    func updateAccount(
        id: String,
        name: String? = nil,
        emailOrHandle: String? = nil,
        accentHex: String? = nil,
        newPassword: String? = nil,
        removePassword: Bool = false,
        photoData: Data? = nil
    ) -> Bool {
        guard let idx = profiles.firstIndex(where: { $0.id == id }) else { return false }
        if let name {
            let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48))
            if !clean.isEmpty {
                profiles[idx].name = clean
                if profiles[idx].avatar.count <= 2 {
                    profiles[idx].avatar = ParrotAccount.makeInitials(from: clean)
                }
            }
        }
        if let emailOrHandle {
            let sanitized = ParrotAccount.sanitizeHandleOrEmail(emailOrHandle, fallbackName: profiles[idx].name)
            profiles[idx].handle = sanitized
            profiles[idx].email = sanitized
        }
        if let accentHex, accentHex.hasPrefix("#") && accentHex.count >= 7 {
            profiles[idx].accent = accentHex
        }
        if removePassword {
            profiles[idx].passwordHash = ""
            profiles[idx].passwordSalt = ""
            profiles[idx].hasPassword = false
            if lockedAccountID == id { lockedAccountID = "" }
        } else if let newPassword, newPassword.count >= 4 {
            let hashed = ParrotPasswordHasher.hashPassword(newPassword)
            profiles[idx].passwordHash = hashed.hash
            profiles[idx].passwordSalt = hashed.salt
            profiles[idx].hasPassword = !hashed.hash.isEmpty
        }
        if let photoData {
            profiles[idx].photoUrl = Self.encodeAvatarPhotoData(photoData)
        }
        profiles[idx].lastUsedAt = Date().timeIntervalSince1970 * 1000
        save()
        return true
    }

    @discardableResult
    func switchAccount(to id: String, password: String? = nil) -> Result<ParrotAccount, AccountError> {
        guard let idx = profiles.firstIndex(where: { $0.id == id }) else {
            return .failure(.notFound)
        }
        let target = profiles[idx]
        if target.hasPassword && (activeAccountID != target.id || lockedAccountID == target.id) {
            guard let pw = password,
                  ParrotPasswordHasher.verifyPassword(pw, hash: target.passwordHash, salt: target.passwordSalt) else {
                return .failure(.invalidPassword)
            }
        }
        profiles[idx].lastUsedAt = Date().timeIntervalSince1970 * 1000
        activeAccountID = target.id
        isGuest = false
        if lockedAccountID == target.id { lockedAccountID = "" }
        save()
        return .success(profiles[idx])
    }

    func enterGuestMode() {
        isGuest = true
        save()
    }

    func lockActiveAccount() {
        guard !isGuest, activeAccount.hasPassword else { return }
        lockedAccountID = activeAccount.id
        save()
    }

    @discardableResult
    func unlockActiveAccount(password: String) -> Bool {
        guard ParrotPasswordHasher.verifyPassword(password, hash: activeAccount.passwordHash, salt: activeAccount.passwordSalt) else {
            return false
        }
        lockedAccountID = ""
        save()
        return true
    }

    func deleteAccount(id: String) {
        profiles.removeAll { $0.id == id }
        if profiles.isEmpty {
            profiles = [.makeDefaultLocal()]
        }
        if activeAccountID == id {
            activeAccountID = profiles[0].id
            isGuest = false
        }
        if lockedAccountID == id {
            lockedAccountID = ""
        }
        save()
    }

    /// Sign into a PC ParrotWeb account (verifying PC's exact PBKDF2-SHA256 password if protected).
    @discardableResult
    func signInWithPCAccount(_ pcAccount: ParrotAccount, password: String? = nil) -> Result<ParrotAccount, AccountError> {
        if pcAccount.hasPassword && !pcAccount.passwordHash.isEmpty && !pcAccount.passwordSalt.isEmpty {
            guard let pw = password,
                  ParrotPasswordHasher.verifyPassword(pw, hash: pcAccount.passwordHash, salt: pcAccount.passwordSalt) else {
                return .failure(.invalidPassword)
            }
        }
        var imported = pcAccount
        imported.syncedFromPC = true
        imported.lastUsedAt = Date().timeIntervalSince1970 * 1000

        if let existingIdx = profiles.firstIndex(where: { $0.id == imported.id }) {
            profiles[existingIdx] = imported
        } else if profiles.count == 1 && profiles[0].id == "acct_default" && profiles[0].provider == "local" && profiles[0].name == "Parrot User" {
            profiles = [imported]
        } else {
            profiles.append(imported)
        }

        activeAccountID = imported.id
        isGuest = false
        lockedAccountID = ""
        save()
        return .success(imported)
    }

    func exportAccountJSON(id: String) -> Data? {
        guard let account = profiles.first(where: { $0.id == id }) else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(account)
    }

    @discardableResult
    func importAccountJSON(_ data: Data, password: String? = nil) -> Result<ParrotAccount, AccountError> {
        if let single = try? JSONDecoder().decode(ParrotAccount.self, from: data) {
            return signInWithPCAccount(single, password: password)
        }
        if let state = try? JSONDecoder().decode(PersistedAccountState.self, from: data),
           let first = state.profiles.first(where: { $0.id == state.activeId }) ?? state.profiles.first {
            return signInWithPCAccount(first, password: password)
        }
        return .failure(.invalidFormat)
    }

    private static func encodeAvatarPhotoData(_ data: Data?) -> String {
        guard let data, let image = UIImage(data: data) else { return "" }
        let targetSide: CGFloat = 160
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: targetSide, height: targetSide))
        let resized = renderer.image { _ in
            let scale = max(targetSide / image.size.width, targetSide / image.size.height)
            let w = image.size.width * scale
            let h = image.size.height * scale
            image.draw(in: CGRect(x: (targetSide - w) / 2, y: (targetSide - h) / 2, width: w, height: h))
        }
        guard let jpeg = resized.jpegData(compressionQuality: 0.82) else { return "" }
        return "data:image/jpeg;base64,\(jpeg.base64EncodedString())"
    }
}

enum AccountError: LocalizedError, Equatable {
    case nameRequired
    case passwordTooShort
    case accountExists
    case invalidPassword
    case notFound
    case invalidFormat

    var errorDescription: String? {
        switch self {
        case .nameRequired: return "Please enter a display name."
        case .passwordTooShort: return "Password must be at least 4 characters."
        case .accountExists: return "An account with this handle already exists."
        case .invalidPassword: return "Incorrect account password."
        case .notFound: return "Account not found."
        case .invalidFormat: return "Invalid ParrotWeb account file."
        }
    }
}
