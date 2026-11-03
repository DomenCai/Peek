import AppKit

/// 设置窗口里的偏好，存在 UserDefaults。
enum Preferences {
    static let appearanceKey = "peek.appearance"
    /// 字体族名；空串表示用主题默认字体。
    static let textFontKey = "peek.textFont"
    static let codeFontKey = "peek.codeFont"
    /// 预览的基准字号（px），标题、代码都按 em 跟着缩放。默认值即 base.css 的 15px。
    static let textSizeKey = "peek.textSize"
    static let defaultTextSize = 15.0
    /// 源码视图比预览小 2pt，默认 13pt。
    static func sourceSize(_ textSize: Double) -> Double { textSize - 2 }
    static let codeThemeKey = "peek.codeTheme"
    /// 代码默认不折行、在代码块内横向滚动；打开后只在空白处折行。
    static let codeWrapKey = "peek.codeWrap"

    enum Appearance: String {
        case system, light, dark
    }

    /// 代码高亮主题。除默认三色外都来自 highlight.js 官方 styles，亮暗各一份。
    enum CodeTheme: String, CaseIterable {
        case peek, github, atomOne, gruvbox

        var title: String {
            switch self {
            case .peek: "默认三色"
            case .github: "GitHub"
            case .atomOne: "Atom One"
            case .gruvbox: "Gruvbox"
            }
        }

        /// `Preview/css/hljs/` 下的文件名；默认三色只有一份，靠 CSS 变量跟随明暗。
        var styles: (light: String, dark: String)? {
            switch self {
            case .peek: nil
            case .github: ("github", "github-dark")
            case .atomOne: ("atom-one-light", "atom-one-dark")
            case .gruvbox: ("gruvbox-light-medium", "gruvbox-dark-medium")
            }
        }
    }

    static var codeTheme: CodeTheme {
        CodeTheme(rawValue: UserDefaults.standard.string(forKey: codeThemeKey) ?? "") ?? .peek
    }

    static var codeWrap: Bool { UserDefaults.standard.bool(forKey: codeWrapKey) }

    static var appearance: Appearance {
        Appearance(rawValue: UserDefaults.standard.string(forKey: appearanceKey) ?? "") ?? .system
    }

    /// 设在 NSApp 上，窗口、原生配色和 WebView 的 `prefers-color-scheme` 一起跟着变。
    @MainActor static func apply(_ appearance: Appearance) {
        NSApp.appearance = switch appearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    /// 屏幕预览的字体和字号覆盖，放在主题样式之后。
    static func fontStyle() -> String {
        let size = UserDefaults.standard.object(forKey: textSizeKey) as? Double ?? defaultTextSize
        var rules: [String] = []
        if let name = family(textFontKey) {
            rules.append("--text-font: \"\(name)\", -apple-system, \"PingFang SC\", sans-serif;")
        }
        if let name = family(codeFontKey) {
            rules.append("--code-text-font: \"\(name)\", \"SF Mono\", Menlo, monospace;")
        }
        return "<style>:root { \(rules.joined(separator: " ")) } html { font-size: \(size)px; }</style>"
    }

    /// 族名会进 CSS 字符串和 HTML，去掉能提前结束它们的字符。
    private static func family(_ key: String) -> String? {
        let name = (UserDefaults.standard.string(forKey: key) ?? "").filter { !"\"\\<>".contains($0) }
        return name.isEmpty ? nil : name
    }
}
