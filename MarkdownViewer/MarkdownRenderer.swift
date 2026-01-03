import Foundation

struct MarkdownRenderer {
    static func renderToHTML(_ markdown: String) -> String {
        let htmlBody = parseMarkdown(markdown)
        return wrapInHTML(htmlBody)
    }

    private static func parseMarkdown(_ markdown: String) -> String {
        // Process code blocks FIRST on raw markdown (before any escaping)
        var result = processCodeBlocks(markdown)

        // Now escape HTML entities in non-code-block content
        // We need to be careful not to escape our <pre><code> tags
        result = escapeHTMLOutsideCodeBlocks(result)

        // Inline code
        result = result.replacingOccurrences(of: "`([^`]+)`", with: "<code>$1</code>", options: .regularExpression)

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

        return result
    }

    private static func escapeHTMLOutsideCodeBlocks(_ text: String) -> String {
        // Split by <pre><code and </code></pre> to preserve code blocks
        var result = ""
        var remaining = text

        while let preStart = remaining.range(of: "<pre><code") {
            // Escape content before the code block
            let beforeCode = String(remaining[..<preStart.lowerBound])
            result += beforeCode
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")

            // Find the end of this code block
            let afterPreStart = remaining[preStart.lowerBound...]
            if let preEnd = afterPreStart.range(of: "</code></pre>") {
                // Keep code block as-is (already processed)
                result += String(afterPreStart[..<preEnd.upperBound])
                remaining = String(afterPreStart[preEnd.upperBound...])
            } else {
                // No closing tag found, add rest as-is
                result += String(afterPreStart)
                remaining = ""
            }
        }

        // Escape any remaining content after last code block
        result += remaining
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")

        return result
    }

    private static func processCodeBlocks(_ text: String) -> String {
        var result = text
        let pattern = "```(\\w*)\\n([\\s\\S]*?)```"

        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return text
        }

        let matches = regex.matches(in: text, options: [], range: NSRange(text.startIndex..., in: text))

