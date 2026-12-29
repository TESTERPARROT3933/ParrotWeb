import QuickLook
import SwiftUI

struct DownloadsSheet: View {
    @ObservedObject var downloadManager: DownloadManager
    @Environment(\.dismiss) private var dismiss

    @State private var previewURL: URL?
    @State private var shareURL: URL?

    var body: some View {
        NavigationStack {
            Group {
                if downloadManager.downloads.isEmpty {
                    ContentUnavailableView(
                        "No Downloads",
                        systemImage: "arrow.down.circle",
                        description: Text("Files you download appear here with Quick Look and Share support.")
                    )
                } else {
                    List {
                        ForEach(downloadManager.downloads) { record in
                            downloadRow(record)
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Downloads")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !downloadManager.downloads.isEmpty {
                        Button("Clear") {
                            downloadManager.clearCompleted()
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: Binding(
                get: { previewURL != nil },
                set: { if !$0 { previewURL = nil } }
            )) {
                if let url = previewURL {
                    QuickLookPreviewController(url: url)
                }
            }
            .sheet(isPresented: Binding(
                get: { shareURL != nil },
                set: { if !$0 { shareURL = nil } }
            )) {
                if let url = shareURL {
                    ShareActivitySheet(items: [url])
                }
            }
        }
    }

    private func downloadRow(_ record: DownloadRecord) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: iconName(for: record.state))
                    .foregroundStyle(color(for: record.state))
                VStack(alignment: .leading, spacing: 2) {
                    Text(record.filename)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    Text(statusLine(for: record))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()

                if record.state == .inProgress {
                    Button {
                        downloadManager.cancel(id: record.id)
                    } label: {
                        Image(systemName: "stop.circle")
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                } else if let fileURL = record.destinationURL {
                    HStack(spacing: 12) {
                        Button {
                            previewURL = fileURL
                        } label: {
                            Image(systemName: "eye")
                        }
                        .buttonStyle(.plain)

                        Button {
                            shareURL = fileURL
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if record.state == .inProgress {
                ProgressView(value: record.fractionCompleted)
            }
        }
        .swipeActions {
            Button("Delete", role: .destructive) {
                downloadManager.delete(id: record.id)
            }
        }
    }

    private func iconName(for state: DownloadRecord.State) -> String {
        switch state {
        case .inProgress: return "arrow.down.circle"
        case .completed: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        case .cancelled: return "xmark.circle"
        }
    }

    private func color(for state: DownloadRecord.State) -> Color {
        switch state {
        case .inProgress: return .blue
        case .completed: return .green
        case .failed: return .red
        case .cancelled: return .secondary
        }
    }

    private func statusLine(for record: DownloadRecord) -> String {
        switch record.state {
        case .inProgress:
            return "\(Int(record.fractionCompleted * 100))%"
        case .completed:
            return ByteCountFormatter.string(fromByteCount: record.totalBytes, countStyle: .file)
        case .failed:
            return record.errorMessage ?? "Download failed"
        case .cancelled:
            return "Cancelled"
        }
    }
}

struct QuickLookPreviewController: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator(url: url)
    }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {}

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}
