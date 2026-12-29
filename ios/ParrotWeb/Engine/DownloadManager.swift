import Foundation
import WebKit

struct DownloadRecord: Identifiable, Equatable {
    enum State: String, Equatable {
        case inProgress
        case completed
        case failed
        case cancelled
    }

    let id: UUID
    var filename: String
    var sourceURL: URL?
    var destinationURL: URL?
    var fractionCompleted: Double
    var bytesReceived: Int64
    var totalBytes: Int64
    var state: State
    var errorMessage: String?
    var startedAt: Date
}

@MainActor
final class DownloadManager: NSObject, ObservableObject, WKDownloadDelegate {
    @Published private(set) var downloads: [DownloadRecord] = []

    private var activeDownloads: [ObjectIdentifier: UUID] = [:]
    private var downloadObjects: [UUID: WKDownload] = [:]
    private var progressObservations: [UUID: NSKeyValueObservation] = [:]

    var downloadsDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    override init() {
        super.init()
        loadExistingFiles()
    }

    func attach(_ download: WKDownload, sourceURL: URL?) {
        let id = UUID()
        let record = DownloadRecord(
            id: id,
            filename: sourceURL?.lastPathComponent.isEmpty == false ? sourceURL!.lastPathComponent : "Download",
            sourceURL: sourceURL,
            destinationURL: nil,
            fractionCompleted: 0,
            bytesReceived: 0,
            totalBytes: 0,
            state: .inProgress,
            errorMessage: nil,
            startedAt: Date()
        )
        downloads.insert(record, at: 0)
        activeDownloads[ObjectIdentifier(download)] = id
        downloadObjects[id] = download
        download.delegate = self

        let observation = download.progress.observe(\.fractionCompleted, options: [.new]) { [weak self] progress, _ in
            Task { @MainActor in
                guard let self, let idx = self.downloads.firstIndex(where: { $0.id == id }) else { return }
                self.downloads[idx].fractionCompleted = progress.fractionCompleted
                self.downloads[idx].bytesReceived = progress.completedUnitCount
                self.downloads[idx].totalBytes = progress.totalUnitCount
            }
        }
        progressObservations[id] = observation
    }

    func cancel(id: UUID) {
        if let download = downloadObjects[id] {
            download.cancel { _ in }
        }
        if let idx = downloads.firstIndex(where: { $0.id == id }) {
            downloads[idx].state = .cancelled
        }
        cleanup(id: id)
    }

    func delete(id: UUID) {
        if let idx = downloads.firstIndex(where: { $0.id == id }) {
            if let url = downloads[idx].destinationURL {
                try? FileManager.default.removeItem(at: url)
            }
            downloads.remove(at: idx)
        }
        cleanup(id: id)
    }

    func clearCompleted() {
        downloads.removeAll { $0.state != .inProgress }
    }

    private func cleanup(id: UUID) {
        progressObservations[id]?.invalidate()
        progressObservations.removeValue(forKey: id)
        if let dl = downloadObjects.removeValue(forKey: id) {
            activeDownloads.removeValue(forKey: ObjectIdentifier(dl))
        }
    }

    private func loadExistingFiles() {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: downloadsDirectory,
            includingPropertiesForKeys: [.fileSizeKey, .creationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        let existing: [DownloadRecord] = urls.compactMap { url in
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .creationDateKey])
            let size = Int64(values?.fileSize ?? 0)
            return DownloadRecord(
                id: UUID(),
                filename: url.lastPathComponent,
                sourceURL: nil,
                destinationURL: url,
                fractionCompleted: 1.0,
                bytesReceived: size,
                totalBytes: size,
                state: .completed,
                errorMessage: nil,
                startedAt: values?.creationDate ?? Date()
            )
        }.sorted(by: { $0.startedAt > $1.startedAt })

        downloads = existing
    }

    private func uniqueDestinationURL(for suggestedFilename: String) -> URL {
        let sanitized = suggestedFilename.isEmpty ? "Download" : suggestedFilename
        let baseURL = downloadsDirectory.appendingPathComponent(sanitized)
        if !FileManager.default.fileExists(atPath: baseURL.path) {
            return baseURL
        }
        let stem = baseURL.deletingPathExtension().lastPathComponent
        let ext = baseURL.pathExtension
        for index in 1...999 {
            let candidateName = ext.isEmpty ? "\(stem)-\(index)" : "\(stem)-\(index).\(ext)"
            let candidateURL = downloadsDirectory.appendingPathComponent(candidateName)
            if !FileManager.default.fileExists(atPath: candidateURL.path) {
                return candidateURL
            }
        }
        return downloadsDirectory.appendingPathComponent("\(UUID().uuidString)-\(sanitized)")
    }

    // MARK: - WKDownloadDelegate

    nonisolated func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String,
        completionHandler: @escaping (URL?) -> Void
    ) {
        Task { @MainActor in
            let dest = self.uniqueDestinationURL(for: suggestedFilename)
            if let id = self.activeDownloads[ObjectIdentifier(download)],
               let idx = self.downloads.firstIndex(where: { $0.id == id }) {
                self.downloads[idx].filename = dest.lastPathComponent
                self.downloads[idx].destinationURL = dest
            }
            completionHandler(dest)
        }
    }

    nonisolated func downloadDidFinish(_ download: WKDownload) {
        Task { @MainActor in
            guard let id = self.activeDownloads[ObjectIdentifier(download)] else { return }
            if let idx = self.downloads.firstIndex(where: { $0.id == id }) {
                self.downloads[idx].fractionCompleted = 1.0
                self.downloads[idx].state = .completed
            }
            self.cleanup(id: id)
        }
    }

    nonisolated func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        Task { @MainActor in
            guard let id = self.activeDownloads[ObjectIdentifier(download)] else { return }
            if let idx = self.downloads.firstIndex(where: { $0.id == id }) {
                self.downloads[idx].state = .failed
                self.downloads[idx].errorMessage = error.localizedDescription
            }
            self.cleanup(id: id)
        }
    }
}
