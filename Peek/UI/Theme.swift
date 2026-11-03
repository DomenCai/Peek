import AppKit
import SwiftUI

/// MiaoYan 配色（SwiftUI 版），跟随系统明暗。
enum Theme {
    static let paper = dynamic(light: hex(0xFDFCF9), dark: hex(0x1E1D1B))
    static let inkPrimary = dynamic(light: hex(0x363433), dark: hex(0xF2F0EA))
    static let inkSecondary = dynamic(light: hex(0x504E49), dark: hex(0xB5B1A7))
    static let inkTertiary = dynamic(light: hex(0x6B6A64), dark: hex(0x8E8B83))
    static let sand = dynamic(light: hex(0xE8E6DC), dark: NSColor(white: 1, alpha: 0.08))
    static let hairline = dynamic(light: hex(0x1F1E1C, alpha: 0.07), dark: NSColor(white: 1, alpha: 0.07))
    static let brand = dynamic(light: hex(0x1C5D33), dark: hex(0x54C59F))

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
