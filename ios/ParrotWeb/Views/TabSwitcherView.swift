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
                // Mode Filter
                Picker("Mode", selection: $selectedModeFilter) {
                    Text("All (\(model.tabs.count))").tag(BrowsingMode?.none)
                    ForEach(BrowsingMode.allCases) { mode in
                        Text(mode.shortTitle).tag(BrowsingMode?.some(mode))
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 8)

                // Workspaces bar
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(model.workspaces) { ws in
                            let isActive = ws.id == model.activeWorkspaceID
                            Button {
                                model.switchWorkspace(ws)
                            } label: {
                                Label(ws.name, systemImage: ws.sfSymbol)
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        isActive ? Color(hex: ws.accentHex).opacity(0.22) : Color.primary.opacity(0.08),
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            showingNewWorkspace = true
                        } label: {
                            Label("New Workspace", systemImage: "plus")
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.primary.opacity(0.06), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }

                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 164), spacing: 14)], spacing: 14) {
                        ForEach(filteredTabs) { tab in
                            tabCard(tab)
                        }
                    }
                    .padding(16)

                    if !model.recentlyClosed.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Recently Closed")
                                .font(.headline)
                                .padding(.horizontal, 16)

                            ForEach(model.recentlyClosed.prefix(6)) { record in
                                Button {
                                    if let url = URL(string: record.urlString) {
                                        _ = model.createTab(mode: record.mode, url: url, select: true)
                                        dismiss()
                                    }
                                } label: {
                                    HStack {
                                        Image(systemName: "clock.arrow.circlepath")
                                            .foregroundStyle(.secondary)
                                        VStack(alignment: .leading) {
                                            Text(record.title)
                                                .font(.subheadline)
                                                .lineLimit(1)
                                            Text(record.urlString)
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
            .searchable(text: $searchQuery, prompt: "Search open tabs")
            .navigationTitle("Tabs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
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
            HStack(spacing: 6) {
                Image(systemName: tab.mode.sfSymbol)
                    .font(.caption2)
                    .foregroundStyle(tint)
                Text(tab.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Button {
                    model.closeTab(tab)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(uiColor: .secondarySystemBackground))

            ZStack {
                if let img = tab.snapshotImage {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color(uiColor: .tertiarySystemBackground)
                    VStack(spacing: 6) {
                        Image(systemName: tab.url == nil ? "safari" : "globe")
                            .font(.title2)
                            .foregroundStyle(tint.opacity(0.8))
                        Text(URLResolver.displayHost(for: tab.url).isEmpty ? "Start Page" : URLResolver.displayHost(for: tab.url))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(8)
                }
            }
            .frame(height: 120)
            .clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(isActive ? tint : Color.primary.opacity(0.12), lineWidth: isActive ? 2.5 : 1)
        )
        .onTapGesture {
            model.selectTab(tab)
            dismiss()
        }
        .contextMenu {
            Button(tab.isPinned ? "Unpin Tab" : "Pin Tab") { model.togglePin(tab) }
            Button("Close Tab", role: .destructive) { model.closeTab(tab) }
        }
    }
}
