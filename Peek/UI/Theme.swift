import AppKit
import SwiftUI

/// MiaoYan 纸色和墨色，主色取 Blue Topaz 的蓝，跟随当前外观明暗。
enum Theme {
    static let paper = dynamic(light: hex(0xFDFCF9), dark: hex(0x202020))
    static let sidebar = dynamic(light: hex(0xFDFCF9), dark: hex(0x222222))
    static let inkPrimary = dynamic(light: hex(0x363433), dark: hex(0xF2F0EA))
    static let inkSecondary = dynamic(light: hex(0x504E49), dark: hex(0xB5B1A7))
    static let inkTertiary = dynamic(light: hex(0x6B6A64), dark: hex(0x8E8B83))
    static let hairline = dynamic(light: hex(0x1F1E1C, alpha: 0.07), dark: NSColor(white: 1, alpha: 0.07))
    static let brand = dynamic(light: hex(0x2F93E4), dark: hex(0x2D82CD))

    private static func hex(_ value: UInt32, alpha: CGFloat = 1) -> NSColor {
        NSColor(
            red: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: alpha)
    }

    private static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        })
    }
}
