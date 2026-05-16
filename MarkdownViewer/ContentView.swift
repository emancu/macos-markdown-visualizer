import SwiftUI
import UniformTypeIdentifiers

class ViewState: ObservableObject {
    @Published var showRawMarkdown = false
}

class WindowThemeState: ObservableObject {
    @Published var theme: AppTheme
    init(theme: AppTheme) { self.theme = theme }
}

struct ContentView: View {
    @StateObject private var documentState = DocumentState()
    @StateObject private var viewState = ViewState()
    @ObservedObject private var themeManager = ThemeManager.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var isTargeted = false
    @StateObject private var windowThemeState: WindowThemeState

    let initialURL: URL?
    let initialTheme: AppTheme?

    init(initialURL: URL? = nil, initialTheme: AppTheme? = nil) {
        self.initialURL = initialURL
        self.initialTheme = initialTheme
        // Use explicit per-window theme if provided (session restore), else global default
        _windowThemeState = StateObject(wrappedValue: WindowThemeState(
            theme: initialTheme ?? ThemeManager.shared.currentTheme
        ))
    }

    // Resolved theme for rendering
    private var effectiveTheme: String {
        return ThemeManager.shared.resolveTheme(for: windowThemeState.theme, systemColorScheme: colorScheme)
    }

    var body: some View {
        ZStack {
            if documentState.markdownContent.isEmpty {
                WelcomeView(documentState: documentState)
            } else {
                MarkdownWebView(
                    markdown: documentState.markdownContent,
                    theme: effectiveTheme,
                    showRaw: viewState.showRawMarkdown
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
        .background(WindowAccessor(
            initialURL: initialURL,
            fileURL: documentState.fileURL,
            viewState: viewState,
            documentState: documentState,
            themeState: windowThemeState
        ))
        .task(id: initialURL) {
            if let url = initialURL, documentState.fileURL == nil {
                documentState.loadFile(url: url)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .applyThemeToAllWindows)) { notification in
            if let theme = notification.object as? AppTheme {
                windowThemeState.theme = theme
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
    let initialURL: URL?
    let fileURL: URL?
    let viewState: ViewState
    let documentState: DocumentState
    @ObservedObject var themeState: WindowThemeState

    class Coordinator {
        var didApplyDefaultSize = false
        var didRegisterCommands = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        let ts = themeState
        DispatchQueue.main.async {
            guard let window = nsView.window else { return }
            window.minSize = NSSize(width: 600, height: 400)

            // Register per-window commands (CMD+T, CMD+R, theme) once.
            if !context.coordinator.didRegisterCommands {
                let vs = viewState
                let ds = documentState
                WindowTracker.shared.registerCommands(window, commands: WindowCommands(
                    toggleRawMarkdown: { vs.showRawMarkdown.toggle() },
                    reloadFile: { ds.reloadFile() },
                    setTheme: { ts.theme = $0 },
                    getTheme: { ts.theme }
                ))
                context.coordinator.didRegisterCommands = true
            }

            if let url = fileURL {
                WindowTracker.shared.register(window: window, fileURL: url)
                window.title = url.lastPathComponent
            }

            // Keep ThemeManager's per-window tracking in sync so SessionManager
            // can read it on quit for persistence.
            ThemeManager.shared.setActiveTheme(ts.theme, for: window)
        }
    }
}
