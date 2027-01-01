#if os(macOS)
import AppKit
#else
import UIKit
#endif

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
