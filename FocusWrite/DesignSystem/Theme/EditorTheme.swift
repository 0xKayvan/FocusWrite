import SwiftUI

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
