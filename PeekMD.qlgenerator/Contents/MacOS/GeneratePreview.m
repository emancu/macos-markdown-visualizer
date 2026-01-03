#import <Foundation/Foundation.h>
#import <QuickLook/QuickLook.h>
#import <AppKit/AppKit.h>

// Forward declaration
NSString *renderMarkdownToHTML(NSString *markdown);

OSStatus GeneratePreviewForURL(void *thisInterface, QLPreviewRequestRef preview, CFURLRef url, CFStringRef contentTypeUTI, CFDictionaryRef options) {
    @autoreleasepool {
        // Check if cancelled
        if (QLPreviewRequestIsCancelled(preview)) {
            return noErr;
        }

        // Read the markdown file
        NSError *error = nil;
        NSString *markdown = [NSString stringWithContentsOfURL:(__bridge NSURL *)url
                                                      encoding:NSUTF8StringEncoding
                                                         error:&error];
        if (error || !markdown) {
            return noErr;
        }

        // Convert markdown to HTML
        NSString *html = renderMarkdownToHTML(markdown);

        // Create the preview data
        NSData *htmlData = [html dataUsingEncoding:NSUTF8StringEncoding];

        // Set the preview
        NSDictionary *properties = @{
            (__bridge NSString *)kQLPreviewPropertyTextEncodingNameKey: @"UTF-8",
            (__bridge NSString *)kQLPreviewPropertyMIMETypeKey: @"text/html"
        };

        QLPreviewRequestSetDataRepresentation(preview,
                                              (__bridge CFDataRef)htmlData,
                                              kUTTypeHTML,
                                              (__bridge CFDictionaryRef)properties);
    }
    return noErr;
}

OSStatus GenerateThumbnailForURL(void *thisInterface, QLThumbnailRequestRef thumbnail, CFURLRef url, CFStringRef contentTypeUTI, CFDictionaryRef options, CGSize maxSize) {
    return noErr;
}

void CancelPreviewGeneration(void *thisInterface, QLPreviewRequestRef preview) {
}

void CancelThumbnailGeneration(void *thisInterface, QLThumbnailRequestRef thumbnail) {
}

#pragma mark - Markdown Renderer

