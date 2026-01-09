import SwiftUI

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
    func applicationWillTerminate(_ notification: Notification) {
        // Save session on quit
        let windows = WindowTracker.shared.getOpenWindows()
        SessionManager.shared.save(windows: windows)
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

extension FocusedValues {
    var toggleRawMarkdown: (() -> Void)? {
        get { self[ToggleRawMarkdownKey.self] }
        set { self[ToggleRawMarkdownKey.self] = newValue }
    }

    var reloadFile: (() -> Void)? {
        get { self[ReloadFileKey.self] }
        set { self[ReloadFileKey.self] = newValue }
    }
}

@main
struct MarkdownViewerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Environment(\.openWindow) private var openWindow
    @StateObject private var themeManager = ThemeManager.shared
    @FocusedValue(\.toggleRawMarkdown) var toggleRawMarkdown
    @FocusedValue(\.reloadFile) var reloadFile

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onAppear {
                    restoreSessionIfNeeded()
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
                        themeManager.currentTheme = theme
                    } label: {
                        HStack {
                            Text(theme.rawValue)
                            if themeManager.currentTheme == theme {
                                Spacer()
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                    .keyboardShortcut(keyEquivalent(for: theme), modifiers: [.command, .option])
                }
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
        case .onedark: return "4"
        case .onedarkLight: return "5"
        case .catppuccinFrappe: return "6"
        case .catppuccinLatte: return "7"
        }
    }

    @State private var hasRestoredSession = false

    private func restoreSessionIfNeeded() {
        guard !hasRestoredSession else { return }
        hasRestoredSession = true

        // Delay to let the initial window settle
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            let savedWindows = SessionManager.shared.restore()
            guard !savedWindows.isEmpty else { return }

            // Remember the initial empty window to close it later
            let initialWindow = NSApp.windows.first { $0.title == "MarkdownViewer" || $0.title == "" }

            // Open each saved file
            for windowState in savedWindows {
                openWindow(id: "document", value: windowState.fileURL)
            }

            // Close the initial empty window after restored windows are open
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                initialWindow?.close()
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
