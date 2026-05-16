import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Notifications

extension Notification.Name {
    static let applyThemeToAllWindows = Notification.Name("applyThemeToAllWindows")
}

// MARK: - Window Tracking for Session Restoration

struct WindowCommands {
    var toggleRawMarkdown: () -> Void
    var reloadFile: () -> Void
    var setTheme: (AppTheme) -> Void
    var getTheme: () -> AppTheme
}

class WindowTracker: ObservableObject {
    static let shared = WindowTracker()

    // Map window to file URL
    private var windowFiles: [NSWindow: URL] = [:]

    // Per-window command handlers (for CMD+T, CMD+R)
    var commands: [NSWindow: WindowCommands] = [:]

    func register(window: NSWindow, fileURL: URL) {
        windowFiles[window] = fileURL
    }

    func unregister(window: NSWindow) {
        windowFiles.removeValue(forKey: window)
        commands.removeValue(forKey: window)
    }

    func registerCommands(_ window: NSWindow, commands cmds: WindowCommands) {
        commands[window] = cmds
    }

    func unregisterCommands(_ window: NSWindow) {
        commands.removeValue(forKey: window)
    }

    func getOpenWindows() -> [WindowState] {
        windowFiles.compactMap { window, url -> WindowState? in
            guard window.isVisible else { return nil }
            let theme = ThemeManager.shared.activeTheme(for: window)?.storageKey
            return WindowState(fileURL: url, frame: window.frame, theme: theme)
        }
    }
}

// MARK: - App Delegate for Lifecycle

