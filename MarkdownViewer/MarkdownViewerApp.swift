import SwiftUI

// FocusedValue for per-window toggle (only affects focused window)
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

extension Notification.Name {
    static let openMarkdownFile = Notification.Name("openMarkdownFile")
}

class AppDelegate: NSObject, NSApplicationDelegate {
    // Store URLs that arrive before SwiftUI is ready
    static var pendingURLs: [URL] = []
    static var isReady = false

    func application(_ application: NSApplication, open urls: [URL]) {
        let mdURLs = urls.filter {
            $0.pathExtension.lowercased() == "md" || $0.pathExtension.lowercased() == "markdown"
        }

        if AppDelegate.isReady {
            // App is ready, post notifications immediately
            for url in mdURLs {
                NotificationCenter.default.post(name: .openMarkdownFile, object: url)
            }
        } else {
            // Store for later processing
            AppDelegate.pendingURLs.append(contentsOf: mdURLs)
        }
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
                    // Mark app as ready and process any pending URLs
                    AppDelegate.isReady = true
                    for url in AppDelegate.pendingURLs {
                        openWindow(id: "document", value: url)
                    }
                    AppDelegate.pendingURLs.removeAll()
                }
                .onReceive(NotificationCenter.default.publisher(for: .openMarkdownFile)) { notification in
                    if let url = notification.object as? URL {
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
                .onReceive(NotificationCenter.default.publisher(for: .openMarkdownFile)) { notification in
                    if let url = notification.object as? URL {
                        openWindow(id: "document", value: url)
                    }
                }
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
}

class DocumentState: ObservableObject {
    @Published var fileURL: URL?
    @Published var markdownContent: String = ""

    init(url: URL? = nil) {
        if let url = url {
            loadFile(url: url)
        }
    }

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
