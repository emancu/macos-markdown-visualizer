import SwiftUI

// MARK: - Notifications

extension Notification.Name {
    static let applyThemeToAllWindows = Notification.Name("applyThemeToAllWindows")
    static let openFilesFromSystem = Notification.Name("openFilesFromSystem")
}

// MARK: - Window Tracking for Session Restoration

class WindowTracker: ObservableObject {
    static let shared = WindowTracker()

    // Map window to file URL
    private var windowFiles: [NSWindow: URL] = [:]

    func register(window: NSWindow, fileURL: URL) {
        windowFiles[window] = fileURL
    }

    func unregister(window: NSWindow) {
        windowFiles.removeValue(forKey: window)
    }

    func getOpenWindows() -> [WindowState] {
        windowFiles.compactMap { window, url -> WindowState? in
            guard window.isVisible else { return nil }
            return WindowState(fileURL: url, frame: window.frame)
        }
    }
}

// MARK: - App Delegate for Lifecycle

class AppDelegate: NSObject, NSApplicationDelegate {
    // Pre-loaded session (loaded before windows appear)
    var sessionToRestore: [WindowState] = []
    var hasRestoredSession = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Load session BEFORE any windows are created
        sessionToRestore = SessionManager.shared.restore()
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Save session on quit
        let windows = WindowTracker.shared.getOpenWindows()
        SessionManager.shared.save(windows: windows)
    }

    /// Called by macOS when files are opened via Finder double-click, `open` CLI, or drag onto dock icon
    func application(_ application: NSApplication, open urls: [URL]) {
        let markdownURLs = urls.filter {
            ["md", "markdown"].contains($0.pathExtension.lowercased())
        }
        guard !markdownURLs.isEmpty else { return }
        NotificationCenter.default.post(name: .openFilesFromSystem, object: markdownURLs)
    }
}

// MARK: - FocusedValues

// FocusedValue for per-window toggle
struct ToggleRawMarkdownKey: FocusedValueKey {
    typealias Value = () -> Void
}

// FocusedValue for per-window reload
struct ReloadFileKey: FocusedValueKey {
    typealias Value = () -> Void
}

// FocusedSceneValue for per-window theme (scene-level, not view-level focus)
struct WindowThemeKey: FocusedValueKey {
    typealias Value = Binding<AppTheme>
}

extension FocusedValues {
    var toggleRawMarkdown: (() -> Void)? {
        get { self[ToggleRawMarkdownKey.self] }
        set { self[ToggleRawMarkdownKey.self] = newValue }
    }

    var reloadFile: (() -> Void)? {
        get { self[ReloadFileKey.self] }
        set { self[ReloadFileKey.self] = newValue }
    }

    var windowTheme: Binding<AppTheme>? {
        get { self[WindowThemeKey.self] }
        set { self[WindowThemeKey.self] = newValue }
    }
}

@main
struct MarkdownViewerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Environment(\.openWindow) private var openWindow
    @StateObject private var themeManager = ThemeManager.shared
    @FocusedValue(\.toggleRawMarkdown) var toggleRawMarkdown
    @FocusedValue(\.reloadFile) var reloadFile
    @FocusedValue(\.windowTheme) var windowTheme  // Reads from focusedSceneValue in ContentView

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onAppear {
                    restoreSessionIfNeeded()
                }
                .onReceive(NotificationCenter.default.publisher(for: .openFilesFromSystem)) { notification in
                    guard let urls = notification.object as? [URL] else { return }
                    for url in urls {
                        openWindow(id: "document", value: url)
                    }
                }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Window") {
                    openWindow(id: "main")
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("Open...") {
                    openFile()
                }
                .keyboardShortcut("o", modifiers: .command)
            }

            CommandMenu("View") {
                Button("Toggle Raw Markdown") {
                    toggleRawMarkdown?()
                }
                .keyboardShortcut("t", modifiers: .command)
                .disabled(toggleRawMarkdown == nil)

                Button("Reload") {
                    reloadFile?()
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(reloadFile == nil)
            }

            CommandMenu("Theme") {
                ForEach(AppTheme.allCases, id: \.self) { theme in
                    Button {
                        if let windowTheme = windowTheme {
                            // Set theme for focused window
                            windowTheme.wrappedValue = theme
                        } else {
                            // No focused window, set default for new windows
                            themeManager.currentTheme = theme
                        }
                    } label: {
                        HStack {
                            Text(theme.rawValue)
                            let currentTheme = windowTheme?.wrappedValue ?? themeManager.currentTheme
                            if currentTheme == theme {
                                Spacer()
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                    .keyboardShortcut(keyEquivalent(for: theme), modifiers: [.command, .option])
                }

                Divider()

                Button("Apply to All Windows") {
                    guard let theme = windowTheme?.wrappedValue else { return }
                    // Update global default for new windows
                    themeManager.currentTheme = theme
                    // Apply to all open windows by posting notification
                    NotificationCenter.default.post(name: .applyThemeToAllWindows, object: theme)
                }
                .disabled(windowTheme == nil)
            }
        }

        WindowGroup(id: "main") {
            ContentView()
        }

        WindowGroup(id: "document", for: URL.self) { $url in
            ContentView(initialURL: url)
        }
    }

    private func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.init(filenameExtension: "md")!]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false

        if panel.runModal() == .OK {
            for url in panel.urls {
                openWindow(id: "document", value: url)
            }
        }
    }

    private func keyEquivalent(for theme: AppTheme) -> KeyEquivalent {
        switch theme {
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

    private func restoreSessionIfNeeded() {
        // Use pre-loaded session from AppDelegate (loaded before windows appeared)
        guard !appDelegate.hasRestoredSession else { return }
        guard !appDelegate.sessionToRestore.isEmpty else { return }
        appDelegate.hasRestoredSession = true

        // Capture the initial empty window before opening restored windows
        let initialWindow = NSApp.windows.first { $0.title == "MarkdownViewer" || $0.title == "" }

        // Open each saved file using SwiftUI's openWindow
        for windowState in appDelegate.sessionToRestore {
            openWindow(id: "document", value: windowState.fileURL)
        }

        // Close the initial empty window after restored windows are opening
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            initialWindow?.close()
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
