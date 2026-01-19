import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var documentState = DocumentState()
    @ObservedObject private var themeManager = ThemeManager.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var isTargeted = false
    @State private var showRawMarkdown = false
    @State private var windowTheme: AppTheme  // Per-window theme

    let initialURL: URL?

    init(initialURL: URL? = nil) {
        self.initialURL = initialURL
        // Initialize with current global theme
        _windowTheme = State(initialValue: ThemeManager.shared.currentTheme)
    }

    // Resolved theme for rendering
    private var effectiveTheme: String {
        return ThemeManager.shared.resolveTheme(for: windowTheme, systemColorScheme: colorScheme)
    }

    var body: some View {
        ZStack {
            if documentState.markdownContent.isEmpty {
                WelcomeView(documentState: documentState)
            } else {
                MarkdownWebView(
                    markdown: documentState.markdownContent,
                    theme: effectiveTheme,
                    showRaw: showRawMarkdown
                ) { line, checked in
                    documentState.toggleCheckbox(line: line, checked: checked)
                }
            }

            if isTargeted {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.accentColor, lineWidth: 3)
                    .background(Color.accentColor.opacity(0.1))
                    .padding(8)
            }
        }
        .frame(minWidth: 600, minHeight: 400)
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            handleDrop(providers: providers)
        }
        .focusedValue(\.toggleRawMarkdown) {
            showRawMarkdown.toggle()
        }
        .focusedValue(\.reloadFile) {
            documentState.reloadFile()
        }
        .focusedSceneValue(\.windowTheme, $windowTheme)
        .background(WindowAccessor(fileURL: documentState.fileURL))
        .task(id: initialURL) {
            if let url = initialURL, documentState.fileURL == nil {
                documentState.loadFile(url: url)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .applyThemeToAllWindows)) { notification in
            if let theme = notification.object as? AppTheme {
                windowTheme = theme
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }

        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            guard let data = item as? Data,
                  let url = URL(dataRepresentation: data, relativeTo: nil),
                  url.pathExtension.lowercased() == "md" else { return }

            DispatchQueue.main.async {
                documentState.loadFile(url: url)
            }
        }
        return true
    }
}

struct WelcomeView: View {
    @ObservedObject var documentState: DocumentState

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "doc.richtext")
                .font(.system(size: 64))
                .foregroundColor(.secondary)

            Text("Markdown Viewer")
                .font(.largeTitle)
                .fontWeight(.light)

            Text("Drop a .md file here or use File → Open")
                .foregroundColor(.secondary)

            Button("Open File...") {
                documentState.openFile()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(NSColor.textBackgroundColor))
    }
}

// MARK: - Window Accessor for Session Tracking

struct WindowAccessor: NSViewRepresentable {
    let fileURL: URL?

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let window = nsView.window, let url = fileURL else { return }

            // Register with tracker
            WindowTracker.shared.register(window: window, fileURL: url)

            // Set window title
            window.title = url.lastPathComponent

            // Apply pending frame from session restoration
            if let pendingFrame = SessionManager.shared.getPendingFrame(for: url) {
                window.setFrame(pendingFrame, display: true)
            }
        }
    }
}
