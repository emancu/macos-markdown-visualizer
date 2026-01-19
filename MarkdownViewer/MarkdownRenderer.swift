import Foundation

struct MarkdownRenderer {
    static func renderToHTML(_ markdown: String, theme: String = "light") -> String {
        let htmlBody = parseMarkdown(markdown)
        return wrapInHTML(htmlBody, theme: theme)
    }

    static func renderRawToHTML(_ markdown: String, theme: String = "light") -> String {
        // Escape HTML entities
        let escaped = markdown
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")

        // Wrap in <pre> with monospace styling
        return wrapInHTML("<pre class=\"raw-markdown\">\(escaped)</pre>", theme: theme)
    }

    private static func parseMarkdown(_ markdown: String) -> String {
        // Extract code blocks and replace with placeholders to protect them from markdown processing
        var codeBlocks: [String: String] = [:]
        var result = extractCodeBlocks(markdown, into: &codeBlocks)

        // Escape HTML entities (code blocks are now placeholders, so won't be affected)
        result = result
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")

        // Inline code (process before other formatting to protect backtick content)
        result = processInlineCode(result)

        // Headers
        result = result.replacingOccurrences(of: "(?m)^###### (.+)$", with: "<h6>$1</h6>", options: .regularExpression)
        result = result.replacingOccurrences(of: "(?m)^##### (.+)$", with: "<h5>$1</h5>", options: .regularExpression)
        result = result.replacingOccurrences(of: "(?m)^#### (.+)$", with: "<h4>$1</h4>", options: .regularExpression)
        result = result.replacingOccurrences(of: "(?m)^### (.+)$", with: "<h3>$1</h3>", options: .regularExpression)
        result = result.replacingOccurrences(of: "(?m)^## (.+)$", with: "<h2>$1</h2>", options: .regularExpression)
        result = result.replacingOccurrences(of: "(?m)^# (.+)$", with: "<h1>$1</h1>", options: .regularExpression)

        // Bold and italic
        result = result.replacingOccurrences(of: "\\*\\*\\*(.+?)\\*\\*\\*", with: "<strong><em>$1</em></strong>", options: .regularExpression)
        result = result.replacingOccurrences(of: "\\*\\*(.+?)\\*\\*", with: "<strong>$1</strong>", options: .regularExpression)
        result = result.replacingOccurrences(of: "\\*(.+?)\\*", with: "<em>$1</em>", options: .regularExpression)
        result = result.replacingOccurrences(of: "__(.+?)__", with: "<strong>$1</strong>", options: .regularExpression)
        result = result.replacingOccurrences(of: "_(.+?)_", with: "<em>$1</em>", options: .regularExpression)

        // Strikethrough
        result = result.replacingOccurrences(of: "~~(.+?)~~", with: "<del>$1</del>", options: .regularExpression)

        // Links and images
        result = result.replacingOccurrences(of: "!\\[([^\\]]*?)\\]\\(([^)]+?)\\)", with: "<img src=\"$2\" alt=\"$1\">", options: .regularExpression)
        result = result.replacingOccurrences(of: "\\[([^\\]]+?)\\]\\(([^)]+?)\\)", with: "<a href=\"$2\">$1</a>", options: .regularExpression)

        // Horizontal rules
        result = result.replacingOccurrences(of: "(?m)^(---+|\\*\\*\\*+|___+)$", with: "<hr>", options: .regularExpression)

        // Blockquotes
        result = processBlockquotes(result)

        // Tables
        result = processTables(result)

        // Lists with line number tracking
        result = processLists(result, originalMarkdown: markdown)

        // Paragraphs
        result = processParagraphs(result)

        // Restore code blocks from placeholders
        result = restoreCodeBlocks(result, from: codeBlocks)

        return result
    }

    private static func extractCodeBlocks(_ text: String, into storage: inout [String: String]) -> String {
        var result = text
        let pattern = "```(\\w*)\\n([\\s\\S]*?)```"

        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return text
        }

        let matches = regex.matches(in: text, options: [], range: NSRange(text.startIndex..., in: text))

