import SwiftUI
import UIKit

struct PasswordVaultSheet: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var vault: PasswordVaultStore
    @Environment(\.dismiss) private var dismiss

    @State private var searchText: String = ""
    @State private var showingAddForm: Bool = false
    @State private var draftHost: String = ""
    @State private var draftUsername: String = ""
    @State private var draftPassword: String = ""
    @State private var draftNotes: String = ""
    @State private var revealedIDs: Set<UUID> = []

    private var filteredCredentials: [SavedCredential] {
        vault.credentials.filter { cred in
            searchText.isEmpty
                || cred.host.localizedCaseInsensitiveContains(searchText)
                || cred.username.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if !vault.isUnlocked {
                    lockedView
                } else if filteredCredentials.isEmpty {
                    ContentUnavailableView(
                        "No Saved Logins",
                        systemImage: "key.fill",
                        description: Text("Store encrypted logins in your device Keychain with Face ID or Touch ID protection.")
                    )
                } else {
                    List {
                        ForEach(filteredCredentials) { cred in
                            credentialRow(cred)
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .searchable(text: $searchText, prompt: "Search logins")
            .navigationTitle("Password Vault")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if vault.isUnlocked {
                        Button {
                            draftHost = model.activeTab?.url?.host ?? ""
                            draftUsername = ""
                            draftPassword = PasswordVaultStore.generateStrongPassword()
                            draftNotes = ""
                            showingAddForm = true
                        } label: {
                            Image(systemName: "plus")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        if vault.isUnlocked {
                            Button {
                                vault.lock()
                            } label: {
                                Image(systemName: "lock")
                            }
                        }
                        Button("Done") { dismiss() }
                    }
                }
            }
            .sheet(isPresented: $showingAddForm) {
                addCredentialSheet
            }
        }
    }

    private var lockedView: some View {
        VStack(spacing: 18) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 52))
                .foregroundStyle(.tint)

            Text("Password Vault Locked")
                .font(.title3.weight(.semibold))

            Text("Authenticate with Face ID, Touch ID, or device passcode to view and autofill saved logins.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            if let error = vault.lastError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal, 24)
            }

            Button {
                Task {
                    _ = await vault.unlockWithBiometrics()
                }
            } label: {
                Label("Unlock Vault", systemImage: "faceid")
                    .font(.headline)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
    }

    private func credentialRow(_ cred: SavedCredential) -> some View {
        let isRevealed = revealedIDs.contains(cred.id)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(cred.host)
                        .font(.headline)
                    Text(cred.username)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    model.activeTab?.autofill(username: cred.username, password: cred.password)
                    model.showToast("Autofilled login")
                    dismiss()
                } label: {
                    Label("Fill", systemImage: "key.horizontal.fill")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
            }

            HStack {
                Text(isRevealed ? cred.password : String(repeating: "•", count: 12))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    if isRevealed {
                        revealedIDs.remove(cred.id)
                    } else {
                        revealedIDs.insert(cred.id)
                    }
                } label: {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                }
                .buttonStyle(.plain)

                Button {
                    UIPasteboard.general.string = cred.password
                    model.showToast("Password copied")
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
        .swipeActions {
            Button("Delete", role: .destructive) {
                vault.delete(id: cred.id)
            }
        }
    }

    private var addCredentialSheet: some View {
        NavigationStack {
            Form {
                Section("Website & Account") {
                    TextField("Domain (e.g. example.com)", text: $draftHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Username or Email", text: $draftUsername)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("Password") {
                    TextField("Password", text: $draftPassword)
                        .font(.body.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        draftPassword = PasswordVaultStore.generateStrongPassword()
                    } label: {
                        Label("Generate Strong Password", systemImage: "wand.and.stars")
                    }
                }

                Section("Notes") {
                    TextField("Optional notes", text: $draftNotes)
                }
            }
            .navigationTitle("Add Login")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { showingAddForm = false }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        let cred = SavedCredential(
                            host: draftHost.trimmingCharacters(in: .whitespacesAndNewlines),
                            username: draftUsername.trimmingCharacters(in: .whitespacesAndNewlines),
                            password: draftPassword,
                            notes: draftNotes
                        )
                        vault.save(cred)
                        showingAddForm = false
                    }
                    .disabled(draftHost.isEmpty || draftUsername.isEmpty || draftPassword.isEmpty)
                }
            }
        }
    }
}
