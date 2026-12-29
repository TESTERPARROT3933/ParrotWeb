import SwiftUI

struct BookmarksHistorySheet: View {
    @ObservedObject var model: BrowserModel
    @Environment(\.dismiss) private var dismiss

    @State private var selectedSection: Int = 0
    @State private var searchText: String = ""
    @State private var selectedFolder: String = "All"
    @State private var groupHistoryByDomain: Bool = false
    @State private var showingAddBookmark: Bool = false
    @State private var newTitle: String = ""
    @State private var newURL: String = ""
    @State private var newFolder: String = "Favorites"

    private var folders: [String] {
        let unique = Set(model.bookmarks.map { $0.folder.isEmpty ? "Favorites" : $0.folder })
        return ["All"] + unique.sorted()
    }

    private var filteredBookmarks: [BookmarkItem] {
        model.bookmarks.filter { item in
            let folderMatch = selectedFolder == "All" || item.folder == selectedFolder
            let queryMatch = searchText.isEmpty
                || item.title.localizedCaseInsensitiveContains(searchText)
                || item.urlString.localizedCaseInsensitiveContains(searchText)
            return folderMatch && queryMatch
        }
    }

    private var filteredHistory: [HistoryEntry] {
        model.history.filter { entry in
            searchText.isEmpty
                || entry.title.localizedCaseInsensitiveContains(searchText)
                || entry.urlString.localizedCaseInsensitiveContains(searchText)
                || entry.host.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Library", selection: $selectedSection) {
                    Text("Bookmarks").tag(0)
                    Text("History").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)

                if selectedSection == 0 {
                    bookmarksList
                } else {
                    historyList
                }
            }
            .searchable(text: $searchText, prompt: selectedSection == 0 ? "Search bookmarks" : "Search history")
            .navigationTitle(selectedSection == 0 ? "Bookmarks" : "History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if selectedSection == 0 {
                        Button {
                            newTitle = model.activeTab?.title ?? ""
                            newURL = model.activeTab?.url?.absoluteString ?? ""
                            showingAddBookmark = true
                        } label: {
                            Image(systemName: "plus")
                        }
                    } else {
                        Menu {
                            ForEach(HistoryClearRange.allCases) { range in
                                Button("Clear \(range.title)", role: .destructive) {
                                    model.clearHistory(range: range)
                                }
                            }
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Add Bookmark", isPresented: $showingAddBookmark) {
                TextField("Title", text: $newTitle)
                TextField("URL", text: $newURL)
                    .textInputAutocapitalization(.never)
                TextField("Folder", text: $newFolder)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    if !newURL.isEmpty {
                        model.addBookmark(
                            title: newTitle.isEmpty ? newURL : newTitle,
                            urlString: newURL,
                            folder: newFolder.isEmpty ? "Favorites" : newFolder
                        )
                    }
                }
            }
        }
    }

    private var bookmarksList: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(folders, id: \.self) { folder in
                        Button {
                            selectedFolder = folder
                        } label: {
                            Text(folder)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    selectedFolder == folder ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.08),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }

            if filteredBookmarks.isEmpty {
                ContentUnavailableView(
                    "No Bookmarks",
                    systemImage: "star",
                    description: Text("Star any page to save it here.")
                )
            } else {
                List {
                    ForEach(filteredBookmarks) { item in
                        Button {
                            if let url = URL(string: item.urlString) {
                                model.activeTab?.load(url: url)
                                dismiss()
                            }
                        } label: {
                            HStack(spacing: 10) {
                                FaviconView(url: URL(string: item.urlString), fallbackSymbol: "bookmark.fill", size: 18)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(1)
                                    Text("\(item.folder) - \(item.urlString)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .swipeActions {
                            Button("Delete", role: .destructive) {
                                model.removeBookmark(id: item.id)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
    }

    private var historyList: some View {
        VStack(spacing: 0) {
            Picker("Group By", selection: $groupHistoryByDomain) {
                Text("By Day").tag(false)
                Text("By Site").tag(true)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            let sections = groupHistoryByDomain
                ? PersistenceStore.groupHistoryByDomain(filteredHistory)
                : PersistenceStore.groupHistoryByDay(filteredHistory)

            if sections.isEmpty {
                ContentUnavailableView(
                    "No Browsing History",
                    systemImage: "clock",
                    description: Text("Incognito and Parrot Mode tabs never save history.")
                )
            } else {
                List {
                    ForEach(sections, id: \.0) { sectionTitle, entries in
                        Section(sectionTitle) {
                            ForEach(entries) { entry in
                                Button {
                                    if let url = URL(string: entry.urlString) {
                                        model.activeTab?.load(url: url)
                                        dismiss()
                                    }
                                } label: {
                                    HStack(spacing: 10) {
                                        FaviconView(url: URL(string: entry.urlString), fallbackSymbol: "clock", size: 16)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(entry.title)
                                                .font(.subheadline.weight(.medium))
                                                .lineLimit(1)
                                            Text(entry.urlString)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
    }
}
