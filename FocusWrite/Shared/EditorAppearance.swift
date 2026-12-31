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
    case light = "Light"
    case paper = "Paper"
    case lamplight = "Lamplight"
    case dark = "Dark"
    case ink = "Ink"
    case graphite = "Graphite"
    case dusk = "Dusk"

    var id: Self { self }

    init?(savedValue: String) {
        switch savedValue {
        case "Sepia": self = .paper
        case "Mist": self = .light
        case "Forest": self = .graphite
        case "Midnight": self = .dusk
        default: self.init(rawValue: savedValue)
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light, .paper, .lamplight: .light
        case .dark, .ink, .graphite, .dusk: .dark
        }
    }

    var browserColorScheme: ColorScheme? { self == .lamplight ? .dark : colorScheme }

    func resolved(for colorScheme: ColorScheme) -> Self {
        guard self == .system else { return self }
        return colorScheme == .dark ? .dark : .light
    }

    var palette: EditorPalette {
        switch self {
        case .system: EditorPalette(light: Self.lightColors, dark: Self.darkColors)
        case .light: EditorPalette(light: Self.lightColors)
        case .paper: EditorPalette(light: .init(
            paper: 0xFAF5EB, sidebar: 0xF0E9DA, raised: 0xECE2D1, selection: 0xE9DAC2, rule: 0xDED2BD,
            ink: 0x2F271E, secondary: 0x5D5042, accent: 0x874624, dimmed: 0x786957
        ))
        case .lamplight: EditorPalette(light: .init(
            paper: 0xF9F2E4, sidebar: 0xEFE7D8, raised: 0xEEE4D0, selection: 0xDFE7D7, rule: 0xDFD3BC,
            ink: 0x2B3026, secondary: 0x625C4E, accent: 0x335F51, dimmed: 0x746A57
        ))
        case .dark: EditorPalette(light: Self.darkColors)
        case .ink: EditorPalette(light: Self.inkColors(paper: 0x0A0B0B))
        case .graphite: EditorPalette(light: .init(
            paper: 0x1A1B1E, sidebar: 0x222428, raised: 0x292C31, selection: 0x313D3C, rule: 0x353942,
            ink: 0xE7E8EA, secondary: 0xACB2BC, accent: 0x9CCFBF, dimmed: 0x838D9A
        ))
        case .dusk: EditorPalette(light: .init(
            paper: 0x181525, sidebar: 0x211D31, raised: 0x2B2440, selection: 0x382F53, rule: 0x3B3452,
            ink: 0xEEE9F8, secondary: 0xB9B0CB, accent: 0xCBB1F6, dimmed: 0x8B82A2
        ))
        }
    }

    var browserPalette: EditorPalette {
        switch self {
        case .lamplight: EditorPalette(light: .init(
            paper: 0x27302C, sidebar: 0x202725, raised: 0x303B34, selection: 0x384A41, rule: 0x46524B,
            ink: 0xEBEFE5, secondary: 0xBAC6B9, accent: 0xB3D3BD, dimmed: 0x8B9B8E
        ))
        case .ink: EditorPalette(light: Self.inkColors(paper: 0x101110))
        default: palette
        }
    }

    private static let lightColors = EditorPalette.Colors(
        paper: 0xFBFCFE, sidebar: 0xF2F4F7, raised: 0xEBEFF4, selection: 0xE2ECFA, rule: 0xDCE2E9,
        ink: 0x1D2634, secondary: 0x4C586B, accent: 0x245EAD, dimmed: 0x677487
    )

    private static let darkColors = EditorPalette.Colors(
        paper: 0x0B0D10, sidebar: 0x141820, raised: 0x1C222C, selection: 0x22334D, rule: 0x2B3442,
        ink: 0xE4EAF4, secondary: 0xA1AEC1, accent: 0x91BEFF, dimmed: 0x728198
    )

    private static func inkColors(paper: UInt32) -> EditorPalette.Colors {
        .init(paper: paper, sidebar: 0x141514, raised: 0x1D1E1B, selection: 0x322C23, rule: 0x2D2E29,
              ink: 0xEDEAE2, secondary: 0xAAA89F, accent: 0xDFBD8B, dimmed: 0x7C7A70)
    }
}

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
            let bundle = Bundle.app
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
