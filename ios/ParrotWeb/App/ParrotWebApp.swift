import SwiftUI

@main
struct ParrotWebApp: App {
    @StateObject private var model = BrowserModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            BrowserRootView(model: model, settings: model.settings)
                .preferredColorScheme(model.settings.themeMode.colorScheme)
                .environment(\.layoutDirection, model.settings.layoutDirection)
                .tint(model.settings.accentColor)
                .onOpenURL { incomingURL in
                    model.handleIncomingExternalURL(incomingURL)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background && model.settings.autoClearDataOnClose {
                        Task {
                            await model.clearWebsiteData(includeHistory: true)
                        }
                    }
                }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Tab") {
                    _ = model.createTab(mode: model.activeMode, url: nil, select: true)
                }
                .keyboardShortcut("t", modifiers: .command)

                Button("New Incognito Tab") {
                    _ = model.createTab(mode: .incognito, url: nil, select: true)
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Button("New Parrot Mode Tab") {
                    _ = model.createTab(mode: .parrotMax, url: nil, select: true)
                }
                .keyboardShortcut("p", modifiers: [.command, .option])

                Divider()

                Button("Close Tab") {
                    model.closeActiveTab()
                }
                .keyboardShortcut("w", modifiers: .command)

                Button("Reopen Closed Tab") {
                    model.reopenLastClosedTab()
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])
            }

            CommandMenu("Navigation") {
                Button("Focus Address Bar") {
                    model.shouldFocusOmnibox = true
                }
                .keyboardShortcut("l", modifiers: .command)

                Button("Reload Page") {
                    model.activeTab?.reload()
                }
                .keyboardShortcut("r", modifiers: .command)

                Button("Find in Page") {
                    model.isFindBarVisible.toggle()
                }
                .keyboardShortcut("f", modifiers: .command)

                Button("Command Palette") {
                    model.activeSheet = .commandPalette
                }
                .keyboardShortcut("k", modifiers: .command)

                Divider()

                Button("Back") {
                    model.activeTab?.goBack()
                }
                .keyboardShortcut("[", modifiers: .command)

                Button("Forward") {
                    model.activeTab?.goForward()
                }
                .keyboardShortcut("]", modifiers: .command)

                Divider()

                Button("Toggle Split View") {
                    model.toggleSplitView()
                }
                .keyboardShortcut("\\", modifiers: .command)

                Button("Toggle Side Panel") {
                    model.isSidePanelOpen.toggle()
                }
                .keyboardShortcut(".", modifiers: [.command, .shift])
            }

            CommandMenu("Tabs") {
                ForEach(1...9, id: \.self) { number in
                    Button("Select Tab \(number)") {
                        model.selectTabAtIndex(number - 1)
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(number)")), modifiers: .command)
                }
            }
        }
    }
}