class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    // Pre-loaded session (loaded before windows appear)
    var sessionToRestore: [WindowState] = []
    var hasRestoredSession = false
    var didReceiveOpenURLs = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Install the AppKit-owned main menu BEFORE the app finishes launching.
        // Per Apple docs, applicationWillFinishLaunching is the correct hook for
        // menu bar setup — SwiftUI's Settings scene scaffolding can overwrite
        // NSApp.mainMenu if we install later.
        installMainMenu()

        // Load session BEFORE any windows are created
        sessionToRestore = SessionManager.shared.restore()

        // Observe window close to clean up command registrations
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowWillClose(_:)),
            name: NSWindow.willCloseNotification,
            object: nil
        )
    }

    @objc func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        WindowTracker.shared.unregister(window: window)
        ThemeManager.shared.clearActiveTheme(for: window)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // One async hop so application(_:open:) fires first when launching
        // via Finder/CLI/dock drop.
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            if self.didReceiveOpenURLs {
                // Finder/CLI path — application(_:open:) already opened windows.
                return
            }

            if !self.sessionToRestore.isEmpty {
                for state in self.sessionToRestore {
                    let theme = state.theme.flatMap { ThemeManager.theme(forStorageKey: $0) }
                    self.makeDocumentWindow(url: state.fileURL, theme: theme)
                }
                self.hasRestoredSession = true
                return
            }

            // No session, no opened URLs — show a single empty welcome window.
            self.makeEmptyWelcomeWindow()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Save session on quit
        let windows = WindowTracker.shared.getOpenWindows()
        SessionManager.shared.save(windows: windows)
    }

    /// Called by macOS when files are opened via Finder double-click, `open` CLI, or drag onto dock icon
    func application(_ application: NSApplication, open urls: [URL]) {
        didReceiveOpenURLs = true
        let markdownURLs = urls.filter {
            ["md", "markdown"].contains($0.pathExtension.lowercased())
        }
        guard !markdownURLs.isEmpty else { return }
        for url in markdownURLs {
            makeDocumentWindow(url: url)
        }
    }

    // MARK: - Window Factories

    func makeDocumentWindow(url: URL, theme: AppTheme? = nil) {
        // Resolve theme: explicit arg wins, then pending from session, else nil.
        let resolvedTheme: AppTheme? = theme
            ?? SessionManager.shared.getPendingTheme(for: url).flatMap { ThemeManager.theme(forStorageKey: $0) }

        let content = ContentView(initialURL: url, initialTheme: resolvedTheme)
        let hosting = NSHostingController(rootView: content)
        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.title = url.lastPathComponent
        window.minSize = NSSize(width: 600, height: 400)
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("")

        // Apply pending session frame if available, else A4 centered
        if let pendingFrame = SessionManager.shared.getPendingFrame(for: url) {
            window.setFrame(pendingFrame, display: true)
        } else {
            window.setContentSize(NSSize(width: 744, height: 1052))
            window.center()
        }

        WindowTracker.shared.register(window: window, fileURL: url)
        if let resolvedTheme = resolvedTheme {
            ThemeManager.shared.setActiveTheme(resolvedTheme, for: window)
        }
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: - AppKit Menu Bar

    private weak var openRecentMenu: NSMenu?
    private weak var themeMenu: NSMenu?

    func installMainMenu() {
        let mainMenu = NSMenu()

        // MARK: App Menu
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        let appName = ProcessInfo.processInfo.processName
        appMenu.addItem(withTitle: "About \(appName)",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                        keyEquivalent: "")
        appMenu.addItem(.separator())
        let hideItem = NSMenuItem(title: "Hide \(appName)",
                                  action: #selector(NSApplication.hide(_:)),
                                  keyEquivalent: "h")
        appMenu.addItem(hideItem)
        let hideOthers = NSMenuItem(title: "Hide Others",
                                    action: #selector(NSApplication.hideOtherApplications(_:)),
                                    keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthers)
        appMenu.addItem(withTitle: "Show All",
                        action: #selector(NSApplication.unhideAllApplications(_:)),
                        keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit \(appName)",
                        action: #selector(NSApplication.terminate(_:)),
                        keyEquivalent: "q")
        appMenuItem.submenu = appMenu

        // MARK: File Menu
        let fileMenuItem = NSMenuItem()
        mainMenu.addItem(fileMenuItem)
        let fileMenu = NSMenu(title: "File")
        let newItem = NSMenuItem(title: "New Window",
                                 action: #selector(menuNewWindow(_:)),
                                 keyEquivalent: "n")
        newItem.target = self
        fileMenu.addItem(newItem)

        let openItem = NSMenuItem(title: "Open...",
                                  action: #selector(menuOpenFile(_:)),
                                  keyEquivalent: "o")
        openItem.target = self
        fileMenu.addItem(openItem)

        let openRecentItem = NSMenuItem(title: "Open Recent", action: nil, keyEquivalent: "")
        let openRecentSubmenu = NSMenu(title: "Open Recent")
        openRecentSubmenu.delegate = self
        openRecentItem.submenu = openRecentSubmenu
        self.openRecentMenu = openRecentSubmenu
        fileMenu.addItem(openRecentItem)

        fileMenu.addItem(.separator())
        let closeItem = NSMenuItem(title: "Close",
                                   action: #selector(NSWindow.performClose(_:)),
                                   keyEquivalent: "w")
        fileMenu.addItem(closeItem)
        fileMenuItem.submenu = fileMenu

        // MARK: Edit Menu (standard Copy/Paste/Select All)
        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redo)
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu

        // MARK: View Menu
        let viewMenuItem = NSMenuItem()
        mainMenu.addItem(viewMenuItem)
        let viewMenu = NSMenu(title: "View")
        let toggleRaw = NSMenuItem(title: "Toggle Raw Markdown",
                                   action: #selector(menuToggleRaw(_:)),
                                   keyEquivalent: "t")
        toggleRaw.target = self
        viewMenu.addItem(toggleRaw)
        let reload = NSMenuItem(title: "Reload",
                                action: #selector(menuReload(_:)),
                                keyEquivalent: "r")
        reload.target = self
        viewMenu.addItem(reload)
        viewMenuItem.submenu = viewMenu

        // MARK: Theme Menu
        let themeMenuItem = NSMenuItem()
        mainMenu.addItem(themeMenuItem)
        let theme = NSMenu(title: "Theme")
        theme.delegate = self
        for t in AppTheme.allCases {
            let item = NSMenuItem(title: t.rawValue,
                                  action: #selector(menuSelectTheme(_:)),
                                  keyEquivalent: themeKeyEquivalent(t))
            item.keyEquivalentModifierMask = [.command, .option]
            item.target = self
            item.representedObject = t.storageKey
            theme.addItem(item)
        }
        theme.addItem(.separator())
        let applyAll = NSMenuItem(title: "Apply to All Windows",
                                  action: #selector(menuApplyThemeToAll(_:)),
                                  keyEquivalent: "")
        applyAll.target = self
        theme.addItem(applyAll)
        themeMenuItem.submenu = theme
        self.themeMenu = theme

        // MARK: Window Menu (standard — Minimize, Zoom, Bring All to Front)
        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        windowMenuItem.submenu = windowMenu
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
    }

    private func themeKeyEquivalent(_ t: AppTheme) -> String {
        switch t {
        case .system: return "0"
        case .light: return "1"
        case .dark: return "2"
        case .sand: return "3"
        case .catppuccinFrappe: return "4"
        case .catppuccinLatte: return "5"
        case .nord: return "6"
        case .snowStorm: return "7"
        case .aurora: return "8"
        case .auroraLight: return "9"
        }
    }

    // MARK: - Menu Actions

    @objc func menuNewWindow(_ sender: Any?) {
        makeEmptyWelcomeWindow()
    }

    @objc func menuOpenFile(_ sender: Any?) {
        let panel = NSOpenPanel()
        if let mdType = UTType(filenameExtension: "md") {
            panel.allowedContentTypes = [mdType]
        }
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        if panel.runModal() == .OK {
            for url in panel.urls {
                makeDocumentWindow(url: url)
            }
        }
    }

    @objc func menuOpenRecent(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        makeDocumentWindow(url: url)
    }

    @objc func menuClearRecents(_ sender: Any?) {
        NSDocumentController.shared.clearRecentDocuments(nil)
    }

    @objc func menuToggleRaw(_ sender: Any?) {
        if let window = NSApp.keyWindow,
           let cmds = WindowTracker.shared.commands[window] {
            cmds.toggleRawMarkdown()
        }
    }

    @objc func menuReload(_ sender: Any?) {
        if let window = NSApp.keyWindow,
           let cmds = WindowTracker.shared.commands[window] {
            cmds.reloadFile()
        }
    }

    @objc func menuSelectTheme(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String,
              let theme = ThemeManager.theme(forStorageKey: key) else { return }
        if let window = NSApp.keyWindow,
           let cmds = WindowTracker.shared.commands[window] {
            cmds.setTheme(theme)
        } else {
            ThemeManager.shared.currentTheme = theme
        }
    }

    @objc func menuApplyThemeToAll(_ sender: Any?) {
        var theme: AppTheme? = nil
        if let window = NSApp.keyWindow,
           let cmds = WindowTracker.shared.commands[window] {
            theme = cmds.getTheme()
        }
        guard let theme = theme else { return }
        ThemeManager.shared.currentTheme = theme
        NotificationCenter.default.post(name: .applyThemeToAllWindows, object: theme)
    }

    func makeEmptyWelcomeWindow() {
        let content = ContentView()
        let hosting = NSHostingController(rootView: content)
        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.title = "MarkdownViewer"
        window.minSize = NSSize(width: 600, height: 400)
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("")
        window.setContentSize(NSSize(width: 744, height: 1052))
        window.center()
        window.makeKeyAndOrderFront(nil)
    }


    // MARK: - NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === openRecentMenu {
            rebuildOpenRecentMenu(menu)
        } else if menu === themeMenu {
            refreshThemeCheckmarks(menu)
        }
    }

    private func rebuildOpenRecentMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        let urls = NSDocumentController.shared.recentDocumentURLs
        if urls.isEmpty {
            let empty = NSMenuItem(title: "No Recent Documents", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            for url in urls {
                let item = NSMenuItem(title: url.lastPathComponent,
                                      action: #selector(menuOpenRecent(_:)),
                                      keyEquivalent: "")
                item.target = self
                item.representedObject = url
                menu.addItem(item)
            }
        }
        menu.addItem(.separator())
        let clear = NSMenuItem(title: "Clear Menu",
                               action: #selector(menuClearRecents(_:)),
                               keyEquivalent: "")
        clear.target = self
        menu.addItem(clear)
    }

    private func refreshThemeCheckmarks(_ menu: NSMenu) {
        let active: AppTheme = {
            if let window = NSApp.keyWindow,
               let cmds = WindowTracker.shared.commands[window] {
                return cmds.getTheme()
            }
            return ThemeManager.shared.currentTheme
        }()
        for item in menu.items {
            if let key = item.representedObject as? String {
                item.state = (key == active.storageKey) ? .on : .off
            }
        }
    }
}

