# MarkdownViewer - Requirements

## Functional Requirements

### FR1: Open Files from System
- Double-click `.md` file in Finder → app opens with file rendered
- `open file.md` from terminal → app opens with file rendered
- `open -a MarkdownViewer file.md` → app opens with file rendered
- If app already running → opens file in new window
- File must render immediately (no manual drag-drop or File → Open needed)

### FR2: View Toggle (CMD+T)
- User can switch between **rendered** (HTML) and **raw** (plain markdown) views
- Triggered via `CMD+T` or menu `View → Toggle Raw Markdown`
- Toggle is per-window (doesn't affect other windows)
- Re-rendering on toggle back is acceptable if no flicker
- Scroll position may reset to top on toggle

### FR2: Reload File (CMD+R)
- User can reload the current file from disk
- Triggered via `CMD+R` or menu `View → Reload`
- Updates content if file changed externally
- Re-renders the current view (rendered or raw)

### FR3: Rendered View
- Displays formatted markdown (headings, lists, tables, code blocks, images, etc.)
- Scrollable (vertical + horizontal if content overflows)
- Clickable links (open in default browser)
- Interactive checkboxes (toggle saves to file)
- Respects selected theme (Catppuccin, OneDark, etc.)
- `CMD+A` selects all text (native WebView behavior)

### FR4: Raw View
- Displays plain markdown text as-is
- Monospace font (13pt)
- Text starts at top-left (no centering)
- Scrollable (vertical + horizontal for long lines)
- Selectable: `CMD+A` selects all, `CMD+C` copies
- Read-only (not editable)

### FR5: User Experience
- Toggle should feel instant/responsive
- No flicker or visual glitches on any operation
- Clear focus - active view receives keyboard input
- Only one view rendered at a time (simple conditional rendering)

## Non-Functional Requirements

### NFR1: Performance
- **App launch**: Fast cold start
- **File open**: Immediate rendering when opening via Finder/terminal
- **New window**: Opens quickly with file content
- **Rendering**: Fast for typical markdown files
- **Toggle**: Instant switch between views
- No unnecessary re-renders
- Responsive UI during file operations

### NFR2: Simplicity
- This is a READER app, not an editor
- Simple code over clever optimizations
- Native macOS conventions where possible

### NFR3: Architecture
- SwiftUI for app structure
- WKWebView for rendered HTML (via NSViewRepresentable)
- NSTextView for raw text (via NSViewRepresentable)
- Both views in memory with opacity toggle for instant switching

### NFR4: Window Size
- New windows should have A4-ish proportions as default size

## Future Improvements

### Session Restoration (like TextMate)
- On quit: remember all currently open file windows (position + size)
- On launch: restore previously open files (if they still exist on disk)
- If a window is closed before quitting → don't restore that file
- Consider making this an option in preferences
- Reference: TextMate's session behavior
- Restored windows should remember their position and size from last session
