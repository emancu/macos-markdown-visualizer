import SwiftUI

@main
struct MarkdownViewerApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open...") {
                    NSApp.sendAction(#selector(AppCommands.openFile), to: nil, from: nil)
                }
                .keyboardShortcut("o", modifiers: .command)
            }
        }
    }
}

class AppCommands: NSObject {
    @objc static func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.init(filenameExtension: "md")!]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        if panel.runModal() == .OK, let url = panel.url {
            NotificationCenter.default.post(name: .openFile, object: url)
        }
    }
}

extension Notification.Name {
    static let openFile = Notification.Name("openFile")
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

            if let window = NSApp.keyWindow {
                window.title = url.lastPathComponent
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
