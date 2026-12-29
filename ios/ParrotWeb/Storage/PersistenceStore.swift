import Foundation

struct PersistedSession: Codable, Equatable {
    var tabs: [PersistedTabState]
    var activeTabID: UUID?
    var workspaces: [Workspace]
    var activeWorkspaceID: UUID?
    var tabGroups: [TabGroup]
    var recentlyClosed: [ClosedTabRecord]
}

final class PersistenceStore {
    private let baseDirectory: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(baseDirectory: URL? = nil) {
        if let baseDirectory {
            self.baseDirectory = baseDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.baseDirectory = appSupport.appendingPathComponent("ParrotWeb", isDirectory: true)
        }
        self.encoder = JSONEncoder()
        self.encoder.dateEncodingStrategy = .iso8601
        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .iso8601
        try? FileManager.default.createDirectory(at: self.baseDirectory, withIntermediateDirectories: true)
    }

    private func fileURL(_ name: String) -> URL {
        baseDirectory.appendingPathComponent(name)
    }

    func saveSession(_ session: PersistedSession) {
        write(session, to: "session.json")
    }

    func loadSession() -> PersistedSession? {
        read(PersistedSession.self, from: "session.json")
    }

    func saveBookmarks(_ bookmarks: [BookmarkItem]) {
        write(bookmarks, to: "bookmarks.json")
    }

    func loadBookmarks() -> [BookmarkItem] {
        read([BookmarkItem].self, from: "bookmarks.json") ?? []
    }

    func saveReadingList(_ items: [ReadingListItem]) {
        write(items, to: "reading-list.json")
    }

    func loadReadingList() -> [ReadingListItem] {
        read([ReadingListItem].self, from: "reading-list.json") ?? []
    }

    func saveHistory(_ history: [HistoryEntry]) {
        write(Array(history.prefix(2000)), to: "history.json")
    }

    func loadHistory() -> [HistoryEntry] {
        read([HistoryEntry].self, from: "history.json") ?? []
    }

    func saveNotes(_ notes: [String: String]) {
        write(notes, to: "notes.json")
    }

    func loadNotes() -> [String: String] {
        read([String: String].self, from: "notes.json") ?? [:]
    }

    private func write<T: Encodable>(_ value: T, to filename: String) {
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: fileURL(filename), options: [.atomic])
    }

    private func read<T: Decodable>(_ type: T.Type, from filename: String) -> T? {
        guard let data = try? Data(contentsOf: fileURL(filename)) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    static func filterHistory(
        _ entries: [HistoryEntry],
        removingRange range: HistoryClearRange,
        now: Date = Date()
    ) -> [HistoryEntry] {
        guard let cutoff = range.cutoffDate(from: now) else {
            return []
        }
        return entries.filter { $0.visitedAt < cutoff }
    }

    static func groupHistoryByDay(_ entries: [HistoryEntry], calendar: Calendar = .current) -> [(String, [HistoryEntry])] {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none

        var orderedKeys: [String] = []
        var grouped: [String: [HistoryEntry]] = [:]

        for entry in entries.sorted(by: { $0.visitedAt > $1.visitedAt }) {
            let key: String
            if calendar.isDateInToday(entry.visitedAt) {
                key = "Today"
            } else if calendar.isDateInYesterday(entry.visitedAt) {
                key = "Yesterday"
            } else {
                key = formatter.string(from: entry.visitedAt)
            }
            if grouped[key] == nil {
                orderedKeys.append(key)
                grouped[key] = []
            }
            grouped[key]?.append(entry)
        }

        return orderedKeys.compactMap { key in
            guard let items = grouped[key] else { return nil }
            return (key, items)
        }
    }

    static func groupHistoryByDomain(_ entries: [HistoryEntry]) -> [(String, [HistoryEntry])] {
        var grouped: [String: [HistoryEntry]] = [:]
        for entry in entries {
            let host = entry.host.isEmpty ? "Other" : entry.host
            grouped[host, default: []].append(entry)
        }
        return grouped
            .map { ($0.key, $0.value.sorted(by: { $0.visitedAt > $1.visitedAt })) }
            .sorted { ($0.1.first?.visitedAt ?? .distantPast) > ($1.1.first?.visitedAt ?? .distantPast) }
    }
}