        for match in matches.reversed() {
            guard let fullRange = Range(match.range, in: result),
                  let langRange = Range(match.range(at: 1), in: result),
                  let codeRange = Range(match.range(at: 2), in: result) else { continue }

            let lang = String(result[langRange]).lowercased()
            var code = String(result[codeRange])

            // Escape HTML entities in the code
            code = code.replacingOccurrences(of: "&", with: "&amp;")
            code = code.replacingOccurrences(of: "<", with: "&lt;")
            code = code.replacingOccurrences(of: ">", with: "&gt;")

            let langClass = lang.isEmpty ? "" : " class=\"language-\(lang)\""
            let replacement = "<pre><code\(langClass)>\(code)</code></pre>"
            result.replaceSubrange(fullRange, with: replacement)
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

            result.append("<table>")

            // Header rows (before separator)
            result.append("<thead>")
            for i in 0..<separatorIndex {
                result.append(parseTableRow(tableLines[i], isHeader: true))
            }
            result.append("</thead>")

            // Body rows (after separator)
            if separatorIndex + 1 < tableLines.count {
                result.append("<tbody>")
                for i in (separatorIndex + 1)..<tableLines.count {
                    result.append(parseTableRow(tableLines[i], isHeader: false))
                }
                result.append("</tbody>")
            }

            result.append("</table>")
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
        let blockElements = ["<h1", "<h2", "<h3", "<h4", "<h5", "<h6", "<ul", "<ol", "<li", "<blockquote", "<pre", "<hr", "</ul", "</ol", "</blockquote"]
        let lines = text.components(separatedBy: "\n")
        var result: [String] = []
        var paragraphBuffer: [String] = []

        func flushParagraph() {
            if !paragraphBuffer.isEmpty {
                let content = paragraphBuffer.joined(separator: " ").trimmingCharacters(in: .whitespaces)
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

    private static func wrapInHTML(_ body: String) -> String {
        return """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset="UTF-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <style>
                \(css)
            </style>
        </head>
        <body>
            <article class="markdown-body">
                \(body)
            </article>
            <script>
                function toggleCheckbox(el) {
                    const line = parseInt(el.getAttribute('data-line'));
                    const checked = el.checked;
                    window.webkit.messageHandlers.checkboxToggle.postMessage({line: line, checked: checked});
                }
            </script>
        </body>
        </html>
        """
    }

    private static let css = """
        :root {
            --bg-color: #ffffff;
            --text-color: #24292f;
            --text-secondary: #57606a;
            --border-color: #d0d7de;
            --code-bg: #f6f8fa;
            --blockquote-border: #d0d7de;
            --link-color: #0969da;
            --heading-color: #1f2328;
        }

        @media (prefers-color-scheme: dark) {
            :root {
                --bg-color: #0d1117;
                --text-color: #c9d1d9;
                --text-secondary: #8b949e;
                --border-color: #30363d;
                --code-bg: #161b22;
                --blockquote-border: #3b434b;
                --link-color: #58a6ff;
                --heading-color: #f0f6fc;
            }
        }

        * {
            box-sizing: border-box;
        }

        body {
            font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", "Noto Sans", Helvetica, Arial, sans-serif;
            font-size: 16px;
            line-height: 1.6;
            color: var(--text-color);
            background-color: var(--bg-color);
            margin: 0;
            padding: 0;
            -webkit-font-smoothing: antialiased;
        }

        .markdown-body {
            max-width: 800px;
            margin: 0 auto;
            padding: 40px 32px;
        }

        h1, h2, h3, h4, h5, h6 {
            color: var(--heading-color);
            margin-top: 24px;
            margin-bottom: 16px;
            font-weight: 600;
            line-height: 1.25;
        }

        h1 {
            font-size: 2em;
            padding-bottom: 0.3em;
            border-bottom: 1px solid var(--border-color);
        }

        h2 {
            font-size: 1.5em;
            padding-bottom: 0.3em;
            border-bottom: 1px solid var(--border-color);
        }

        h3 { font-size: 1.25em; }
        h4 { font-size: 1em; }
        h5 { font-size: 0.875em; }
        h6 { font-size: 0.85em; color: var(--text-secondary); }

        p {
            margin-top: 0;
            margin-bottom: 16px;
        }

        a {
            color: var(--link-color);
            text-decoration: none;
            cursor: pointer;
        }

        a:hover {
            text-decoration: underline;
        }

        strong {
            font-weight: 600;
        }

        code {
            font-family: ui-monospace, SFMono-Regular, "SF Mono", Menlo, Consolas, monospace;
            font-size: 85%;
            background-color: var(--code-bg);
            padding: 0.2em 0.4em;
            border-radius: 6px;
        }

        pre {
            background-color: var(--code-bg);
            border-radius: 6px;
            padding: 16px;
            overflow-x: auto;
            font-size: 85%;
            line-height: 1.45;
            margin-bottom: 16px;
        }

        pre code {
            background-color: transparent;
            padding: 0;
            border-radius: 0;
            font-size: 100%;
        }

        blockquote {
            margin: 0 0 16px 0;
            padding: 0 1em;
            color: var(--text-secondary);
            border-left: 4px solid var(--blockquote-border);
        }

        blockquote p {
            margin-bottom: 0;
        }

        ul, ol {
            margin-top: 0;
            margin-bottom: 16px;
            padding-left: 2em;
        }

        li {
            margin-bottom: 4px;
        }

        li + li {
            margin-top: 4px;
        }

        /* Nested lists */
        li > ul, li > ol {
            margin-top: 4px;
            margin-bottom: 4px;
        }

        /* Task list checkboxes */
        li > input[type="checkbox"] {
            appearance: none;
            -webkit-appearance: none;
            width: 16px;
            height: 16px;
            border: 2px solid var(--border-color);
            border-radius: 3px;
            margin-right: 8px;
            vertical-align: middle;
            position: relative;
            top: -1px;
            cursor: pointer;
        }

        li > input[type="checkbox"]:checked {
            background-color: var(--link-color);
            border-color: var(--link-color);
        }

        li > input[type="checkbox"]:checked::after {
            content: '';
            position: absolute;
            left: 4px;
            top: 1px;
            width: 4px;
            height: 8px;
            border: solid white;
            border-width: 0 2px 2px 0;
            transform: rotate(45deg);
        }

        hr {
            height: 4px;
            padding: 0;
            margin: 24px 0;
            background-color: var(--border-color);
            border: 0;
            border-radius: 2px;
        }

        img {
            max-width: 100%;
            height: auto;
            border-radius: 6px;
        }

        del {
            color: var(--text-secondary);
        }

        table {
            border-collapse: collapse;
            width: 100%;
            margin-bottom: 16px;
        }

        table th, table td {
            padding: 8px 16px;
            border: 1px solid var(--border-color);
        }

        table th {
            background-color: var(--code-bg);
            font-weight: 600;
            text-align: left;
        }
    """
}
