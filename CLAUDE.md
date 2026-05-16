# MarkdownViewer - macOS Markdown Renderer

A lightweight, beautiful macOS app for viewing Markdown files with theme support.

## Project Overview

**Purpose**: A Typora-like Markdown viewer for macOS - focused on *reading* markdown, not editing.

**Philosophy**: Simple, fast, no unnecessary complexity. Uses WebKit for rendering which gives us CSS flexibility and native performance.

## Tech Stack

- **SwiftUI** - App structure, menus, window management
- **WKWebView** - HTML/CSS rendering engine
- **Custom Markdown Parser** - Regex-based, converts to HTML
- **CSS Themes** - Theme switching via `data-theme` attribute

## Architecture

### Rendering Pipeline

```
Markdown → parseMarkdown() → HTML string → WKWebView → Rendered output
```

Key insight: Code blocks are extracted first using placeholder tokens (`§§§CODEBLOCK_UUID§§§`) to protect them from markdown processing, then restored after all other transformations.

### Theme System

- `ThemeManager.swift` - Singleton managing global default theme
- **Per-window themes**: Each window can override the global theme
- Themes defined in CSS using `body[data-theme="theme-name"]` selectors
- 10 themes: System, Light, Dark, Sand, Catppuccin Frappé, Catppuccin Latte, Nord, Snow Storm, Aurora, Aurora Light
- Theme menu is a top-level menu item (not under View)
- Keyboard shortcuts: `Cmd+Option+0-9`
- Theme menu acts on **focused window** (per-window) or **global default** (if no window focused)

### Key Files

| File | Purpose |
|------|---------|
| `MarkdownViewerApp.swift` | App entry, window management, menus |
| `ContentView.swift` | Main view with drag/drop support |
| `WebView.swift` | WKWebView wrapper, theme application |
| `MarkdownRenderer.swift` | Markdown→HTML conversion + all CSS |
| `ThemeManager.swift` | Theme state management |

## Build Process

Direct compilation with `swiftc` - no Xcode project needed for building:

```bash
swiftc -o build/MarkdownViewer.app/Contents/MacOS/MarkdownViewer \
  -target arm64-apple-macosx13.0 \
  -sdk $(xcrun --show-sdk-path) \
  -framework SwiftUI -framework WebKit -framework AppKit -framework Combine \
  MarkdownViewer/*.swift
```

Note: `-parse-as-library` is intentionally omitted. The app uses
`MarkdownViewer/main.swift` as the explicit top-level entry point
(creates `NSApplication`, sets `AppDelegate`, calls `app.run()`).
The two are mutually exclusive — `-parse-as-library` rejects
top-level code in `main.swift`. There is no `@main` SwiftUI `App`
struct; `AppDelegate` is the sole app controller.

## App Icon

- **Style**: Document/page with markdown content representation
- **Elements**: `#` heading, text lines, code block with `const author = "emancu"`, `.md` badge
- **Colors**: Violet gradient (`#ddd6fe` → `#c4b5fd`)
- **Source**: `AppIcon.svg` → convert with `rsvg-convert` → `iconutil` for `.icns`

### Icon Generation

```bash
# Generate all sizes
for size in 16 32 64 128 256 512 1024; do
  rsvg-convert -w $size -h $size AppIcon.svg -o AppIcon.iconset/icon_${size}x${size}.png
done

# Create icns
iconutil -c icns AppIcon.iconset -o build/MarkdownViewer.app/Contents/Resources/AppIcon.icns
```

## Color Palette

Primary violet shades used throughout:
- `#ddd6fe` - Lightest (page background top)
- `#c4b5fd` - Light (page background bottom)
- `#a78bfa` - Medium
- `#8b5cf6` - Dark
- `#7c3aed` - Darkest (headings, accents)

Alternative pink palette (available but not used):
- `#f9a8d4` - Soft pink
- `#ec4899` - Rose

## Markdown Features Supported

- Headers (h1-h6)
- Bold, italic, strikethrough
- Links and images
- Code blocks with language hints
- Inline code
- Blockquotes
- Ordered and unordered lists
- Task lists (checkboxes - interactive, saves to file)
- Tables
- Horizontal rules
- Mermaid diagrams (renders via mermaid.js)

## QuickLook

Decision: Use [QLMarkdown](https://github.com/sbarex/QLMarkdown) (`brew install --cask qlmarkdown`) for QuickLook preview. Building a QuickLook extension requires complex Apple signing/notarization requirements not worth the effort.

## Future Improvements

- **Mermaid diagrams** - Detect `mermaid` code blocks, render via mermaid.js CDN
- **Syntax highlighting** - Consider highlight.js for code blocks
- **A4 default window size** - CMD+N should open windows with A4 portrait proportions (~700×990). SwiftUI's `.defaultSize()` doesn't reliably work; may need AppKit-level window configuration
- **CMD+O replaces content** - When pressing CMD+O in a focused window, load the file into that window instead of opening a new one. Requires proper `@FocusedValue` timing with `NSOpenPanel` modal

## Future Considerations

- The app is a *viewer*, not an editor
- Keep it simple - resist feature creep
- WebKit gives us flexibility for any HTML/CSS/JS features
- Performance is critical - avoid unnecessary re-renders
