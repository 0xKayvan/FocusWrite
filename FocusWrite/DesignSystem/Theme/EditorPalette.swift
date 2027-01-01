import SwiftUI

#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct EditorPalette {
    struct Colors {
        let paper: UInt32
        let sidebar: UInt32
        let raised: UInt32
        let selection: UInt32
        let rule: UInt32
        let ink: UInt32
        let secondary: UInt32
        let accent: UInt32
        let dimmed: UInt32
    }

    let light: Colors
    var dark: Colors? = nil

    private static let paragraphFocusOpacity: CGFloat = 0.50

    var paper: Color { Color(color(\.paper)) }
    var sidebar: Color { Color(color(\.sidebar)) }
    var selected: Color { Color(color(\.selection)) }
    var rule: Color { Color(color(\.rule)) }
    var ink: Color { Color(inkColor) }
    var secondary: Color { Color(secondaryColor) }
    var accent: Color { Color(accentColor) }

    var inkColor: EditorColor { color(\.ink) }
    var secondaryColor: EditorColor { color(\.secondary) }
    var accentColor: EditorColor { color(\.accent) }
    var dimmedInk: EditorColor { color(\.dimmed, opacity: Self.paragraphFocusOpacity) }
    var raisedColor: EditorColor { color(\.raised) }
    var codeStringColor: EditorColor { syntaxColor(light: 0x287050, dark: 0x9BD1AA) }
    var codeNumberColor: EditorColor { syntaxColor(light: 0x765198, dark: 0xD6B2F3) }

    func completedTaskInk(dimmed: Bool) -> EditorColor {
        color(\.dimmed, opacity: dimmed ? Self.paragraphFocusOpacity * 0.85 : 1)
    }

    func iconColor(_ color: SidebarIconColor) -> EditorColor {
        switch color {
        case .red: syntaxColor(light: 0xC23B3B, dark: 0xF28B87)
        case .orange: syntaxColor(light: 0xB85A13, dark: 0xF2A766)
        case .yellow: syntaxColor(light: 0x8F6B00, dark: 0xE8C95A)
        case .green: syntaxColor(light: 0x2F7D43, dark: 0x8FD19A)
        case .teal: syntaxColor(light: 0x12777C, dark: 0x74CFD0)
        case .blue: syntaxColor(light: 0x2C66C4, dark: 0x86B4FA)
        case .purple: syntaxColor(light: 0x7A47B8, dark: 0xC5A2F5)
        case .pink: syntaxColor(light: 0xB83A7C, dark: 0xF29AC6)
        }
    }

    func calloutColor(_ callout: MarkdownDocument.Callout) -> EditorColor {
        switch callout {
        case .note: syntaxColor(light: 0x295E93, dark: 0x91BEED)
        case .tip: syntaxColor(light: 0x2F6950, dark: 0xA0D4B4)
        case .important: syntaxColor(light: 0x724791, dark: 0xD1AFE9)
        case .warning: syntaxColor(light: 0x7D5919, dark: 0xEAC484)
        case .caution: syntaxColor(light: 0x9B403C, dark: 0xF0A5A1)
        }
    }

    private func color(_ field: KeyPath<Colors, UInt32>, opacity: CGFloat = 1) -> EditorColor {
        Self.adaptive(light[keyPath: field], dark?[keyPath: field], opacity: opacity)
    }

    private func syntaxColor(light lightValue: UInt32, dark darkValue: UInt32) -> EditorColor {
        if dark != nil { return Self.adaptive(lightValue, darkValue) }
        return Self.rgb(light.paper < 0x808080 ? darkValue : lightValue)
    }

    private static func adaptive(_ lightValue: UInt32, _ darkValue: UInt32?, opacity: CGFloat = 1) -> EditorColor {
        guard let darkValue else { return rgb(lightValue, opacity: opacity) }

        #if os(macOS)
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return Self.rgb(isDark ? darkValue : lightValue, opacity: opacity)
        }
        #else
        return UIColor { traits in
            Self.rgb(traits.userInterfaceStyle == .dark ? darkValue : lightValue, opacity: opacity)
        }
        #endif
    }

    private static func rgb(_ hex: UInt32, opacity: CGFloat = 1) -> EditorColor {
        let red = CGFloat((hex >> 16) & 255) / 255
        let green = CGFloat((hex >> 8) & 255) / 255
        let blue = CGFloat(hex & 255) / 255
        #if os(macOS)
        return NSColor(srgbRed: red, green: green, blue: blue, alpha: opacity)
        #else
        return UIColor(red: red, green: green, blue: blue, alpha: opacity)
        #endif
    }
}
