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
- **Session restore** — reopens files at saved positions, sizes, and themes
- **Mermaid diagrams** — rendered inline
- **Interactive task lists** — checkboxes save back to file
- **Per-window themes** — each window can use a different theme
- **File association** — open `.md` files from Finder, CLI, or dock
- **A4 default window** — new windows open at readable, document-sized proportions

## Install

Download the latest `MarkdownViewer.zip` from [Releases](https://github.com/emancu/macos-markdown-visualizer/releases), extract, and move to `/Applications`.

## Build from source

```bash
./build.sh
```

Uses only system tools (`swiftc`, `iconutil`). The icon PNGs are committed to
the repo; `librsvg` is only needed if you want to regenerate them from
`AppIcon.svg` (`brew install librsvg`). The script copies `Info.plist` and
compiles a release binary into `build/MarkdownViewer.app`. Install with:

```bash
cp -R build/MarkdownViewer.app /Applications/
```

## Architecture

The app is **AppKit-driven** despite using SwiftUI for views. Why: SwiftUI's
`Scene`-based window management auto-opens a window for the first declared scene,
overwrites menu bars in subtle ways, and fights cold-launch routing. After several
iterations, the cleanest macOS-native pattern turned out to be:

- `main.swift` boots `NSApplication` directly — **no `@main` SwiftUI `App`**.
- `AppDelegate` owns the menu bar (built programmatically) and all window creation.
- `NSWindow` instances host SwiftUI `ContentView` via `NSHostingController`.
- Per-window state (theme, raw/rendered toggle, reload) is dispatched via
  `NSApp.keyWindow` → `WindowTracker.commands[window]`, bypassing `@FocusedValue`
  which doesn't reliably propagate through `NSHostingController`.

This keeps SwiftUI where it shines (declarative view rendering, theme CSS,
WKWebView wiring) and uses AppKit where it must (window lifecycle, menus, focus).

## License

MIT
