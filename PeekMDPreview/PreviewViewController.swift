import Cocoa
import Quartz
import WebKit

class PreviewViewController: NSViewController, QLPreviewingController {

    private var webView: WKWebView!

    override func loadView() {
        let config = WKWebViewConfiguration()
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        self.view = webView
    }

    func preparePreviewOfFile(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        do {
            let markdown = try String(contentsOf: url, encoding: .utf8)
            let html = MarkdownToHTML.render(markdown)
            webView.loadHTMLString(html, baseURL: nil)
            handler(nil)
        } catch {
            handler(error)
        }
    }
}

// Markdown to HTML converter
enum MarkdownToHTML {
    static func render(_ markdown: String) -> String {
        var result = markdown

        // Process code blocks first (preserve them)
        var codeBlocks: [(String, String)] = []
        let codeBlockPattern = "```(\\w*)\\n([\\s\\S]*?)```"
        if let regex = try? NSRegularExpression(pattern: codeBlockPattern, options: []) {
            let matches = regex.matches(in: result, options: [], range: NSRange(result.startIndex..., in: result))
            for (index, match) in matches.enumerated().reversed() {
                if let range = Range(match.range, in: result) {
                    let fullMatch = String(result[range])
                    let placeholder = "%%CODEBLOCK\(index)%%"

                    var lang = ""
                    var code = ""
                    if let langRange = Range(match.range(at: 1), in: result) {
                        lang = String(result[langRange])
                    }
                    if let codeRange = Range(match.range(at: 2), in: result) {
                        code = escapeHTML(String(result[codeRange]))
                    }

                    let langClass = lang.isEmpty ? "" : " class=\"language-\(lang)\""
                    codeBlocks.append((placeholder, "<pre><code\(langClass)>\(code)</code></pre>"))
                    result.replaceSubrange(range, with: placeholder)
                }
            }
        }

        // Escape HTML in remaining content
        result = escapeHTML(result)

        // Restore code blocks
        for (placeholder, html) in codeBlocks {
            result = result.replacingOccurrences(of: escapeHTML(placeholder), with: html)
        }

        // Inline code
        result = result.replacingOccurrences(
            of: "`([^`]+)`",
            with: "<code>$1</code>",
            options: .regularExpression
        )

        // Headers (must escape # in pattern)
        let headers = [
            ("^###### (.+)$", "<h6>$1</h6>"),
            ("^##### (.+)$", "<h5>$1</h5>"),
            ("^#### (.+)$", "<h4>$1</h4>"),
            ("^### (.+)$", "<h3>$1</h3>"),
            ("^## (.+)$", "<h2>$1</h2>"),
            ("^# (.+)$", "<h1>$1</h1>")
        ]
        for (pattern, replacement) in headers {
            if let regex = try? NSRegularExpression(pattern: pattern, options: .anchorsMatchLines) {
                result = regex.stringByReplacingMatches(in: result, options: [], range: NSRange(result.startIndex..., in: result), withTemplate: replacement)
            }
        }

        // Bold, italic, strikethrough
        let formatting = [
            ("\\*\\*\\*(.+?)\\*\\*\\*", "<strong><em>$1</em></strong>"),
            ("\\*\\*(.+?)\\*\\*", "<strong>$1</strong>"),
            ("\\*(.+?)\\*", "<em>$1</em>"),
            ("__(.+?)__", "<strong>$1</strong>"),
            ("_(.+?)_", "<em>$1</em>"),
            ("~~(.+?)~~", "<del>$1</del>")
        ]
        for (pattern, replacement) in formatting {
            result = result.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }

        // Images and links
        result = result.replacingOccurrences(
            of: "!\\[([^\\]]*?)\\]\\(([^)]+?)\\)",
            with: "<img src=\"$2\" alt=\"$1\">",
            options: .regularExpression
        )
        result = result.replacingOccurrences(
            of: "\\[([^\\]]+?)\\]\\(([^)]+?)\\)",
            with: "<a href=\"$2\">$1</a>",
            options: .regularExpression
        )

        // Horizontal rules
        if let regex = try? NSRegularExpression(pattern: "^(---+|\\*\\*\\*+|___+)$", options: .anchorsMatchLines) {
            result = regex.stringByReplacingMatches(in: result, options: [], range: NSRange(result.startIndex..., in: result), withTemplate: "<hr>")
        }

        // Process tables
        result = processTables(result)

        // Process lists
        result = processLists(result)

        // Blockquotes (after HTML escaping, > becomes &gt;)
        result = processBlockquotes(result)

        // Paragraphs
        result = processParagraphs(result)

        return wrapInHTML(result)
    }

