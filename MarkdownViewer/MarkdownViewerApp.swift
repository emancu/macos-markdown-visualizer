import SwiftUI

@main
struct MarkdownViewerApp: App {
    @Environment(\.openWindow) private var openWindow
    @StateObject private var themeManager = ThemeManager.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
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
