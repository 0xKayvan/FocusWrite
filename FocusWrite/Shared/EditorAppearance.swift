import CoreText
import SwiftUI

#if os(macOS)
import AppKit
typealias EditorFont = NSFont
typealias EditorColor = NSColor
#else
import UIKit
typealias EditorFont = UIFont
typealias EditorColor = UIColor
#endif

enum EditorTheme: String, CaseIterable, Identifiable {
    case system = "System"
    case paper = "Paper"
    case sepia = "Sepia"
    case mist = "Mist"
    case graphite = "Graphite"
    case forest = "Forest"
    case midnight = "Midnight"

    var id: Self { self }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .paper, .sepia, .mist: .light
        case .graphite, .forest, .midnight: .dark
        }
    }

    var palette: EditorPalette {
        switch self {
        case .system: EditorPalette(light: Self.paperColors, dark: Self.graphiteColors)
        case .paper: EditorPalette(light: Self.paperColors)
        case .sepia: EditorPalette(light: .init(
            paper: 0xF5E9D1, sidebar: 0xEDDDC2, raised: 0xEAD7B8, rule: 0xDAC5A3,
            ink: 0x3F2B1F, secondary: 0x725742, accent: 0x9B462C, dimmed: 0xA48E76
        ))
        case .mist: EditorPalette(light: .init(
            paper: 0xF1F6F8, sidebar: 0xE5EFF2, raised: 0xDAE9EF, rule: 0xCEDDE4,
            ink: 0x202F38, secondary: 0x536874, accent: 0x256781, dimmed: 0x879BA6
        ))
        case .graphite: EditorPalette(light: Self.graphiteColors)
        case .forest: EditorPalette(light: .init(
            paper: 0x1B2520, sidebar: 0x253229, raised: 0x303F34, rule: 0x37473B,
            ink: 0xEBEFE3, secondary: 0xB0BEA9, accent: 0xAAD49F, dimmed: 0x708375
        ))
        case .midnight: EditorPalette(light: .init(
            paper: 0x191D2C, sidebar: 0x23283B, raised: 0x2F3750, rule: 0x343C54,
            ink: 0xECEFFD, secondary: 0xB1BBD6, accent: 0xB2BFFF, dimmed: 0x747E9B
        ))
        }
    }

    private static let paperColors = EditorPalette.Colors(
        paper: 0xFAF9F6, sidebar: 0xF1EFEA, raised: 0xE8E3DB, rule: 0xE5E0D7,
        ink: 0x292621, secondary: 0x70695F, accent: 0x9A4B31, dimmed: 0xA9A298
    )

    private static let graphiteColors = EditorPalette.Colors(
        paper: 0x201F1D, sidebar: 0x272623, raised: 0x39342E, rule: 0x37342E,
        ink: 0xE7E1D8, secondary: 0xADA397, accent: 0xEDA98C, dimmed: 0x797168
    )
}

struct EditorPalette {
    struct Colors {
        let paper: UInt32
        let sidebar: UInt32
        let raised: UInt32
        let rule: UInt32
        let ink: UInt32
        let secondary: UInt32
        let accent: UInt32
        let dimmed: UInt32
    }

    let light: Colors
    var dark: Colors? = nil

    var paper: Color { Color(color(\.paper)) }
    var sidebar: Color { Color(color(\.sidebar)) }
    var selected: Color { Color(raisedColor) }
    var hover: Color { selected.opacity(0.55) }
    var rule: Color { Color(color(\.rule)) }
    var ink: Color { Color(inkColor) }
    var secondary: Color { Color(secondaryColor) }
    var accent: Color { Color(accentColor) }

    var inkColor: EditorColor { color(\.ink) }
    var secondaryColor: EditorColor { color(\.secondary) }
    var accentColor: EditorColor { color(\.accent) }
    var dimmedInk: EditorColor { color(\.dimmed) }
    var raisedColor: EditorColor { color(\.raised) }
    var codeStringColor: EditorColor { syntaxColor(light: 0x287050, dark: 0x9BD1AA) }
    var codeNumberColor: EditorColor { syntaxColor(light: 0x765198, dark: 0xD6B2F3) }

    func calloutColor(_ callout: MarkdownDocument.Callout) -> EditorColor {
        switch callout {
        case .note: syntaxColor(light: 0x295E93, dark: 0x91BEED)
        case .tip: syntaxColor(light: 0x2F6950, dark: 0xA0D4B4)
        case .important: syntaxColor(light: 0x724791, dark: 0xD1AFE9)
        case .warning: syntaxColor(light: 0x7D5919, dark: 0xEAC484)
        case .caution: syntaxColor(light: 0x9B403C, dark: 0xF0A5A1)
        }
    }

    private func color(_ field: KeyPath<Colors, UInt32>) -> EditorColor {
        Self.adaptive(light[keyPath: field], dark?[keyPath: field])
    }

    private func syntaxColor(light lightValue: UInt32, dark darkValue: UInt32) -> EditorColor {
        if dark != nil { return Self.adaptive(lightValue, darkValue) }
        return Self.rgb(light.paper < 0x808080 ? darkValue : lightValue)
    }

