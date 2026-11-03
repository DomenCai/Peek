import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// 设置窗口（Cmd+,）：外观、预览字体、字号、代码高亮、代码换行和 Markdown 默认打开方式。
struct SettingsView: View {
    @AppStorage(Preferences.appearanceKey) private var appearance = Preferences.Appearance.system
    @AppStorage(Preferences.textFontKey) private var textFont = ""
    @AppStorage(Preferences.codeFontKey) private var codeFont = ""
    @AppStorage(Preferences.textSizeKey) private var textSize = Preferences.defaultTextSize
    @AppStorage(Preferences.codeThemeKey) private var codeTheme = Preferences.CodeTheme.peek
    @AppStorage(Preferences.codeWrapKey) private var codeWrap = false
    @State private var markdownApp: URL?

    // 按扩展名取类型：装过 Typora 等应用的机器上 .md 可能映射到别的 UTI，写死 net.daringfireball.markdown 会设了不生效。
    private static let markdownTypes = Set(["md", "markdown"].compactMap { UTType(filenameExtension: $0) })

    private let families = NSFontManager.shared.availableFontFamilies
    private let monospacedFamilies = Set(
        (NSFontManager.shared.availableFontNames(with: .fixedPitchFontMask) ?? [])
            .compactMap { NSFont(name: $0, size: 12)?.familyName }
    ).sorted()

    var body: some View {
        Form {
            Picker("外观", selection: $appearance) {
                Text("跟随系统").tag(Preferences.Appearance.system)
                Text("浅色").tag(Preferences.Appearance.light)
                Text("深色").tag(Preferences.Appearance.dark)
            }
            .pickerStyle(.segmented)
            fontPicker("正文字体", selection: $textFont, families: families)
            fontPicker("代码字体", selection: $codeFont, families: monospacedFamilies)
            Picker("字号", selection: $textSize) {
                ForEach(12...24, id: \.self) { size in
                    Text(Double(size) == Preferences.defaultTextSize ? "\(size)（默认）" : "\(size)")
                        .tag(Double(size))
                }
            }
            Picker("代码高亮", selection: $codeTheme) {
                ForEach(Preferences.CodeTheme.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Toggle("代码在空白处自动换行", isOn: $codeWrap)
            LabeledContent("Markdown 默认打开方式") {
                if let markdownApp, Bundle(url: markdownApp)?.bundleIdentifier == Bundle.main.bundleIdentifier {
                    Text("Peek")
                } else {
                    Text(markdownApp.map { FileManager.default.displayName(atPath: $0.path) } ?? "未设置")
                    Button("设为 Peek") { Task { await makeMarkdownDefault() } }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize()
        .onChange(of: appearance) { Preferences.apply(appearance) }
        .onAppear(perform: refreshMarkdownApp)
    }

    private func refreshMarkdownApp() {
        markdownApp = Self.markdownTypes.first.flatMap { NSWorkspace.shared.urlForApplication(toOpen: $0) }
    }

    private func makeMarkdownDefault() async {
        do {
            for type in Self.markdownTypes {
                try await NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen: type)
            }
        } catch {
            NSAlert(error: error).runModal()
        }
        refreshMarkdownApp()
    }

    private func fontPicker(_ title: String, selection: Binding<String>, families: [String]) -> some View {
        Picker(title, selection: selection) {
            Text("默认").tag("")
            Divider()
            ForEach(families, id: \.self) { Text($0).tag($0) }
        }
    }
}
