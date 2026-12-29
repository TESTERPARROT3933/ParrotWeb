import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct AccountAvatarView: View {
    let account: ParrotAccount
    var size: CGFloat = 30

    var body: some View {
        ZStack {
            if let uiImage = account.decodedPhotoImage {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else if let remoteURL = URL(string: account.photoUrl),
                      let scheme = remoteURL.scheme?.lowercased(),
                      scheme == "http" || scheme == "https" {
                AsyncImage(url: remoteURL) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFill()
                    } else {
                        fallbackCircle
                    }
                }
            } else {
                fallbackCircle
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(
            Circle().stroke(account.accentColor, lineWidth: size >= 36 ? 2 : 1.5)
        )
    }

    private var fallbackCircle: some View {
        ZStack {
            Circle().fill(account.accentColor.opacity(0.22))
            if account.providerEnum == .guest {
                Image(systemName: "person.fill.questionmark")
                    .font(.system(size: size * 0.44, weight: .semibold))
                    .foregroundStyle(account.accentColor)
            } else {
                Text(account.initials)
                    .font(.system(size: size * 0.4, weight: .bold))
                    .foregroundStyle(account.accentColor)
            }
        }
    }
}

struct AccountLockOverlayView: View {
    @ObservedObject var store: AccountStore
    @State private var passwordInput: String = ""
    @State private var errorText: String?

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                AccountAvatarView(account: store.activeAccount, size: 74)

                VStack(spacing: 4) {
                    Text(store.activeAccount.name)
                        .font(.title2.weight(.bold))
                    Text("Account Locked")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                SecureField("Enter Account Password", text: $passwordInput)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 280)
                    .submitLabel(.go)
                    .onSubmit { attemptUnlock() }

                if let errorText {
                    Text(errorText)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                HStack(spacing: 12) {
                    Button("Use Guest") {
                        store.enterGuestMode()
                    }
                    .buttonStyle(.bordered)

                    Button("Unlock") {
                        attemptUnlock()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(store.activeAccount.accentColor)
                }
            }
            .padding(28)
            .liquidGlass(cornerRadius: 24, tint: store.activeAccount.accentColor, tintOpacity: 0.08)
            .padding(24)
        }
    }

    private func attemptUnlock() {
        if store.unlockActiveAccount(password: passwordInput) {
            passwordInput = ""
            errorText = nil
        } else {
            errorText = "Incorrect password"
        }
    }
}