    static func escapeHTML(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    static func processTables(_ text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        var result: [String] = []
        var tableLines: [String] = []
        var inTable = false

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("|") && trimmed.hasSuffix("|") {
                inTable = true
                tableLines.append(line)
            } else {
                if inTable && tableLines.count >= 2 {
                    result.append(contentsOf: buildTable(tableLines))
                } else {
                    result.append(contentsOf: tableLines)
                }
                tableLines.removeAll()
                inTable = false
                result.append(line)
            }
        }

        if tableLines.count >= 2 {
            result.append(contentsOf: buildTable(tableLines))
        } else {
            result.append(contentsOf: tableLines)
        }

        return result.joined(separator: "\n")
    }

    static func buildTable(_ lines: [String]) -> [String] {
        var result: [String] = ["<table>"]

        // Find separator line (contains only |, -, :, spaces)
        var sepIndex = -1
        for (i, line) in lines.enumerated() {
            let chars = Set(line.filter { !$0.isWhitespace })
            if chars.isSubset(of: Set("|:-")) && line.contains("-") {
                sepIndex = i
                break
            }
        }

        guard sepIndex > 0 else { return lines }

        // Header rows
        result.append("<thead>")
        for i in 0..<sepIndex {
            result.append(buildTableRow(lines[i], isHeader: true))
        }
        result.append("</thead>")

        // Body rows
        if sepIndex + 1 < lines.count {
            result.append("<tbody>")
            for i in (sepIndex + 1)..<lines.count {
                result.append(buildTableRow(lines[i], isHeader: false))
            }
            result.append("</tbody>")
        }

        result.append("</table>")
        return result
    }

    static func buildTableRow(_ line: String, isHeader: Bool) -> String {
        var row = line.trimmingCharacters(in: .whitespaces)
        if row.hasPrefix("|") { row.removeFirst() }
        if row.hasSuffix("|") { row.removeLast() }

        let cells = row.components(separatedBy: "|")
        let tag = isHeader ? "th" : "td"
        let cellsHTML = cells.map { "<\(tag)>\($0.trimmingCharacters(in: .whitespaces))</\(tag)>" }.joined()
        return "<tr>\(cellsHTML)</tr>"
    }

    static func processLists(_ text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        var result: [String] = []
        var inUL = false
        var inOL = false

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("+ ") {
                if inOL { result.append("</ol>"); inOL = false }
                if !inUL { result.append("<ul>"); inUL = true }
                var content = String(trimmed.dropFirst(2))
                content = processCheckbox(content)
                result.append("<li>\(content)</li>")
            } else if let firstChar = trimmed.first, firstChar.isNumber {
                if let dotIndex = trimmed.firstIndex(of: "."),
                   trimmed.distance(from: trimmed.startIndex, to: dotIndex) <= 3,
                   trimmed.index(after: dotIndex) < trimmed.endIndex,
                   trimmed[trimmed.index(after: dotIndex)] == " " {
                    if inUL { result.append("</ul>"); inUL = false }
                    if !inOL { result.append("<ol>"); inOL = true }
                    let content = String(trimmed[trimmed.index(after: dotIndex)...].dropFirst())
                    result.append("<li>\(content)</li>")
                } else {
                    if inUL { result.append("</ul>"); inUL = false }
                    if inOL { result.append("</ol>"); inOL = false }
                    result.append(line)
                }
            } else {
                if inUL { result.append("</ul>"); inUL = false }
                if inOL { result.append("</ol>"); inOL = false }
                result.append(line)
            }
        }

        if inUL { result.append("</ul>") }
        if inOL { result.append("</ol>") }