        // Process in reverse to maintain valid ranges
        for match in matches.reversed() {
            guard let fullRange = Range(match.range, in: result),
                  let langRange = Range(match.range(at: 1), in: result),
                  let codeRange = Range(match.range(at: 2), in: result) else { continue }

            let lang = String(result[langRange]).lowercased()
            let code = String(result[codeRange])

            let htmlBlock: String
            if lang == "mermaid" {
                // Mermaid diagrams: use div with class, don't escape (Mermaid needs raw syntax)
                htmlBlock = "<div class=\"mermaid\">\(code)</div>"
            } else {
                // Regular code blocks: escape HTML entities
                var escapedCode = code
                escapedCode = escapedCode.replacingOccurrences(of: "&", with: "&amp;")
                escapedCode = escapedCode.replacingOccurrences(of: "<", with: "&lt;")
                escapedCode = escapedCode.replacingOccurrences(of: ">", with: "&gt;")

                let langClass = lang.isEmpty ? "" : " class=\"language-\(lang)\""
                htmlBlock = "<pre><code\(langClass)>\(escapedCode)</code></pre>"
            }

            // Generate unique placeholder (using § symbols to avoid HTML escaping)
            let placeholder = "§§§CODEBLOCK_\(UUID().uuidString)§§§"
            storage[placeholder] = htmlBlock

            result.replaceSubrange(fullRange, with: placeholder)
        }