    private static func adaptive(_ lightValue: UInt32, _ darkValue: UInt32?) -> EditorColor {
        guard let darkValue else { return rgb(lightValue) }

        #if os(macOS)
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return Self.rgb(isDark ? darkValue : lightValue)
        }
        #else
        return UIColor { traits in Self.rgb(traits.userInterfaceStyle == .dark ? darkValue : lightValue) }
        #endif
    }

    private static func rgb(_ hex: UInt32) -> EditorColor {
        let red = CGFloat((hex >> 16) & 255) / 255
        let green = CGFloat((hex >> 8) & 255) / 255
        let blue = CGFloat(hex & 255) / 255
        #if os(macOS)
        return NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
        #else
        return UIColor(red: red, green: green, blue: blue, alpha: 1)
        #endif
    }
}

extension EditorPreferences {
    var font: EditorFont { font(for: .body) }
    var headingFont: EditorFont { font(for: .heading) }
    var codeFont: EditorFont { font(for: .code) }

    private func font(for role: WritingFontRole) -> EditorFont {
        let family = family(for: role)
        let size = size(for: role)
        if let id = weightID(for: role), let weight = EditorFontWeight.choices(for: family).first(where: { $0.id == id }) {
            return EditorFonts.resize(weight.font, to: size)
        }
        let font = Self.font(for: family, size: size)
        return role == .heading ? MarkdownLayoutManager.styledFont(font, bold: true, italic: false) : font
    }

    static var availableFontFamilies: [String] {
        BundledEditorFonts.register()
        #if os(macOS)
        var families = Set(NSFontManager.shared.availableFontFamilies)
        #else
        var families = Set(UIFont.familyNames)
        #endif
        if BundledEditorFonts.persianFont(size: 16) != nil { families.insert(BundledEditorFonts.persianFamily) }
        return [systemMonospace] + families.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    static func font(for family: String, size: CGFloat) -> EditorFont {
        if family == BundledEditorFonts.persianFamily, let font = BundledEditorFonts.persianFont(size: size) {
            return font
        }
        if family != systemMonospace {
            #if os(macOS)
            if let font = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size) {
                return font
            }
            #else
            let descriptor = UIFontDescriptor(fontAttributes: [.family: family])
            return UIFont(descriptor: descriptor, size: size)
            #endif
        }
        return .monospacedSystemFont(ofSize: size, weight: .regular)
    }
}

enum BundledEditorFonts {
    static let persianFamily = "Kawkab Mono"

    private static let registration: Void = {
        for name in ["KawkabMono-Regular", "KawkabMono-Bold"] {
            let bundle = Bundle.main
            if let url = bundle.url(forResource: name, withExtension: "otf") ??
                bundle.url(forResource: name, withExtension: "otf", subdirectory: "Fonts") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }()

    static func register() { _ = registration }

    static func persianFont(size: CGFloat, bold: Bool = false) -> EditorFont? {
        register()
        return EditorFont(name: bold ? "KawkabMono-Bold" : "KawkabMono-Regular", size: size)
    }

    static func persianFallback(for font: EditorFont) -> EditorFont {
        guard let weight = EditorFontWeight.standardWeights.first(where: {
            font == EditorFont.monospacedSystemFont(ofSize: font.pointSize, weight: $0.system)
        }) else { return font }
        return persianFont(size: font.pointSize, bold: weight.coordinate >= 600) ?? font
    }
}

struct EditorFonts: Equatable {
    let body: EditorFont
    let heading: EditorFont
    let code: EditorFont

    init(body: EditorFont, heading: EditorFont? = nil, code: EditorFont? = nil) {
        self.body = body
        self.heading = heading ?? MarkdownLayoutManager.styledFont(
            Self.resize(body, to: (body.pointSize * 1.5).rounded()), bold: true, italic: false
        )
        self.code = code ?? .monospacedSystemFont(ofSize: body.pointSize, weight: .regular)
    }

    var withPersianMonospace: EditorFonts {
        EditorFonts(body: BundledEditorFonts.persianFallback(for: body),
                    heading: BundledEditorFonts.persianFallback(for: heading),
                    code: BundledEditorFonts.persianFallback(for: code))
    }

    static func resize(_ font: EditorFont, to size: CGFloat) -> EditorFont {
        #if os(macOS)
        NSFont(descriptor: font.fontDescriptor, size: size) ?? NSFontManager.shared.convert(font, toSize: size)
        #else
        font.withSize(size)
        #endif
    }
}

enum EditorLayout {
    static func horizontalInset(viewport: CGFloat, writingWidth: WritingWidth) -> CGFloat {
        let margin: CGFloat = viewport < 440 ? 32 : 40
        let available = (viewport - 2 * margin) * writingWidth.columnFraction
        let column = max(1, min(writingWidth.points, available))
        return floor((viewport - column) / 2)
    }

    static func verticalInset(viewport: CGFloat, lineHeight: CGFloat, typewriterMode: Bool) -> CGFloat {
        typewriterMode ? max(0, floor((viewport - lineHeight) / 2)) : 42
    }
}