struct AccountSheet: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var store: AccountStore
    @ObservedObject var sendTabService: SendTabService
    @Environment(\.dismiss) private var dismiss

    @State private var pcAccounts: [ParrotAccount] = []
    @State private var isLoadingPCID: String?
    @State private var pcStatusMessage: String?

    @State private var showingCreateForm: Bool = false
    @State private var newName: String = ""
    @State private var newHandle: String = ""
    @State private var newPassword: String = ""
    @State private var newAccent: AccentPreset = .green
    @State private var newPhotoItem: PhotosPickerItem?
    @State private var newPhotoData: Data?
    @State private var formError: String?

    @State private var pendingPasswordAccount: ParrotAccount?
    @State private var pendingPasswordIsFromPC: Bool = false
    @State private var passwordPromptInput: String = ""
    @State private var passwordPromptError: String?

    @State private var showImportPicker: Bool = false

    var body: some View {
        NavigationStack {
            List {
                activeAccountSection
                pcAccountSignInSection
                switchAccountSection
                createAndImportSection
            }
            .navigationTitle("ParrotWeb Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showingCreateForm) {
                createAccountSheet
            }
            .alert(
                "Password for \(pendingPasswordAccount?.name ?? "Account")",
                isPresented: Binding(
                    get: { pendingPasswordAccount != nil },
                    set: { if !$0 { pendingPasswordAccount = nil; passwordPromptInput = ""; passwordPromptError = nil } }
                )
            ) {
                SecureField("Account Password", text: $passwordPromptInput)
                Button("Cancel", role: .cancel) {
                    pendingPasswordAccount = nil
                    passwordPromptInput = ""
                }
                Button("Sign In") {
                    confirmPasswordSignIn()
                }
            } message: {
                Text(passwordPromptError ?? "Enter your ParrotWeb account password (same password as PC).")
            }
            .fileImporter(
                isPresented: $showImportPicker,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    let granted = url.startAccessingSecurityScopedResource()
                    defer { if granted { url.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: url) {
                        switch store.importAccountJSON(data) {
                        case .success(let acct):
                            model.showToast("Signed in as \(acct.name)")
                        case .failure(let err):
                            model.showToast(err.localizedDescription)
                        }
                    }
                }
            }
        }
    }

    private var activeAccountSection: some View {
        let active = store.activeAccount
        return Section("Active Account") {
            HStack(spacing: 14) {
                AccountAvatarView(account: active, size: 52)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(active.name)
                            .font(.headline)
                        if active.syncedFromPC == true {
                            Text("PC")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(active.accentColor.opacity(0.18), in: Capsule())
                                .foregroundStyle(active.accentColor)
                        }
                    }
                    Text(active.displaySubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(active.providerEnum.badgeTitle)
                        .font(.caption2)
                        .foregroundStyle(active.accentColor)
                }
                Spacer()
            }
            .padding(.vertical, 4)

            if !store.isGuest && active.hasPassword {
                Button {
                    store.lockActiveAccount()
                    dismiss()
                } label: {
                    Label("Lock Account", systemImage: "lock")
                }
            }

            if !store.isGuest {
                Button {
                    exportActiveAccount()
                } label: {
                    Label("Export Account JSON", systemImage: "square.and.arrow.up")
                }
            }
        }
    }

    private var pcAccountSignInSection: some View {
        Section("Use PC ParrotWeb Account (Same Wi-Fi)") {
            if sendTabService.allDevices.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("No paired PCs detected yet.")
                        .font(.subheadline.weight(.medium))
                    Text("Open ParrotWeb on your PC on the same Wi-Fi, or pair via QR code in Send Tab to sign in with your PC account.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } else {
                ForEach(sendTabService.allDevices) { device in
                    Button {
                        loadAccountsFromPC(device)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: device.sfSymbol)
                                .foregroundStyle(model.settings.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(device.name)
                                    .foregroundStyle(.primary)
                                Text("\(device.host):\(device.port)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if isLoadingPCID == device.id {
                                ProgressView()
                            } else {
                                Text("Fetch Accounts")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(model.settings.accentColor)
                            }
                        }
                    }
                    .disabled(isLoadingPCID != nil)
                }
            }

            if let pcStatusMessage {
                Text(pcStatusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ForEach(pcAccounts) { acct in
                Button {
                    if acct.hasPassword {
                        pendingPasswordAccount = acct
                        pendingPasswordIsFromPC = true
                        passwordPromptInput = ""
                        passwordPromptError = nil
                    } else {
                        if case .success(let signed) = store.signInWithPCAccount(acct) {
                            model.showToast("Signed in with PC account \(signed.name)")
                            dismiss()
                        }
                    }
                } label: {
                    HStack(spacing: 12) {
                        AccountAvatarView(account: acct, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(acct.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(acct.displaySubtitle)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if acct.hasPassword {
                            Image(systemName: "lock.fill")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text("Use")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(acct.accentColor)
                    }
                }
            }
        }
    }

    private var switchAccountSection: some View {
        Section("Switch Account") {
            ForEach(store.profiles) { acct in
                let isCurrent = !store.isGuest && store.activeAccountID == acct.id
                Button {
                    guard !isCurrent else { return }
                    if acct.hasPassword {
                        pendingPasswordAccount = acct
                        pendingPasswordIsFromPC = false
                        passwordPromptInput = ""
                        passwordPromptError = nil
                    } else if case .success(let switched) = store.switchAccount(to: acct.id) {
                        model.showToast("Switched to \(switched.name)")
                        dismiss()
                    }
                } label: {
                    HStack(spacing: 12) {
                        AccountAvatarView(account: acct, size: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(acct.name)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                            Text(acct.displaySubtitle)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if acct.hasPassword {
                            Image(systemName: "lock.fill")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        if isCurrent {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(acct.accentColor)
                        }
                    }
                }
                .swipeActions {
                    if store.profiles.count > 1 {
                        Button("Delete", role: .destructive) {
                            store.deleteAccount(id: acct.id)
                        }
                    }
                }
            }

            Button {
                store.enterGuestMode()
                model.showToast("Switched to Guest mode")
                dismiss()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "person.fill.questionmark")
                        .frame(width: 34, height: 34)
                        .background(Color.purple.opacity(0.16), in: Circle())
                        .foregroundStyle(.purple)
                    Text("Guest Mode")
                        .foregroundStyle(.primary)
                    Spacer()
                    if store.isGuest {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.purple)
                    }
                }
            }
        }
    }

    private var createAndImportSection: some View {
        Section("Manage Accounts") {
            Button {
                newName = ""
                newHandle = ""
                newPassword = ""
                newPhotoData = nil
                formError = nil
                showingCreateForm = true
            } label: {
                Label("Create New ParrotWeb Account", systemImage: "person.badge.plus")
            }

            Button {
                showImportPicker = true
            } label: {
                Label("Import Account JSON File", systemImage: "square.and.arrow.down")
            }
        }
    }

    private var createAccountSheet: some View {
        NavigationStack {
            Form {
                Section("Profile") {
                    TextField("Display Name", text: $newName)
                    TextField("@handle or email", text: $newHandle)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .environment(\.layoutDirection, .leftToRight)
                    SecureField("Password (optional, min 4 chars)", text: $newPassword)
                }

                Section("Appearance") {
                    Picker("Accent Color", selection: $newAccent) {
                        ForEach(AccentPreset.allCases) { preset in
                            HStack {
                                Circle().fill(preset.color).frame(width: 12, height: 12)
                                Text(preset.title)
                            }
                            .tag(preset)
                        }
                    }

                    PhotosPicker(selection: $newPhotoItem, matching: .images) {
                        Label(newPhotoData == nil ? "Choose Profile Photo" : "Change Profile Photo", systemImage: "photo")
                    }
                }

                if let formError {
                    Section {
                        Text(formError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("New ParrotWeb Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { showingCreateForm = false }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Create") {
                        switch store.createAccount(
                            name: newName,
                            emailOrHandle: newHandle,
                            password: newPassword,
                            accentHex: newAccent.hex,
                            photoData: newPhotoData
                        ) {
                        case .success(let created):
                            showingCreateForm = false
                            model.showToast("Account created: \(created.name)")
                        case .failure(let err):
                            formError = err.localizedDescription
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
            .onChange(of: newPhotoItem) { _, item in
                guard let item else { return }
                Task {
                    newPhotoData = try? await item.loadTransferable(type: Data.self)
                }
            }
        }
    }

    private func loadAccountsFromPC(_ device: DiscoveredDevice) {
        isLoadingPCID = device.id
        pcStatusMessage = nil
        Task {
            if let response = await sendTabService.fetchAccountsSnapshot(from: device),
               let list = response.profiles, !list.isEmpty {
                pcAccounts = list
                pcStatusMessage = "Found \(list.count) account(s) on \(device.name). Tap any account below to sign in."
            } else {
                pcAccounts = []
                pcStatusMessage = "Could not load accounts from \(device.name). Make sure ParrotWeb PC is open and paired."
            }
            isLoadingPCID = nil
        }
    }

    private func confirmPasswordSignIn() {
        guard let target = pendingPasswordAccount else { return }
        let result: Result<ParrotAccount, AccountError>
        if pendingPasswordIsFromPC {
            result = store.signInWithPCAccount(target, password: passwordPromptInput)
        } else {
            result = store.switchAccount(to: target.id, password: passwordPromptInput)
        }
        switch result {
        case .success(let acct):
            pendingPasswordAccount = nil
            passwordPromptInput = ""
            passwordPromptError = nil
            model.showToast("Signed in as \(acct.name)")
            dismiss()
        case .failure(let err):
            passwordPromptError = err.localizedDescription
        }
    }

    private func exportActiveAccount() {
        guard let data = store.exportAccountJSON(id: store.activeAccount.id) else { return }
        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("ParrotWeb-Account.json")
        do {
            try data.write(to: fileURL, options: [.atomic])
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                model.shareItems = [fileURL]
            }
        } catch {
            model.showToast("Export failed")
        }
    }
}