        return result.joined(separator: "\n")
    }

    static func processCheckbox(_ content: String) -> String {
        if content.hasPrefix("[ ] ") {
            return "<input type=\"checkbox\" disabled> " + String(content.dropFirst(4))
        } else if content.hasPrefix("[x] ") || content.hasPrefix("[X] ") {
            return "<input type=\"checkbox\" checked disabled> " + String(content.dropFirst(4))
        }
        return content
    }

    static func processBlockquotes(_ text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        var result: [String] = []
        var inBlockquote = false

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

        if inBlockquote { result.append("</blockquote>") }
        return result.joined(separator: "\n")
    }

    static func processParagraphs(_ text: String) -> String {
        let blockElements = ["<h1", "<h2", "<h3", "<h4", "<h5", "<h6", "<ul", "<ol", "<li", "<blockquote", "<pre", "<hr", "</ul", "</ol", "</blockquote", "<table", "</table", "<thead", "</thead", "<tbody", "</tbody", "<tr", "</tr"]

        var lines = text.components(separatedBy: "\n")
        var result: [String] = []
        var paragraphBuffer: [String] = []

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                if !paragraphBuffer.isEmpty {
                    let content = paragraphBuffer.joined(separator: " ").trimmingCharacters(in: .whitespaces)
                    if !content.isEmpty {
                        result.append("<p>\(content)</p>")
                    }
                    paragraphBuffer.removeAll()
                }
                continue
            }

            let isBlock = blockElements.contains { trimmed.hasPrefix($0) }

            if isBlock {
                if !paragraphBuffer.isEmpty {
                    let content = paragraphBuffer.joined(separator: " ").trimmingCharacters(in: .whitespaces)
                    if !content.isEmpty {
                        result.append("<p>\(content)</p>")
                    }
                    paragraphBuffer.removeAll()
                }
                result.append(line)
            } else {
                paragraphBuffer.append(trimmed)
            }
        }

        if !paragraphBuffer.isEmpty {
            let content = paragraphBuffer.joined(separator: " ").trimmingCharacters(in: .whitespaces)
            if !content.isEmpty {
                result.append("<p>\(content)</p>")
            }
        }

        return result.joined(separator: "\n")
    }

    static func wrapInHTML(_ body: String) -> String {
        let css = """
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
        * { box-sizing: border-box; }
        body {
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Helvetica, Arial, sans-serif;
            font-size: 14px;
            line-height: 1.6;
            color: var(--text-color);
            background-color: var(--bg-color);
            margin: 0;
            padding: 20px;
            -webkit-font-smoothing: antialiased;
        }
        h1, h2, h3, h4, h5, h6 {
            color: var(--heading-color);
            margin-top: 24px;
            margin-bottom: 16px;
            font-weight: 600;
            line-height: 1.25;
        }
        h1 { font-size: 1.75em; border-bottom: 1px solid var(--border-color); padding-bottom: 0.3em; }
        h2 { font-size: 1.4em; border-bottom: 1px solid var(--border-color); padding-bottom: 0.3em; }
        h3 { font-size: 1.15em; }
        p { margin-top: 0; margin-bottom: 16px; }
        a { color: var(--link-color); text-decoration: none; }
        code {
            font-family: ui-monospace, SFMono-Regular, 'SF Mono', Menlo, monospace;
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
        }
        pre code { background: transparent; padding: 0; }
        blockquote {
            margin: 0 0 16px 0;
            padding: 0 1em;
            color: var(--text-secondary);
            border-left: 4px solid var(--blockquote-border);
        }
        ul, ol { margin-top: 0; margin-bottom: 16px; padding-left: 2em; }
        li { margin-bottom: 4px; }
        hr { height: 4px; background: var(--border-color); border: 0; border-radius: 2px; margin: 24px 0; }
        table { border-collapse: collapse; width: 100%; margin-bottom: 16px; }
        th, td { padding: 8px 16px; border: 1px solid var(--border-color); text-align: left; }
        th { background: var(--code-bg); font-weight: 600; }
        input[type='checkbox'] { margin-right: 8px; }
        strong { font-weight: 600; }
        del { color: var(--text-secondary); }
        img { max-width: 100%; }
        """

        return """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset="UTF-8">
            <style>\(css)</style>
        </head>
        <body>\(body)</body>
        </html>
        """
    }
}
