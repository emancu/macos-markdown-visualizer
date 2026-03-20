<p align="center">
  <img src="AppIcon.iconset/icon_256x256.png" alt="MarkdownViewer" width="128" />
</p>

<h1 align="center">MarkdownViewer</h1>

<p align="center">
  A lightweight, beautiful macOS app for viewing Markdown files.<br/>
  Think Typora, but focused entirely on <em>reading</em>.
</p>

---

## Features

- **10 themes** — System, Light, Dark, Sand, Catppuccin, Nord, Aurora, Snow Storm
- **Session restore** — reopens files and scroll positions
- **Mermaid diagrams** — rendered inline
- **Interactive task lists** — checkboxes save back to file
- **Per-window themes** — each window can use a different theme
- **File association** — open `.md` files from Finder, CLI, or dock

## Install

Download the latest `MarkdownViewer.zip` from [Releases](https://github.com/emancu/macos-markdown-visualizer/releases), extract, and move to `/Applications`.

## Build from source

```bash
swiftc -parse-as-library -o build/MarkdownViewer.app/Contents/MacOS/MarkdownViewer \
  -target arm64-apple-macosx13.0 \
  -sdk $(xcrun --show-sdk-path) \
  -framework SwiftUI -framework WebKit -framework AppKit -framework Combine \
  MarkdownViewer/*.swift
```

## License

MIT
