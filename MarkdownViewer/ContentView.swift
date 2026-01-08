import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var documentState: DocumentState
    @ObservedObject private var themeManager = ThemeManager.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var isTargeted = false
    @State private var showRawMarkdown = false

    init(initialURL: URL? = nil) {
        _documentState = StateObject(wrappedValue: DocumentState(url: initialURL))
    }

    var body: some View {
        ZStack {
            if documentState.markdownContent.isEmpty {
                WelcomeView(documentState: documentState)
            } else {
                // Both views in memory - toggle with opacity for instant switching
                MarkdownWebView(
                    markdown: documentState.markdownContent,
                    theme: themeManager.resolveTheme(systemColorScheme: colorScheme)
                ) { line, checked in
                    documentState.toggleCheckbox(line: line, checked: checked)
                }
                .opacity(showRawMarkdown ? 0 : 1)
                .allowsHitTesting(!showRawMarkdown)

                RawMarkdownView(markdown: documentState.markdownContent)
                    .opacity(showRawMarkdown ? 1 : 0)
                    .allowsHitTesting(showRawMarkdown)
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

struct RawMarkdownView: NSViewRepresentable {
    let markdown: String

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()

        guard let textView = scrollView.documentView as? NSTextView else {
            return scrollView
        }

        // Read-only but selectable
        textView.isEditable = false
        textView.isSelectable = true

        // Styling
        textView.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        textView.textColor = NSColor.textColor
        textView.backgroundColor = NSColor.textBackgroundColor
        textView.textContainerInset = NSSize(width: 8, height: 8)

        // Horizontal scrolling for long lines
        textView.isHorizontallyResizable = true
        textView.textContainer?.widthTracksTextView = false
        textView.textContainer?.containerSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )

        // Both scrollbars available
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }

        // Only update if content changed (avoid unnecessary re-renders)
        if textView.string != markdown {
            textView.string = markdown
        }
    }
}
