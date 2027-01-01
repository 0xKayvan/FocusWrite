import CoreText

#if os(macOS)
import AppKit
#else
import UIKit
#endif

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