NSString *escapeHTML(NSString *text) {
    text = [text stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"];
    text = [text stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"];
    text = [text stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"];
    return text;
}

NSString *processCodeBlocks(NSString *text) {
    NSError *error = nil;
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:@"```(\\w*)\\n([\\s\\S]*?)```"
                                                                           options:0
                                                                             error:&error];
    if (error) return text;

    NSMutableString *result = [text mutableCopy];
    NSArray *matches = [regex matchesInString:text options:0 range:NSMakeRange(0, text.length)];

    for (NSTextCheckingResult *match in [matches reverseObjectEnumerator]) {
        NSString *lang = [text substringWithRange:[match rangeAtIndex:1]];
        NSString *code = [text substringWithRange:[match rangeAtIndex:2]];

        // Escape HTML in code
        code = escapeHTML(code);

        NSString *langClass = lang.length > 0 ? [NSString stringWithFormat:@" class=\"language-%@\"", lang] : @"";
        NSString *replacement = [NSString stringWithFormat:@"<pre><code%@>%@</code></pre>", langClass, code];

        [result replaceCharactersInRange:match.range withString:replacement];
    }

    return result;
}

NSString *escapeHTMLOutsideCodeBlocks(NSString *text) {
    NSMutableString *result = [NSMutableString string];
    NSString *remaining = text;

    while (YES) {
        NSRange preStart = [remaining rangeOfString:@"<pre><code"];
        if (preStart.location == NSNotFound) break;

        // Escape content before code block
        NSString *before = [remaining substringToIndex:preStart.location];
        [result appendString:escapeHTML(before)];

        // Find end of code block
        NSString *afterPreStart = [remaining substringFromIndex:preStart.location];
        NSRange preEnd = [afterPreStart rangeOfString:@"</code></pre>"];

        if (preEnd.location != NSNotFound) {
            // Keep code block as-is
            [result appendString:[afterPreStart substringToIndex:preEnd.location + preEnd.length]];
            remaining = [afterPreStart substringFromIndex:preEnd.location + preEnd.length];
        } else {
            [result appendString:afterPreStart];
            remaining = @"";
        }
    }

    [result appendString:escapeHTML(remaining)];
    return result;
}

NSString *processTables(NSString *text) {
    NSArray *lines = [text componentsSeparatedByString:@"\n"];
    NSMutableArray *result = [NSMutableArray array];
    NSMutableArray *tableLines = [NSMutableArray array];
    BOOL inTable = NO;

    for (NSString *line in lines) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];

        if ([trimmed hasPrefix:@"|"] && [trimmed hasSuffix:@"|"]) {
            inTable = YES;
            [tableLines addObject:line];
        } else {
            if (inTable && tableLines.count >= 2) {
                // Find separator
                NSInteger sepIndex = -1;
                for (NSInteger i = 0; i < tableLines.count; i++) {
                    NSString *l = [tableLines[i] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                    if ([l containsString:@"-"] && ![l containsString:@"a"]) {
                        BOOL hasLetter = NO;
                        for (NSInteger j = 0; j < l.length; j++) {
                            unichar c = [l characterAtIndex:j];
                            if (isalpha(c)) { hasLetter = YES; break; }
                        }
                        if (!hasLetter) { sepIndex = i; break; }
                    }
                }

                if (sepIndex > 0) {
                    [result addObject:@"<table>"];
                    [result addObject:@"<thead>"];
                    for (NSInteger i = 0; i < sepIndex; i++) {
                        NSString *row = tableLines[i];
                        row = [row stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                        row = [row substringWithRange:NSMakeRange(1, row.length - 2)];
                        NSArray *cells = [row componentsSeparatedByString:@"|"];
                        NSMutableString *tr = [NSMutableString stringWithString:@"<tr>"];
                        for (NSString *cell in cells) {
                            [tr appendFormat:@"<th>%@</th>", [cell stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
                        }
                        [tr appendString:@"</tr>"];
                        [result addObject:tr];
                    }
                    [result addObject:@"</thead>"];

                    if (sepIndex + 1 < tableLines.count) {
                        [result addObject:@"<tbody>"];
                        for (NSInteger i = sepIndex + 1; i < tableLines.count; i++) {
                            NSString *row = tableLines[i];
                            row = [row stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                            row = [row substringWithRange:NSMakeRange(1, row.length - 2)];
                            NSArray *cells = [row componentsSeparatedByString:@"|"];
                            NSMutableString *tr = [NSMutableString stringWithString:@"<tr>"];
                            for (NSString *cell in cells) {
                                [tr appendFormat:@"<td>%@</td>", [cell stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
                            }
                            [tr appendString:@"</tr>"];
                            [result addObject:tr];
                        }
                        [result addObject:@"</tbody>"];
                    }
                    [result addObject:@"</table>"];
                } else {
                    [result addObjectsFromArray:tableLines];
                }
            } else if (tableLines.count > 0) {
                [result addObjectsFromArray:tableLines];
            }
            [tableLines removeAllObjects];
            inTable = NO;
            [result addObject:line];
        }
    }

    // Flush remaining table
    if (tableLines.count > 0) {
        [result addObjectsFromArray:tableLines];
    }

    return [result componentsJoinedByString:@"\n"];
}

NSString *renderMarkdownToHTML(NSString *markdown) {
    // Process code blocks first
    NSString *result = processCodeBlocks(markdown);

    // Escape HTML outside code blocks
    result = escapeHTMLOutsideCodeBlocks(result);

    // Inline code
    NSError *error = nil;
    NSRegularExpression *inlineCode = [NSRegularExpression regularExpressionWithPattern:@"`([^`]+)`" options:0 error:&error];
    result = [inlineCode stringByReplacingMatchesInString:result options:0 range:NSMakeRange(0, result.length) withTemplate:@"<code>$1</code>"];

    // Headers
    NSArray *headerPatterns = @[
        @[@"(?m)^###### (.+)$", @"<h6>$1</h6>"],
        @[@"(?m)^##### (.+)$", @"<h5>$1</h5>"],
        @[@"(?m)^#### (.+)$", @"<h4>$1</h4>"],
        @[@"(?m)^### (.+)$", @"<h3>$1</h3>"],
        @[@"(?m)^## (.+)$", @"<h2>$1</h2>"],
        @[@"(?m)^# (.+)$", @"<h1>$1</h1>"]
    ];

    for (NSArray *pattern in headerPatterns) {
        NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern[0] options:0 error:&error];
        result = [regex stringByReplacingMatchesInString:result options:0 range:NSMakeRange(0, result.length) withTemplate:pattern[1]];
    }

    // Bold and Italic
    NSArray *formatPatterns = @[
        @[@"\\*\\*\\*(.+?)\\*\\*\\*", @"<strong><em>$1</em></strong>"],
        @[@"\\*\\*(.+?)\\*\\*", @"<strong>$1</strong>"],
        @[@"\\*(.+?)\\*", @"<em>$1</em>"],
        @[@"__(.+?)__", @"<strong>$1</strong>"],
        @[@"_(.+?)_", @"<em>$1</em>"],
        @[@"~~(.+?)~~", @"<del>$1</del>"]
    ];

    for (NSArray *pattern in formatPatterns) {
        NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern[0] options:0 error:&error];
        result = [regex stringByReplacingMatchesInString:result options:0 range:NSMakeRange(0, result.length) withTemplate:pattern[1]];
    }

    // Links and images
    NSRegularExpression *imgRegex = [NSRegularExpression regularExpressionWithPattern:@"!\\[([^\\]]*?)\\]\\(([^)]+?)\\)" options:0 error:&error];
    result = [imgRegex stringByReplacingMatchesInString:result options:0 range:NSMakeRange(0, result.length) withTemplate:@"<img src=\"$2\" alt=\"$1\">"];

    NSRegularExpression *linkRegex = [NSRegularExpression regularExpressionWithPattern:@"\\[([^\\]]+?)\\]\\(([^)]+?)\\)" options:0 error:&error];
    result = [linkRegex stringByReplacingMatchesInString:result options:0 range:NSMakeRange(0, result.length) withTemplate:@"<a href=\"$2\">$1</a>"];

    // Horizontal rules
    NSRegularExpression *hrRegex = [NSRegularExpression regularExpressionWithPattern:@"(?m)^(---+|\\*\\*\\*+|___+)$" options:0 error:&error];
    result = [hrRegex stringByReplacingMatchesInString:result options:0 range:NSMakeRange(0, result.length) withTemplate:@"<hr>"];

    // Blockquotes
    NSArray *lines = [result componentsSeparatedByString:@"\n"];
    NSMutableArray *processedLines = [NSMutableArray array];
    BOOL inBlockquote = NO;

    for (NSString *line in lines) {
        if ([line hasPrefix:@"&gt; "]) {
            if (!inBlockquote) {
                [processedLines addObject:@"<blockquote>"];
                inBlockquote = YES;
            }
            [processedLines addObject:[line substringFromIndex:5]];
        } else {
            if (inBlockquote) {
                [processedLines addObject:@"</blockquote>"];
                inBlockquote = NO;
            }
            [processedLines addObject:line];
        }
    }
    if (inBlockquote) {
        [processedLines addObject:@"</blockquote>"];
    }
    result = [processedLines componentsJoinedByString:@"\n"];

    // Tables
    result = processTables(result);

    // Lists (simplified)
    lines = [result componentsSeparatedByString:@"\n"];
    processedLines = [NSMutableArray array];
    BOOL inUL = NO, inOL = NO;

    for (NSString *line in lines) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];

        if ([trimmed hasPrefix:@"- "] || [trimmed hasPrefix:@"* "] || [trimmed hasPrefix:@"+ "]) {
            if (inOL) { [processedLines addObject:@"</ol>"]; inOL = NO; }
            if (!inUL) { [processedLines addObject:@"<ul>"]; inUL = YES; }
            NSString *content = [trimmed substringFromIndex:2];
            // Handle checkboxes
            if ([content hasPrefix:@"[ ] "]) {
                content = [NSString stringWithFormat:@"<input type=\"checkbox\" disabled> %@", [content substringFromIndex:4]];
            } else if ([content hasPrefix:@"[x] "] || [content hasPrefix:@"[X] "]) {
                content = [NSString stringWithFormat:@"<input type=\"checkbox\" checked disabled> %@", [content substringFromIndex:4]];
            }
            [processedLines addObject:[NSString stringWithFormat:@"<li>%@</li>", content]];
        } else if (trimmed.length > 0 && isdigit([trimmed characterAtIndex:0])) {
            NSRange dotRange = [trimmed rangeOfString:@". "];
            if (dotRange.location != NSNotFound && dotRange.location < 4) {
                if (inUL) { [processedLines addObject:@"</ul>"]; inUL = NO; }
                if (!inOL) { [processedLines addObject:@"<ol>"]; inOL = YES; }
                [processedLines addObject:[NSString stringWithFormat:@"<li>%@</li>", [trimmed substringFromIndex:dotRange.location + 2]]];
            } else {
                if (inUL) { [processedLines addObject:@"</ul>"]; inUL = NO; }
                if (inOL) { [processedLines addObject:@"</ol>"]; inOL = NO; }
                [processedLines addObject:line];
            }
        } else {
            if (inUL) { [processedLines addObject:@"</ul>"]; inUL = NO; }
            if (inOL) { [processedLines addObject:@"</ol>"]; inOL = NO; }
            [processedLines addObject:line];
        }
    }
    if (inUL) [processedLines addObject:@"</ul>"];
    if (inOL) [processedLines addObject:@"</ol>"];
    result = [processedLines componentsJoinedByString:@"\n"];

    // Paragraphs
    NSArray *blockElements = @[@"<h1", @"<h2", @"<h3", @"<h4", @"<h5", @"<h6", @"<ul", @"<ol", @"<li", @"<blockquote", @"<pre", @"<hr", @"</ul", @"</ol", @"</blockquote", @"<table", @"</table", @"<thead", @"</thead", @"<tbody", @"</tbody", @"<tr", @"</tr"];
    lines = [result componentsSeparatedByString:@"\n"];
    processedLines = [NSMutableArray array];
    NSMutableArray *paragraphBuffer = [NSMutableArray array];

    for (NSString *line in lines) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];

        if (trimmed.length == 0) {
            if (paragraphBuffer.count > 0) {
                NSString *content = [[paragraphBuffer componentsJoinedByString:@" "] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                if (content.length > 0) {
                    [processedLines addObject:[NSString stringWithFormat:@"<p>%@</p>", content]];
                }
                [paragraphBuffer removeAllObjects];
            }
            continue;
        }

        BOOL isBlock = NO;
        for (NSString *elem in blockElements) {
            if ([trimmed hasPrefix:elem]) { isBlock = YES; break; }
        }

        if (isBlock) {
            if (paragraphBuffer.count > 0) {
                NSString *content = [[paragraphBuffer componentsJoinedByString:@" "] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                if (content.length > 0) {
                    [processedLines addObject:[NSString stringWithFormat:@"<p>%@</p>", content]];
                }
                [paragraphBuffer removeAllObjects];
            }
            [processedLines addObject:line];
        } else {
            [paragraphBuffer addObject:trimmed];
        }
    }

    if (paragraphBuffer.count > 0) {
        NSString *content = [[paragraphBuffer componentsJoinedByString:@" "] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (content.length > 0) {
            [processedLines addObject:[NSString stringWithFormat:@"<p>%@</p>", content]];
        }
    }

    result = [processedLines componentsJoinedByString:@"\n"];

    // Wrap in HTML
    NSString *css = @"\
        :root { \
            --bg-color: #ffffff; \
            --text-color: #24292f; \
            --text-secondary: #57606a; \
            --border-color: #d0d7de; \
            --code-bg: #f6f8fa; \
            --blockquote-border: #d0d7de; \
            --link-color: #0969da; \
            --heading-color: #1f2328; \
        } \
        @media (prefers-color-scheme: dark) { \
            :root { \
                --bg-color: #0d1117; \
                --text-color: #c9d1d9; \
                --text-secondary: #8b949e; \
                --border-color: #30363d; \
                --code-bg: #161b22; \
                --blockquote-border: #3b434b; \
                --link-color: #58a6ff; \
                --heading-color: #f0f6fc; \
            } \
        } \
        * { box-sizing: border-box; } \
        body { \
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Helvetica, Arial, sans-serif; \
            font-size: 14px; \
            line-height: 1.6; \
            color: var(--text-color); \
            background-color: var(--bg-color); \
            margin: 0; \
            padding: 20px; \
            -webkit-font-smoothing: antialiased; \
        } \
        h1, h2, h3, h4, h5, h6 { \
            color: var(--heading-color); \
            margin-top: 24px; \
            margin-bottom: 16px; \
            font-weight: 600; \
            line-height: 1.25; \
        } \
        h1 { font-size: 1.75em; border-bottom: 1px solid var(--border-color); padding-bottom: 0.3em; } \
        h2 { font-size: 1.4em; border-bottom: 1px solid var(--border-color); padding-bottom: 0.3em; } \
        h3 { font-size: 1.15em; } \
        p { margin-top: 0; margin-bottom: 16px; } \
        a { color: var(--link-color); text-decoration: none; } \
        code { \
            font-family: ui-monospace, SFMono-Regular, 'SF Mono', Menlo, monospace; \
            font-size: 85%; \
            background-color: var(--code-bg); \
            padding: 0.2em 0.4em; \
            border-radius: 6px; \
        } \
        pre { \
            background-color: var(--code-bg); \
            border-radius: 6px; \
            padding: 16px; \
            overflow-x: auto; \
            font-size: 85%; \
            line-height: 1.45; \
        } \
        pre code { background: transparent; padding: 0; } \
        blockquote { \
            margin: 0 0 16px 0; \
            padding: 0 1em; \
            color: var(--text-secondary); \
            border-left: 4px solid var(--blockquote-border); \
        } \
        ul, ol { margin-top: 0; margin-bottom: 16px; padding-left: 2em; } \
        li { margin-bottom: 4px; } \
        hr { height: 4px; background: var(--border-color); border: 0; border-radius: 2px; margin: 24px 0; } \
        table { border-collapse: collapse; width: 100%; margin-bottom: 16px; } \
        th, td { padding: 8px 16px; border: 1px solid var(--border-color); text-align: left; } \
        th { background: var(--code-bg); font-weight: 600; } \
        input[type='checkbox'] { margin-right: 8px; } \
        strong { font-weight: 600; } \
        del { color: var(--text-secondary); } \
        img { max-width: 100%; }";

    return [NSString stringWithFormat:@"<!DOCTYPE html><html><head><meta charset=\"UTF-8\"><style>%@</style></head><body>%@</body></html>", css, result];
}
