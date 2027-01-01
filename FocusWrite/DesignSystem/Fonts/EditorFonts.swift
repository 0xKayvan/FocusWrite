#if os(macOS)
import AppKit
#else
import UIKit
#endif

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