class DocumentState: ObservableObject {
    @Published var fileURL: URL?
    @Published var markdownContent: String = ""

    init() {}

    func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.init(filenameExtension: "md")!]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        if panel.runModal() == .OK, let url = panel.url {
            loadFile(url: url)
        }
    }

    func loadFile(url: URL) {
        do {
            let content = try String(contentsOf: url, encoding: .utf8)
            fileURL = url
            markdownContent = content
            NSDocumentController.shared.noteNewRecentDocumentURL(url)

            DispatchQueue.main.async {
                if let window = NSApp.keyWindow {
                    window.title = url.lastPathComponent
                }
            }
        } catch {
            print("Failed to load file: \(error)")
        }
    }

    func reloadFile() {
        guard let url = fileURL else { return }
        loadFile(url: url)
    }

    func toggleCheckbox(line: Int, checked: Bool) {
        guard let url = fileURL else { return }

        var lines = markdownContent.components(separatedBy: "\n")
        guard line >= 0 && line < lines.count else { return }

        let currentLine = lines[line]

        let newLine: String
        if checked {
            newLine = currentLine.replacingOccurrences(of: "[ ]", with: "[x]")
        } else {
            newLine = currentLine
                .replacingOccurrences(of: "[x]", with: "[ ]")
                .replacingOccurrences(of: "[X]", with: "[ ]")
        }

        lines[line] = newLine
        let newContent = lines.joined(separator: "\n")

        do {
            try newContent.write(to: url, atomically: true, encoding: .utf8)
            markdownContent = newContent
        } catch {
            print("Failed to save file: \(error)")
        }
    }
}
