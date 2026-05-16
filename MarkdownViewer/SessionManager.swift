import Foundation
import AppKit

struct WindowState: Codable {
    let filePath: String  // Use path string for reliable Codable
    let x: CGFloat
    let y: CGFloat
    let width: CGFloat
    let height: CGFloat
    let theme: String?  // Per-window theme storageKey (nil = follow global default)

    var fileURL: URL {
        URL(fileURLWithPath: filePath)
    }

    var frame: NSRect {
        NSRect(x: x, y: y, width: width, height: height)
    }

    init(fileURL: URL, frame: NSRect, theme: String? = nil) {
        self.filePath = fileURL.path
        self.x = frame.origin.x
        self.y = frame.origin.y
        self.width = frame.size.width
        self.height = frame.size.height
        self.theme = theme
    }
}

class SessionManager {
    static let shared = SessionManager()

    // Pending frames/themes to apply when windows open
    var pendingFrames: [String: NSRect] = [:]
    var pendingThemes: [String: String] = [:]

    private var storageURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let appFolder = appSupport.appendingPathComponent("MarkdownViewer")
        try? FileManager.default.createDirectory(at: appFolder, withIntermediateDirectories: true)
        return appFolder.appendingPathComponent("session.json")
    }

    func save(windows: [WindowState]) {
        do {
            let data = try JSONEncoder().encode(windows)
            try data.write(to: storageURL)
        } catch {
            print("Failed to save session: \(error)")
        }
    }

    func restore() -> [WindowState] {
        do {
            let data = try Data(contentsOf: storageURL)
            let windows = try JSONDecoder().decode([WindowState].self, from: data)
            // Filter out files that no longer exist
            let validWindows = windows.filter { FileManager.default.fileExists(atPath: $0.filePath) }

            // Store pending frames/themes for later application
            for state in validWindows {
                pendingFrames[state.filePath] = state.frame
                if let theme = state.theme {
                    pendingThemes[state.filePath] = theme
                }
            }

            return validWindows
        } catch {
            return []
        }
    }

    func getPendingFrame(for url: URL) -> NSRect? {
        return pendingFrames.removeValue(forKey: url.path)
    }

    func getPendingTheme(for url: URL) -> String? {
        return pendingThemes.removeValue(forKey: url.path)
    }

    func clear() {
        try? FileManager.default.removeItem(at: storageURL)
    }
}
