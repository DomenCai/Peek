import CMarkGFM
import Foundation

/// cmark 的扩展注册表是全局状态，统一放在一个 actor 内使用。
actor MarkdownRenderer {
    static let shared = MarkdownRenderer()

    init() { cmark_gfm_core_extensions_ensure_registered() }

    func document(text: String, fileURL: URL, printing: Bool = false) throws -> String {
        let markdown = ["md", "markdown"].contains(fileURL.pathExtension.lowercased())
        let body = markdown ? try render(text) : Self.codeFile(text, fileURL: fileURL)
        // Blue Topaz、高亮主题和字体设置只作用于屏幕预览，PDF 保持 Kami 样式和默认三色高亮。
        let link = { (name: String, media: String) in
            "<link rel=\"stylesheet\" href=\"peek-resource://bundle/Preview/css/\(name).css\" media=\"\(media)\">"
        }
        var links = (["theme-light", "theme-dark", "typography", "base", "katex.min", "peek"] + (printing ? [] : ["topaz"]))
            .map { link($0, "all") }.joined()
        if !printing, let theme = Preferences.codeTheme.styles {
            // 外观切换时 WebKit 按 media 自动换用另一份，不用重新渲染。
            links += link("hljs/\(theme.light)", "(prefers-color-scheme: light)") + link("hljs/\(theme.dark)", "(prefers-color-scheme: dark)")
        } else {
            links += link("hljs/peek", "all")
        }
        if !printing { links += Preferences.fontStyle() }
        let scripts = ["highlight.min", "katex.min", "auto-render.min", "peek"]
            .map { "<script defer src=\"peek-resource://bundle/Preview/js/\($0).js\"></script>" }.joined()
        let printStyle = printing ? "<link rel=\"stylesheet\" href=\"peek-resource://bundle/Print/long-doc.css\">" : ""
        // 代码换行设置只作用于屏幕预览，PDF 不带这个属性，保持原来的折行方式。
        let codeWrap = printing ? "" : " data-code-wrap=\"\(Preferences.codeWrap)\""
        return """
        <!doctype html><html lang="zh-CN"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src peek-file: data: https: http:;
        style-src peek-resource: 'unsafe-inline'; script-src peek-resource:; font-src peek-resource: data:;
        base-uri peek-file:; form-action 'none'">
        <title>\(Self.escape(fileURL.lastPathComponent))</title>\(links)\(printStyle)\(scripts)
        </head><body data-markdown="\(markdown)" data-print="\(printing)"\(codeWrap)><main id="write" class="heti markdown-body">\(body)</main></body></html>
        """
    }

    /// 代码文件按扩展名（没有扩展名时用文件名，如 Makefile）交给 highlight.js，行号由 peek.js 生成。
    private static func codeFile(_ text: String, fileURL: URL) -> String {
        let name = fileURL.pathExtension.isEmpty ? fileURL.lastPathComponent : fileURL.pathExtension
        let language = name.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        let source = escape(text.replacingOccurrences(of: "\r\n", with: "\n"))
        return "<pre class=\"code-file\"><code class=\"language-\(language)\">\(source)</code></pre>"
    }

    private func render(_ text: String) throws -> String {
        var source = text.replacingOccurrences(of: "\r\n", with: "\n")
        if source.hasPrefix("\u{FEFF}") { source.removeFirst() }
        if source.hasPrefix("---\n") {
            let lines = source.components(separatedBy: "\n")
            if let end = lines.indices.dropFirst().first(where: { ["---", "..."].contains(lines[$0].trimmingCharacters(in: .whitespaces)) }) {
                source = lines.dropFirst(end + 1).joined(separator: "\n")
            }
        }
        // 在 cmark 处理反斜杠和下划线前保护公式；代码围栏及行内代码不参与公式替换。
        let pattern = #"(?ms)(^ {0,3}(`{3,}|~{3,})[^\n]*\n.*?^ {0,3}\2[^\n]*(?:\n|$))|(`+)[^`]*?\3|(?<!\\)\$\$[\s\S]+?(?<!\\)\$\$|(?<![\\$])\$(?![\s$])[^\n$]+?(?<![\\\s])\$(?!\$)"#
        let regex = try NSRegularExpression(pattern: pattern)
        let prefix = "PEEKMATH" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        var formulas: [(String, String)] = []
        for match in regex.matches(in: source, range: NSRange(source.startIndex..., in: source)).reversed() {
            guard let range = Range(match.range, in: source), source[range].first == "$" else { continue }
            let token = prefix + "X\(formulas.count)X"
            formulas.append((token, Self.escape(String(source[range]))))
            source.replaceSubrange(range, with: token)
        }
        guard let parser = cmark_parser_new(CMARK_OPT_DEFAULT) else { throw CocoaError(.coderInvalidValue) }
        defer { cmark_parser_free(parser) }
        for name in ["table", "strikethrough", "autolink", "tagfilter", "tasklist"] {
            if let ext = cmark_find_syntax_extension(name) { cmark_parser_attach_syntax_extension(parser, ext) }
        }
        source.withCString { cmark_parser_feed(parser, $0, source.utf8.count) }
        guard let node = cmark_parser_finish(parser) else { throw CocoaError(.coderInvalidValue) }
        defer { cmark_node_free(node) }
        // 保留原始 HTML（README 常用 <img>、<details>）；脚本和事件处理器由页面 CSP 禁止，tagfilter 过滤危险标签。
        guard let rendered = cmark_render_html(node, CMARK_OPT_UNSAFE, cmark_parser_get_syntax_extensions(parser)) else {
            throw CocoaError(.coderInvalidValue)
        }
        defer { free(rendered) }
        var html = String(cString: rendered)
        for (token, formula) in formulas { html = html.replacingOccurrences(of: token, with: formula) }
        return html
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
