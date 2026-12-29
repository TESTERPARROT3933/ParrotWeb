# ParrotWeb for iOS & iPadOS

ParrotWeb for iOS & iPadOS is a universal native SwiftUI + WebKit (`WKWebView`) browser targeting **iOS 17.0+** and **iPadOS 17.0+** (`TARGETED_DEVICE_FAMILY = "1,2"`).

## Key Features

- **Universal Adaptive UI**:
  - **iPadOS (`regular`)**: Toggleable vertical sidebar or horizontal tab strip, top omnibox with inline actions, draggable two-pane Split View browsing, collapsible Side Panel (Notes, Reading List, Companion Web), and full hardware keyboard shortcuts (`Cmd+T`, `Cmd+W`, `Cmd+Shift+T`, `Cmd+L`, `Cmd+R`, `Cmd+F`, `Cmd+K`, `Cmd+[`/`]`, `Cmd+1..9`, `Cmd+Shift+N`, `Cmd+\`).
  - **iOS (`compact`)**: Ergonomic bottom address bar (configurable to top), swipe-left/right on the address bar to switch tabs, and a visual grid Tab Switcher with live snapshots.
  - **Design & Localization**: Light/Dark/System themes, 7 ParrotWeb accent color presets, customizable New Tab wallpapers & Quick Dial shortcuts, full RTL layout support (Arabic, Hebrew, Persian, Urdu) with LTR-isolated URL inputs, and monochrome SF Symbols throughout.
- **WebKit Engine Capabilities**:
  - Full `WKNavigationDelegate` & `WKUIDelegate` (OAuth popup sheet, JS `alert`/`confirm`/`prompt`, camera/mic permission prompts, TLS/SSL certificate inspector, long-press link context menus).
  - Pull-to-refresh, edge swipe Back/Forward, per-site Request Desktop/Mobile Website, per-site & default Page Zoom, Picture-in-Picture & inline HTML5 video.
  - Built-in Download Manager (`WKDownloadDelegate`) with Quick Look preview (`QLPreviewController`) and Share Sheet export.
  - Native Find-in-Page (`WKFindInteraction`), Print (`UIPrintInteractionController`), and PDF Export (`webView.pdf`).
- **Reading, Productivity & Privacy**:
  - Persistent session restore, Recently Closed Tabs, Pinned Tabs, Tab Groups, Workspaces, Command Palette, Foldered Bookmarks, Reading List, and searchable History with time-range clearing.
  - Reader Mode (Light/Sepia/Dark, Sans/Serif/Mono, adjustable font size), smart Force Dark Mode, in-place Full-Page Translation with restore, QR Code Generator & Camera QR Scanner.
  - Three isolated browsing modes: **Normal**, **Incognito** (ephemeral `WKWebsiteDataStore.nonPersistent()`), and **Parrot Mode (Max Privacy)** (strict `WKContentRuleList`, HTTPS-Only upgrade, tracking query parameter stripping, ephemeral storage, DuckDuckGo search).
  - Keychain-backed Password Vault locked with Face ID / Touch ID (`LocalAuthentication`) and a strong password generator.

## Folder Structure

```text
ios/
  ParrotWeb.xcodeproj/
  ParrotWeb/
    App/        # ParrotWebApp.swift (entry point & keyboard shortcuts)
    Models/     # BrowserTypes, URLResolver, BrowserSettings, ThemePalette
    Engine/     # BrowserModel, BrowserTab, ContentBlockerEngine, PageScripts, DownloadManager
    Views/      # BrowserRootView, IPadBrowserShell, IPhoneBrowserShell, WebViewContainer, NewTabHomeView, TabSwitcherView, SidePanelView
    Features/   # BookmarksHistorySheet, DownloadsSheet, PasswordVaultSheet, QRCodeToolsView, PageToolsSheets, SettingsView
    Storage/    # PersistenceStore, PasswordVaultStore
    Resources/  # Assets.xcassets
  ParrotWebTests/
    ParrotWebTests.swift
```

## Building & Installing on iPad/iPhone from Windows (GitHub Actions + Sideloadly)

No Mac is required:

1. Push this repository to GitHub (the workflow is in [`.github/workflows/ios-build.yml`](../.github/workflows/ios-build.yml)).
2. Open the **Actions** tab on GitHub -> **Build ParrotWeb iOS & iPadOS (.ipa)** (runs automatically on `ios/**` pushes, or click **Run workflow**).
3. Wait ~3-5 minutes for GitHub's cloud macOS runner to run `ParrotWebTests` and build the universal arm64 `.ipa`.
4. Download the **`ParrotWeb-iOS-IPA`** artifact zip and extract `ParrotWeb.ipa`.
5. Install and open **[Sideloadly](https://sideloadly.io/)** on Windows with your iPad/iPhone connected via USB (ensure iTunes/Apple Devices driver is installed and tap **Trust** on the iPad).
6. Drag `ParrotWeb.ipa` into Sideloadly, enter your Apple ID, and click **Start**.
7. On your iPad/iPhone, go to **Settings -> General -> VPN & Device Management**, tap your Apple ID profile, and tap **Trust**. (If on iOS/iPadOS 16+, also enable **Settings -> Privacy & Security -> Developer Mode**.)

## Building & Testing in Xcode (macOS)

1. Open `ios/ParrotWeb.xcodeproj` in **Xcode 15 or Xcode 16**.
2. Select the **ParrotWeb** scheme.
3. Choose an **iPhone 15 / 16 (iOS 17+)** or **iPad Pro / Air (iPadOS 17+)** simulator (or a connected device with your Development Team set under *Signing & Capabilities*).
4. Press **Cmd+R** to build and run.
5. Press **Cmd+U** (or run `xcodebuild test -project ios/ParrotWeb.xcodeproj -scheme ParrotWeb -destination 'platform=iOS Simulator,name=iPhone 16'`) to execute the `ParrotWebTests` XCTest suite.
