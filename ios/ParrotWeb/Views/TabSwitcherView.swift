import SwiftUI

struct TabSwitcherView: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    @Environment(\.dismiss) private var dismiss

    @State private var selectedModeFilter: BrowsingMode? = nil
    @State private var searchQuery: String = ""
    @State private var showingNewWorkspace: Bool = false
    @State private var newWorkspaceName: String = ""

    private var filteredTabs: [BrowserTab] {
        model.tabs.filter { tab in
            if let filter = selectedModeFilter, tab.mode != filter {
                return false
            }
            if !searchQuery.isEmpty {
                let q = searchQuery.lowercased()
                let titleMatch = tab.title.lowercased().contains(q)
                let urlMatch = (tab.url?.absoluteString.lowercased().contains(q) ?? false)
                return titleMatch || urlMatch
            }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Clean mode segmented filter
                Picker("Mode", selection: $selectedModeFilter) {
                    Text("All").tag(BrowsingMode?.none)
                    ForEach(BrowsingMode.allCases) { mode in
                        Text(mode.shortTitle).tag(BrowsingMode?.some(mode))
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 6)

                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 168), spacing: 16)], spacing: 16) {
                        ForEach(filteredTabs) { tab in
                            tabCard(tab)
                        }
                    }
                    .padding(16)

                    if !model.recentlyClosed.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Recently Closed")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 16)

                            ForEach(model.recentlyClosed.prefix(5)) { record in
                                Button {
                                    if let url = URL(string: record.urlString) {
                                        _ = model.createTab(mode: record.mode, url: url, select: true)
                                        dismiss()
                                    }
                                } label: {
                                    HStack(spacing: 10) {
                                        FaviconView(url: URL(string: record.urlString), fallbackSymbol: "clock.arrow.circlepath", size: 16)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(record.title)
                                                .font(.subheadline)
                                                .lineLimit(1)
                                            Text(URLResolver.displayHost(for: URL(string: record.urlString)))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 6)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.bottom, 24)
                    }
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .searchable(text: $searchQuery, prompt: "Search tabs")
            .navigationTitle("\(filteredTabs.count) Tabs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Section("New Tab") {
                            Button {
                                _ = model.createTab(mode: .normal, url: nil, select: true)
                                dismiss()
                            } label: {
                                Label("Normal Tab", systemImage: BrowsingMode.normal.sfSymbol)
                            }
                            Button {
                                _ = model.createTab(mode: .incognito, url: nil, select: true)
                                dismiss()
                            } label: {
                                Label("Incognito Tab", systemImage: BrowsingMode.incognito.sfSymbol)
                            }
                            Button {
                                _ = model.createTab(mode: .parrotMax, url: nil, select: true)
                                dismiss()
                            } label: {
                                Label("Parrot Mode Tab", systemImage: BrowsingMode.parrotMax.sfSymbol)
                            }
                        }
                        Section("Workspaces") {
                            ForEach(model.workspaces) { ws in
                                Button {
                                    model.switchWorkspace(ws)
                                } label: {
                                    Label(ws.name, systemImage: ws.id == model.activeWorkspaceID ? "checkmark" : ws.sfSymbol)
                                }
                            }
                            Button {
                                showingNewWorkspace = true
                            } label: {
                                Label("New Workspace", systemImage: "folder.badge.plus")
                            }
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("New Workspace", isPresented: $showingNewWorkspace) {
                TextField("Workspace name", text: $newWorkspaceName)
                Button("Cancel", role: .cancel) { newWorkspaceName = "" }
                Button("Create") {
                    model.createWorkspace(name: newWorkspaceName)
                    newWorkspaceName = ""
                }
            }
        }
    }

    private func tabCard(_ tab: BrowserTab) -> some View {
        let isActive = tab.id == model.activeTabID
        let tint = ThemePalette.modeTint(for: tab.mode, accent: settings.accentColor)

        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                FaviconView(
                    url: tab.url,
                    explicitImage: tab.faviconImage,
                    fallbackSymbol: tab.mode.sfSymbol,
                    size: 15,
                    allowThirdPartyFallback: tab.mode != .parrotMax
                )
                Text(tab.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button { model.closeTab(tab) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .padding(4)
                        .background(Color.primary.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(uiColor: .secondarySystemGroupedBackground))

            ZStack {
                if let img = tab.snapshotImage {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color(uiColor: .tertiarySystemGroupedBackground)
                    VStack(spacing: 6) {
                        if tab.url == nil {
                            Image("ParrotLogo")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 30, height: 30)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        } else {
                            FaviconView(
                                url: tab.url,
                                explicitImage: tab.faviconImage,
                                fallbackSymbol: tab.mode.sfSymbol,
                                size: 28,
                                allowThirdPartyFallback: tab.mode != .parrotMax
                            )
                        }
                        Text(URLResolver.displayHost(for: tab.url).isEmpty ? "Start Page" : URLResolver.displayHost(for: tab.url))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(8)
                }
            }
            .frame(height: 132)
            .clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .liquidGlass(cornerRadius: 16, tint: isActive ? tint : .clear, tintOpacity: isActive ? 0.14 : 0.02)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isActive ? tint : Color.clear, lineWidth: isActive ? 2.2 : 0)
        )
        .onTapGesture {
            model.selectTab(tab)
            dismiss()
        }
        .contextMenu {
            Button(tab.isPinned ? "Unpin Tab" : "Pin Tab") { model.togglePin(tab) }
            Button("Send Tab to Device") {
                model.selectTab(tab)
                model.activeSheet = .sendTab
            }
            Button("Close Tab", role: .destructive) { model.closeTab(tab) }
        }
    }
}
