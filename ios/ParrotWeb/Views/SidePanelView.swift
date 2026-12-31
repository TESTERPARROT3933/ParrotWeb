import SwiftUI
import WebKit

struct SidePanelView: View {
    @ObservedObject var model: BrowserModel

    @State private var noteScopeIsSite: Bool = true
    @State private var showUnreadOnly: Bool = false
    @State private var companionURLText: String = "https://duckduckgo.com"
    @State private var companionLoadedURL: URL? = URL(string: "https://duckduckgo.com")

    var body: some View {
        VStack(spacing: 0) {
            Picker("Side Panel", selection: $model.sidePanelTab) {
                ForEach(SidePanelTab.allCases) { tab in
                    Label(tab.title, systemImage: tab.sfSymbol).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(10)

            Divider()

            switch model.sidePanelTab {
            case .notes:
                notesSection
            case .readingList:
                readingListSection
            case .companion:
                companionSection
            }
        }
        .background(Color(uiColor: .systemBackground))
    }

    private var notesSection: some View {
        let host = model.activeTab?.url?.host
        let key = noteScopeIsSite ? model.noteKey(for: host) : "global"
        let binding = Binding<String>(
            get: { model.noteText(for: key) },
            set: { model.setNoteText($0, for: key) }
        )

        return VStack(spacing: 8) {
            Picker("Scope", selection: $noteScopeIsSite) {
                Text(host ?? "This Site").tag(true)
                Text("Global Notes").tag(false)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 10)
            .padding(.top, 8)

            TextEditor(text: binding)
                .font(.body)
                .padding(8)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
        }
    }

    private var readingListSection: some View {
        let items = showUnreadOnly ? model.readingList.filter { !$0.isRead } : model.readingList

        return VStack(spacing: 8) {
            HStack {
                Picker("Filter", selection: $showUnreadOnly) {
                    Text("All").tag(false)
                    Text("Unread").tag(true)
                }
                .pickerStyle(.segmented)

                Button {
                    model.addActiveTabToReadingList()
                } label: {
                    Image(systemName: "plus.circle")
                        .font(.title3)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)

            if items.isEmpty {
                ContentUnavailableView(
                    "Reading List Empty",
                    systemImage: "eyeglasses",
                    description: Text("Save pages to read them later.")
                )
            } else {
                List {
                    ForEach(items) { item in
                        Button {
                            if let url = URL(string: item.urlString) {
                                model.activeTab?.load(url: url)
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: item.isRead ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(item.isRead ? .green : .secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(2)
                                    Text(item.excerpt)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .swipeActions(edge: .leading) {
                            Button(item.isRead ? "Unread" : "Read") {
                                model.toggleReadingListRead(id: item.id)
                            }
                            .tint(.blue)
                        }
                        .swipeActions(edge: .trailing) {
                            Button("Delete", role: .destructive) {
                                model.removeReadingListItem(id: item.id)
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private var companionSection: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                TextField("Companion URL", text: $companionURLText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.default)
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
                    .environment(\.layoutDirection, .leftToRight)
                    .onSubmit {
                        if let resolved = URLResolver.resolve(
                            input: companionURLText,
                            mode: model.activeMode,
                            searchEngine: model.settings.searchEngine,
                            customSearchTemplate: model.settings.customSearchTemplate,
                            httpsOnly: model.settings.httpsOnlyEnabled
                        ) {
                            companionLoadedURL = resolved
                            companionURLText = resolved.absoluteString
                        }
                    }
            }
            .padding(8)

            Divider()

            CompanionWebView(url: companionLoadedURL, dataStore: model.dataStore(for: model.activeMode))
        }
    }
}

private struct CompanionWebView: UIViewRepresentable {
    let url: URL?
    let dataStore: WKWebsiteDataStore

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        config.allowsInlineMediaPlayback = true
        config.userContentController.addUserScript(PageScripts.makeWebAuthnFallbackUserScript())
        let view = WKWebView(frame: .zero, configuration: config)
        if let url {
            view.load(URLRequest(url: url))
        }
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if let url, uiView.url != url {
            uiView.load(URLRequest(url: url))
        }
    }
}
