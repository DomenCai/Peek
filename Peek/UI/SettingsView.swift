import AppKit
import SwiftUI

/// 设置窗口（Cmd+,）：外观、预览字体、字号和代码高亮。
struct SettingsView: View {
    @AppStorage(Preferences.appearanceKey) private var appearance = Preferences.Appearance.system
    @AppStorage(Preferences.textFontKey) private var textFont = ""
    @AppStorage(Preferences.codeFontKey) private var codeFont = ""
    @AppStorage(Preferences.textSizeKey) private var textSize = Preferences.defaultTextSize
    @AppStorage(Preferences.codeThemeKey) private var codeTheme = Preferences.CodeTheme.peek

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
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize()
        .onChange(of: appearance) { Preferences.apply(appearance) }
    }

    private func fontPicker(_ title: String, selection: Binding<String>, families: [String]) -> some View {
        Picker(title, selection: selection) {
            Text("默认").tag("")
            Divider()
            ForEach(families, id: \.self) { Text($0).tag($0) }
        }
    }
}