        return result
    }

    private static func processInlineCode(_ text: String) -> String {
        var result = text
        let pattern = "`([^`]+)`"

        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return text
        }

        let matches = regex.matches(in: text, options: [], range: NSRange(text.startIndex..., in: text))

        for match in matches.reversed() {
            guard let fullRange = Range(match.range, in: result),
                  let codeRange = Range(match.range(at: 1), in: result) else { continue }

            let code = String(result[codeRange])
            // Content is already HTML-escaped from earlier, just wrap it
            let replacement = "<code>\(code)</code>"
            result.replaceSubrange(fullRange, with: replacement)
        }

        return result
    }

    private static func restoreCodeBlocks(_ text: String, from storage: [String: String]) -> String {
        var result = text
        for (placeholder, htmlBlock) in storage {
            result = result.replacingOccurrences(of: placeholder, with: htmlBlock)
        }
        return result
    }

    private static func processTables(_ text: String) -> String {
        let lines = text.components(separatedBy: "\n")
        var result: [String] = []
        var tableLines: [String] = []
        var inTable = false

        func isTableRow(_ line: String) -> Bool {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            return trimmed.hasPrefix("|") && trimmed.hasSuffix("|")
        }

        func isSeparatorRow(_ line: String) -> Bool {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            // Check for |---|---| pattern
            return trimmed.hasPrefix("|") && trimmed.contains("-") &&
                   !trimmed.contains(where: { $0.isLetter })
        }

        func parseTableRow(_ line: String, isHeader: Bool) -> String {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            // Remove leading and trailing |
            let content = String(trimmed.dropFirst().dropLast())
            let cells = content.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }

            let tag = isHeader ? "th" : "td"
            let cellsHTML = cells.map { "<\(tag)>\($0)</\(tag)>" }.joined()
            return "<tr>\(cellsHTML)</tr>"
        }

        func flushTable() {
            guard tableLines.count >= 2 else {
                result.append(contentsOf: tableLines)
                tableLines.removeAll()
                return
            }

            // Find separator row
            var separatorIndex = -1
            for (i, line) in tableLines.enumerated() {
                if isSeparatorRow(line) {
                    separatorIndex = i
                    break
                }
            }

            if separatorIndex == -1 || separatorIndex == 0 {
                // No valid separator, not a real table
                result.append(contentsOf: tableLines)
                tableLines.removeAll()
                return
            }

            var tableHTML = "<table>"

            // Header rows (before separator)
            tableHTML += "<thead>"
            for i in 0..<separatorIndex {
                tableHTML += parseTableRow(tableLines[i], isHeader: true)
            }
            tableHTML += "</thead>"

            // Body rows (after separator)
            if separatorIndex + 1 < tableLines.count {
                tableHTML += "<tbody>"
                for i in (separatorIndex + 1)..<tableLines.count {
                    tableHTML += parseTableRow(tableLines[i], isHeader: false)
                }
                tableHTML += "</tbody>"
            }

            tableHTML += "</table>"
            result.append(tableHTML)
            tableLines.removeAll()
        }

        for line in lines {
            if isTableRow(line) {
                inTable = true
                tableLines.append(line)
            } else {
                if inTable {
                    flushTable()
                    inTable = false
                }
                result.append(line)
            }
        }

        // Flush any remaining table
        if inTable {
            flushTable()
        }

        return result.joined(separator: "\n")
    }

    private static func processBlockquotes(_ text: String) -> String {
        let lines = text.components(separatedBy: "\n")
        var inBlockquote = false
        var result: [String] = []

        for line in lines {
            if line.hasPrefix("&gt; ") {
                if !inBlockquote {
                    result.append("<blockquote>")
                    inBlockquote = true
                }
                result.append(String(line.dropFirst(5)))
            } else {
                if inBlockquote {
                    result.append("</blockquote>")
                    inBlockquote = false
                }
                result.append(line)
            }
        }

        if inBlockquote {
            result.append("</blockquote>")
        }

        return result.joined(separator: "\n")
    }

    private static func processLists(_ text: String, originalMarkdown: String) -> String {
        let lines = text.components(separatedBy: "\n")
        let originalLines = originalMarkdown.components(separatedBy: "\n")
        var result: [String] = []
        var listStack: [(type: String, indent: Int)] = []
        var originalLineIndex = 0

        func closeListsToLevel(_ targetIndent: Int) {
            while let last = listStack.last, last.indent >= targetIndent {
                result.append("</\(last.type)>")
                listStack.removeLast()
            }
        }

        func getIndentLevel(_ line: String) -> Int {
            var count = 0
            for char in line {
                if char == " " { count += 1 }
                else if char == "\t" { count += 4 }
                else { break }
            }
            return count
        }

        func parseListItem(_ line: String) -> (type: String, content: String, indent: Int)? {
            let indent = getIndentLevel(line)
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("+ ") {
                return ("ul", String(trimmed.dropFirst(2)), indent)
            }
            if let match = trimmed.range(of: "^\\d+\\. ", options: .regularExpression) {
                return ("ol", String(trimmed[match.upperBound...]), indent)
            }
            return nil
        }

        func findOriginalLineNumber(for processedLine: String, startingFrom: Int) -> Int {
            for i in startingFrom..<originalLines.count {
                let orig = originalLines[i]
                // Check if this original line could match (has checkbox syntax)
                if orig.contains("[ ]") || orig.contains("[x]") || orig.contains("[X]") {
                    return i
                }
            }
            return startingFrom
        }

        func processCheckbox(_ content: String, lineNum: Int) -> String {
            if content.hasPrefix("[ ] ") {
                let text = String(content.dropFirst(4))
                return "<input type=\"checkbox\" data-line=\"\(lineNum)\" onclick=\"toggleCheckbox(this)\"> \(text)"
            } else if content.hasPrefix("[x] ") || content.hasPrefix("[X] ") {
                let text = String(content.dropFirst(4))
                return "<input type=\"checkbox\" data-line=\"\(lineNum)\" checked onclick=\"toggleCheckbox(this)\"> \(text)"
            }
            return content
        }

        for (index, line) in lines.enumerated() {
            if let item = parseListItem(line) {
                // Find original line number for checkboxes
                let hasCheckbox = item.content.hasPrefix("[ ] ") || item.content.hasPrefix("[x] ") || item.content.hasPrefix("[X] ")
                var lineNum = index

                if hasCheckbox {
                    // Search for matching line in original
                    for i in originalLineIndex..<originalLines.count {
                        let orig = originalLines[i]
                        if orig.contains("[ ]") || orig.contains("[x]") || orig.contains("[X]") {
                            lineNum = i
                            originalLineIndex = i + 1
                            break
                        }
                    }
                }

                let content = processCheckbox(item.content, lineNum: lineNum)

                if let last = listStack.last {
                    if item.indent > last.indent {
                        result.append("<\(item.type)>")
                        listStack.append((item.type, item.indent))
                    } else if item.indent < last.indent {
                        closeListsToLevel(item.indent + 1)
                        if let current = listStack.last, current.type != item.type {
                            result.append("</\(current.type)>")
                            listStack.removeLast()
                            result.append("<\(item.type)>")
                            listStack.append((item.type, item.indent))
                        }
                    } else if last.type != item.type {
                        result.append("</\(last.type)>")
                        listStack.removeLast()
                        result.append("<\(item.type)>")
                        listStack.append((item.type, item.indent))
                    }
                } else {
                    result.append("<\(item.type)>")
                    listStack.append((item.type, item.indent))
                }

                result.append("<li>\(content)</li>")
            } else {
                closeListsToLevel(0)
                result.append(line)
            }
        }

        closeListsToLevel(0)
        return result.joined(separator: "\n")
    }

    private static func processParagraphs(_ text: String) -> String {
        let blockElements = ["<h1", "<h2", "<h3", "<h4", "<h5", "<h6", "<ul", "<ol", "<li", "<blockquote", "<pre", "<hr", "<table", "</ul", "</ol", "</blockquote", "</table", "<div class=\"mermaid\"", "</div>", "§§§CODEBLOCK_"]
        let lines = text.components(separatedBy: "\n")
        var result: [String] = []
        var paragraphBuffer: [String] = []

        func flushParagraph() {
            if !paragraphBuffer.isEmpty {
                // Join lines with <br> to preserve line breaks within paragraphs
                let content = paragraphBuffer.joined(separator: "<br>").trimmingCharacters(in: .whitespaces)
                if !content.isEmpty {
                    result.append("<p>\(content)</p>")
                }
                paragraphBuffer.removeAll()
            }
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                flushParagraph()
                continue
            }

            let isBlockElement = blockElements.contains { trimmed.hasPrefix($0) }

            if isBlockElement {
                flushParagraph()
                result.append(line)
            } else {
                paragraphBuffer.append(trimmed)
            }
        }

        flushParagraph()
        return result.joined(separator: "\n")
    }

    private static func wrapInHTML(_ body: String, theme: String) -> String {
        // Determine Mermaid theme based on app theme
        let mermaidTheme: String
        switch theme {
        case "dark", "catppuccin-frappe", "nord", "aurora":
            mermaidTheme = "dark"
        default:
            mermaidTheme = "default"
        }

        return """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset="UTF-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <style>
                \(css)
            </style>
            <script src="https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.min.js"></script>
        </head>
        <body data-theme="\(theme)">
            <article class="markdown-body">
                \(body)
            </article>
            <script>
                function toggleCheckbox(el) {
                    const line = parseInt(el.getAttribute('data-line'));
                    const checked = el.checked;
                    window.webkit.messageHandlers.checkboxToggle.postMessage({line: line, checked: checked});
                }

                // Initialize Mermaid when ready
                document.addEventListener('DOMContentLoaded', function() {
                    if (typeof mermaid !== 'undefined') {
                        mermaid.initialize({
                            startOnLoad: false,
                            theme: '\(mermaidTheme)',
                            securityLevel: 'loose',
                            flowchart: { useMaxWidth: true, htmlLabels: true },
                            sequence: { useMaxWidth: true },
                            gantt: { useMaxWidth: true }
                        });
                        mermaid.run();
                    }
                });

                // Fallback: try again after script loads
                window.addEventListener('load', function() {
                    if (typeof mermaid !== 'undefined') {
                        mermaid.run();
                    }
                });
            </script>
        </body>
        </html>
        """
    }

    private static let css = """
        /* Light theme */
        body[data-theme="light"] {
            --bg-color: #faf8f5;
            --text-primary: #1d1d1f;
            --text-secondary: #6e6e73;
            --text-tertiary: #86868b;
            --border-subtle: #e8e6e3;
            --border-strong: #d5d3d0;
            --code-bg: #f0eeeb;
            --code-text: #1d1d1f;
            --blockquote-bg: #f5f3f0;
            --blockquote-border: #d5d3d0;
            --link-color: #0071e3;
            --link-hover: #0077ed;
            --heading-color: #1d1d1f;
            --table-header-bg: #f5f3f0;
            --table-hover: #f8f6f3;
            --checkbox-border: #d1d1d6;
            --checkbox-checked: #0071e3;
            --selection-bg: rgba(0, 113, 227, 0.15);
        }

        /* Dark theme */
        body[data-theme="dark"] {
            --bg-color: #1c1c1e;
            --text-primary: #f5f5f7;
            --text-secondary: #a1a1a6;
            --text-tertiary: #86868b;
            --border-subtle: #38383a;
            --border-strong: #48484a;
            --code-bg: #2c2c2e;
            --code-text: #f5f5f7;
            --blockquote-bg: #2c2c2e;
            --blockquote-border: #48484a;
            --link-color: #2997ff;
            --link-hover: #409cff;
            --heading-color: #f5f5f7;
            --table-header-bg: #2c2c2e;
            --table-hover: #38383a;
            --checkbox-border: #48484a;
            --checkbox-checked: #2997ff;
            --selection-bg: rgba(41, 151, 255, 0.2);
        }

        /* Sand theme - warm paper tone */
        body[data-theme="sand"] {
            --bg-color: #f4ead5;
            --text-primary: #2c2416;
            --text-secondary: #6b5d48;
            --text-tertiary: #8c7e69;
            --border-subtle: #e0d4ba;
            --border-strong: #c9bda3;
            --code-bg: #ebe0ca;
            --code-text: #2c2416;
            --blockquote-bg: #ebe0ca;
            --blockquote-border: #c9bda3;
            --link-color: #955c1f;
            --link-hover: #b4722b;
            --heading-color: #2c2416;
            --table-header-bg: #ebe0ca;
            --table-hover: #f0e7d2;
            --checkbox-border: #b3a689;
            --checkbox-checked: #955c1f;
            --selection-bg: rgba(149, 92, 31, 0.2);
        }

        /* OneDark theme */
        body[data-theme="onedark"] {
            --bg-color: #282c34;
            --text-primary: #abb2bf;
            --text-secondary: #848b98;
            --text-tertiary: #5c6370;
            --border-subtle: #3b3f4c;
            --border-strong: #4b5263;
            --code-bg: #31353f;
            --code-text: #abb2bf;
            --blockquote-bg: #31353f;
            --blockquote-border: #61afef;
            --link-color: #61afef;
            --link-hover: #8cc5f4;
            --heading-color: #e5c07b;
            --table-header-bg: #31353f;
            --table-hover: #393f4a;
            --checkbox-border: #5c6370;
            --checkbox-checked: #98c379;
            --selection-bg: rgba(97, 175, 239, 0.2);
        }

        /* OneDark Light theme */
        body[data-theme="onedark-light"] {
            --bg-color: #fafafa;
            --text-primary: #383a42;
            --text-secondary: #818387;
            --text-tertiary: #a0a1a7;
            --border-subtle: #e6e6e6;
            --border-strong: #dcdcdc;
            --code-bg: #f0f0f0;
            --code-text: #383a42;
            --blockquote-bg: #f0f0f0;
            --blockquote-border: #4078f2;
            --link-color: #4078f2;
            --link-hover: #5c8ef5;
            --heading-color: #986801;
            --table-header-bg: #f0f0f0;
            --table-hover: #e6e6e6;
            --checkbox-border: #a0a1a7;
            --checkbox-checked: #50a14f;
            --selection-bg: rgba(64, 120, 242, 0.15);
        }

        /* Catppuccin Frappé theme (dark) */
        body[data-theme="catppuccin-frappe"] {
            --bg-color: #303446;
            --text-primary: #c6d0f5;
            --text-secondary: #a5adce;
            --text-tertiary: #838ba7;
            --border-subtle: #51576d;
            --border-strong: #626880;
            --code-bg: #292c3c;
            --code-text: #c6d0f5;
            --blockquote-bg: #292c3c;
            --blockquote-border: #ca9ee6;
            --link-color: #8caaee;
            --link-hover: #babbf1;
            --heading-color: #f4b8e4;
            --table-header-bg: #414559;
            --table-hover: #51576d;
            --checkbox-border: #626880;
            --checkbox-checked: #a6d189;
            --selection-bg: rgba(140, 170, 238, 0.2);
        }

        /* Catppuccin Latte theme (light) */
        body[data-theme="catppuccin-latte"] {
            --bg-color: #eff1f5;
            --text-primary: #4c4f69;
            --text-secondary: #6c6f85;
            --text-tertiary: #8c8fa1;
            --border-subtle: #ccd0da;
            --border-strong: #bcc0cc;
            --code-bg: #e6e9ef;
            --code-text: #4c4f69;
            --blockquote-bg: #e6e9ef;
            --blockquote-border: #8839ef;
            --link-color: #1e66f5;
            --link-hover: #7287fd;
            --heading-color: #ea76cb;
            --table-header-bg: #ccd0da;
            --table-hover: #dce0e8;
            --checkbox-border: #9ca0b0;
            --checkbox-checked: #40a02b;
            --selection-bg: rgba(30, 102, 245, 0.15);
        }

        /* Nord theme - Arctic, north-bluish palette (dark) */
        body[data-theme="nord"] {
            --bg-color: #2e3440;
            --text-primary: #eceff4;
            --text-secondary: #d8dee9;
            --text-tertiary: #e5e9f0;
            --border-subtle: #3b4252;
            --border-strong: #4c566a;
            --code-bg: #3b4252;
            --code-text: #eceff4;
            --blockquote-bg: #3b4252;
            --blockquote-border: #88c0d0;
            --link-color: #88c0d0;
            --link-hover: #8fbcbb;
            --heading-color: #81a1c1;
            --table-header-bg: #3b4252;
            --table-hover: #434c5e;
            --checkbox-border: #4c566a;
            --checkbox-checked: #a3be8c;
            --selection-bg: rgba(136, 192, 208, 0.25);
        }

        /* Snow Storm - Light theme with clean, bright Snow Storm palette */
        body[data-theme="snow-storm"] {
            --bg-color: #eceff4;
            --text-primary: #2e3440;
            --text-secondary: #3b4252;
            --text-tertiary: #434c5e;
            --border-subtle: #d8dee9;
            --border-strong: #e5e9f0;
            --code-bg: #e5e9f0;
            --code-text: #2e3440;
            --blockquote-bg: #e5e9f0;
            --blockquote-border: #5e81ac;
            --link-color: #5e81ac;
            --link-hover: #81a1c1;
            --heading-color: #5e81ac;
            --table-header-bg: #d8dee9;
            --table-hover: #e5e9f0;
            --checkbox-border: #4c566a;
            --checkbox-checked: #a3be8c;
            --selection-bg: rgba(94, 129, 172, 0.2);
        }

        /* Aurora - Vibrant multi-colored theme like northern lights */
        body[data-theme="aurora"] {
            --bg-color: #1a1b26;
            --text-primary: #e0e0e0;
            --text-secondary: #c0c0c0;
            --text-tertiary: #a0a0a0;
            --border-subtle: #2a2b36;
            --border-strong: #3a3b46;
            --code-bg: #242530;
            --code-text: #f9e2af;
            --blockquote-bg: #242530;
            --blockquote-border: #b48ead;
            --link-color: #89b4fa;
            --link-hover: #74c7ec;
            --heading-color: #cba6f7;
            --table-header-bg: #2a2b36;
            --table-hover: #3a3b46;
            --checkbox-border: #4a4b56;
            --checkbox-checked: #a6e3a1;
            --selection-bg: rgba(203, 166, 247, 0.25);
        }

        /* Aurora theme - Multi-colored headings like northern lights */
        body[data-theme="aurora"] h1 {
            color: #cba6f7; /* Purple/Mauve - Primary aurora wave */
        }

        body[data-theme="aurora"] h2 {
            color: #94e2d5; /* Teal - Secondary wave */
        }

        body[data-theme="aurora"] h3 {
            color: #a6e3a1; /* Green - Tertiary wave */
        }

        body[data-theme="aurora"] h4 {
            color: #f9e2af; /* Yellow - Fourth wave */
        }

        body[data-theme="aurora"] h5 {
            color: #f5c2e7; /* Pink - Fifth wave */
        }

        body[data-theme="aurora"] h6 {
            color: #89b4fa; /* Blue - Subtle wave */
        }

        body[data-theme="aurora"] strong {
            color: #fab387; /* Orange for bold text */
        }

        /* Aurora Light - Vibrant multi-colored light theme */
        body[data-theme="aurora-light"] {
            --bg-color: #ffffff;
            --text-primary: #2e3440;
            --text-secondary: #4c566a;
            --text-tertiary: #5e6c7a;
            --border-subtle: #e5e9f0;
            --border-strong: #d8dee9;
            --code-bg: #f5f7fa;
            --code-text: #d08770;
            --blockquote-bg: #f5f7fa;
            --blockquote-border: #8e5996;
            --link-color: #5b8fd9;
            --link-hover: #3a7bc8;
            --heading-color: #8e5996;
            --table-header-bg: #e5e9f0;
            --table-hover: #eceff4;
            --checkbox-border: #9ca0b0;
            --checkbox-checked: #6ba653;
            --selection-bg: rgba(142, 89, 150, 0.2);
        }

        /* Aurora Light theme - Multi-colored headings for light background */
        body[data-theme="aurora-light"] h1 {
            color: #8e5996; /* Purple/Mauve - Primary aurora wave */
        }

        body[data-theme="aurora-light"] h2 {
            color: #3d9a8e; /* Teal - Secondary wave */
        }

        body[data-theme="aurora-light"] h3 {
            color: #6ba653; /* Green - Tertiary wave */
        }

        body[data-theme="aurora-light"] h4 {
            color: #d08770; /* Orange - Fourth wave */
        }

        body[data-theme="aurora-light"] h5 {
            color: #d45d9c; /* Pink - Fifth wave */
        }

        body[data-theme="aurora-light"] h6 {
            color: #5b8fd9; /* Blue - Subtle wave */
        }

        body[data-theme="aurora-light"] strong {
            color: #c76b45; /* Darker orange for bold text on light */
        }

        * {
            margin: 0;
            padding: 0;
            box-sizing: border-box;
        }

        ::selection {
            background-color: var(--selection-bg);
        }

        body {
            font-family: -apple-system, BlinkMacSystemFont, 'SF Pro Text', 'SF Pro Display', 'Helvetica Neue', Helvetica, Arial, sans-serif;
            font-size: 17px;
            line-height: 1.58824;
            color: var(--text-primary);
            background-color: var(--bg-color);
            -webkit-font-smoothing: antialiased;
            -moz-osx-font-smoothing: grayscale;
            text-rendering: optimizeLegibility;
        }

        .markdown-body {
            max-width: 680px;
            margin: 0 auto;
            padding: 60px 40px 120px;
        }

        /* Raw Markdown View */
        .markdown-body:has(.raw-markdown) {
            max-width: none;
            padding: 20px 40px;
        }

        .raw-markdown {
            font-family: 'SF Mono', ui-monospace, Menlo, Monaco, monospace;
            font-size: 14px;
            line-height: 1.6;
            white-space: pre;
            overflow-x: auto;
            padding: 0;
            margin: 0;
            background: transparent;
            color: var(--text-primary);
        }

        /* Typography Rhythm */
        h1, h2, h3, h4, h5, h6 {
            color: var(--heading-color);
            font-weight: 600;
            letter-spacing: -0.015em;
            margin: 0 0 0.5em;
        }

        h1 {
            font-size: 2.5rem;
            line-height: 1.1;
            margin-top: 0;
            margin-bottom: 0.8em;
            font-weight: 700;
            letter-spacing: -0.025em;
        }

        h2 {
            font-size: 2rem;
            line-height: 1.15;
            margin-top: 2em;
            margin-bottom: 0.6em;
            font-weight: 600;
            letter-spacing: -0.02em;
        }

        h3 {
            font-size: 1.5rem;
            line-height: 1.2;
            margin-top: 1.8em;
            margin-bottom: 0.5em;
        }

        h4 {
            font-size: 1.25rem;
            line-height: 1.3;
            margin-top: 1.6em;
            margin-bottom: 0.5em;
        }

        h5 {
            font-size: 1.0625rem;
            line-height: 1.4;
            margin-top: 1.4em;
            margin-bottom: 0.4em;
        }

        h6 {
            font-size: 0.9375rem;
            line-height: 1.4;
            margin-top: 1.4em;
            margin-bottom: 0.4em;
            color: var(--text-secondary);
            text-transform: uppercase;
            letter-spacing: 0.04em;
            font-weight: 600;
        }

        /* First element spacing */
        .markdown-body > *:first-child {
            margin-top: 0;
        }

        p {
            margin: 0 0 1.5em;
            line-height: 1.7;
        }

        /* Links */
        a {
            color: var(--link-color);
            text-decoration: none;
            transition: color 0.15s ease;
        }

        a:hover {
            color: var(--link-hover);
            text-decoration: underline;
            text-decoration-thickness: 1px;
            text-underline-offset: 2px;
        }

        /* Emphasis */
        strong {
            font-weight: 600;
            color: var(--text-primary);
        }

        em {
            font-style: italic;
        }

        del {
            text-decoration: line-through;
            color: var(--text-secondary);
            text-decoration-thickness: 1px;
        }

        /* Code */
        code {
            font-family: 'SF Mono', ui-monospace, Menlo, Monaco, 'Cascadia Code', 'Courier New', monospace;
            font-size: 0.875em;
            background-color: var(--code-bg);
            color: var(--code-text);
            padding: 0.2em 0.4em;
            border-radius: 4px;
            font-weight: 400;
        }

        pre {
            background-color: var(--code-bg);
            border-radius: 8px;
            padding: 20px 24px;
            overflow-x: auto;
            margin: 0 0 1.5em;
            border: 1px solid var(--border-subtle);
        }

        pre code {
            background-color: transparent;
            padding: 0;
            border-radius: 0;
            font-size: 0.9375rem;
            line-height: 1.6;
            color: var(--code-text);
        }

        /* Mermaid diagrams */
        .mermaid {
            background-color: var(--code-bg);
            border-radius: 8px;
            padding: 20px;
            margin: 0 0 1.5em;
            border: 1px solid var(--border-subtle);
            text-align: center;
            overflow-x: auto;
        }

        .mermaid svg {
            max-width: 100%;
            height: auto;
        }

        /* Blockquotes */
        blockquote {
            background-color: var(--blockquote-bg);
            border-left: 3px solid var(--blockquote-border);
            padding: 0.8em 1.2em;
            margin: 0 0 1.5em;
            border-radius: 0 4px 4px 0;
        }

        blockquote p {
            color: var(--text-secondary);
            margin-bottom: 0;
        }

        blockquote p:last-child {
            margin-bottom: 0;
        }

        /* Lists */
        ul, ol {
            margin: 0 0 1.5em;
            padding-left: 1.8em;
        }

        ul {
            list-style-type: disc;
        }

        ol {
            list-style-type: decimal;
        }

        li {
            margin: 0.3em 0;
            line-height: 1.6;
        }

        li > p {
            margin: 0.5em 0;
        }

        /* Nested lists */
        li > ul,
        li > ol {
            margin-top: 0.5em;
            margin-bottom: 0.5em;
        }

        /* Task list checkboxes */
        li > input[type="checkbox"] {
            appearance: none;
            -webkit-appearance: none;
            width: 18px;
            height: 18px;
            border: 1.5px solid var(--checkbox-border);
            border-radius: 4px;
            margin-right: 10px;
            vertical-align: middle;
            position: relative;
            top: -2px;
            cursor: pointer;
            transition: all 0.15s ease;
            background-color: transparent;
        }

        li > input[type="checkbox"]:hover {
            border-color: var(--checkbox-checked);
        }

        li > input[type="checkbox"]:checked {
            background-color: var(--checkbox-checked);
            border-color: var(--checkbox-checked);
        }

        li > input[type="checkbox"]:checked::after {
            content: '';
            position: absolute;
            left: 5px;
            top: 2px;
            width: 4px;
            height: 9px;
            border: solid white;
            border-width: 0 2px 2px 0;
            transform: rotate(45deg);
        }

        /* Horizontal rules */
        hr {
            height: 1px;
            border: none;
            background: linear-gradient(90deg, transparent, var(--border-strong) 20%, var(--border-strong) 80%, transparent);
            margin: 3em 0;
        }

        hr + h2 {
            margin-top: 0.5em;
        }

        /* Prevent margin collapse when hr is followed by h2 */
        hr:has(+ h2) {
            margin-bottom: 0;
        }

        /* Images */
        img {
            max-width: 100%;
            height: auto;
            display: block;
            margin: 2em 0;
            border-radius: 8px;
        }

        /* Tables */
        table {
            border-collapse: separate;
            border-spacing: 0;
            width: 100%;
            margin: 0 0 1.5em;
            border: 1px solid var(--border-subtle);
            border-radius: 8px;
            overflow: hidden;
        }

        thead {
            background-color: var(--table-header-bg);
        }

        th {
            padding: 12px 16px;
            text-align: left;
            font-weight: 600;
            font-size: 0.9375rem;
            color: var(--text-primary);
            border-bottom: 1px solid var(--border-subtle);
        }

        td {
            padding: 12px 16px;
            border-bottom: 1px solid var(--border-subtle);
            color: var(--text-primary);
        }

        tbody tr:last-child td {
            border-bottom: none;
        }

        tbody tr {
            transition: background-color 0.1s ease;
        }

        tbody tr:hover {
            background-color: var(--table-hover);
        }

        /* Responsive adjustments */
        @media (max-width: 768px) {
            body {
                font-size: 16px;
            }

            .markdown-body {
                padding: 40px 20px 80px;
            }

            h1 {
                font-size: 2rem;
            }

            h2 {
                font-size: 1.625rem;
            }

            h3 {
                font-size: 1.375rem;
            }

            pre {
                padding: 16px 20px;
            }
        }
    """
}
