import CoreText
import SwiftUI

#if os(macOS)
import AppKit
#else
import UIKit
#endif

enum Lucide {
    static let defaultTagIcon = "hash"

    // The font and canonical icon names come from lucide-static 1.96.0.
    private static let codepoints: [String: UInt16] = {
        guard let url = resource("lucide-codepoints", extension: "json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: UInt16].self, from: data)) ?? [:]
    }()

    // CTFont is immutable and Core Text permits sharing it across threads.
    nonisolated(unsafe) private static let font: CTFont? = {
        guard let url = resource("lucide", extension: "ttf"),
              let provider = CGDataProvider(url: url as CFURL), let font = CGFont(provider) else { return nil }
        return CTFontCreateWithGraphicsFont(font, 24, nil, nil)
    }()

    static let names = codepoints.keys.sorted()

    static func tagIcon(_ name: String?) -> String {
        if let name, codepoints[name] != nil { return name }
        return defaultTagIcon
    }

    private static func resource(_ name: String, extension ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext) ??
            Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "LucideResources")
    }

    @MainActor static func label(_ title: String, _ name: String, size: CGFloat = 16) -> Label<Text, Image> {
        Label { Text(title) } icon: { image(name, size: size) }
    }

    @MainActor static func image(_ name: String, size: CGFloat = 16, tint: CGColor? = nil) -> Image {
        #if os(macOS)
        Image(nsImage: nativeImage(name, size: size, tint: tint)).renderingMode(tint == nil ? .template : .original)
        #else
        Image(uiImage: nativeImage(name, size: size, tint: tint)).renderingMode(tint == nil ? .template : .original)
        #endif
    }

    #if os(macOS)
    @MainActor static func nativeImage(_ name: String, size: CGFloat = 16, tint: CGColor? = nil) -> NSImage {
        let image = NSImage(size: CGSize(width: size, height: size), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            draw(name, in: rect, context: context, color: tint ?? CGColor(gray: 0, alpha: 1))
            return true
        }
        image.isTemplate = tint == nil
        return image
    }
    #else
    @MainActor static func nativeImage(_ name: String, size: CGFloat = 16, tint: CGColor? = nil) -> UIImage {
        let bounds = CGRect(x: 0, y: 0, width: size, height: size)
        return UIGraphicsImageRenderer(bounds: bounds).image { renderer in
            draw(name, in: bounds, context: renderer.cgContext, color: tint ?? CGColor(gray: 0, alpha: 1))
        }
        .withRenderingMode(tint == nil ? .alwaysTemplate : .alwaysOriginal)
    }
    #endif

    static func draw(_ name: String, in rect: CGRect, context: CGContext, color: CGColor) {
        guard let font, var character = codepoints[name] else { return }
        var glyph: CGGlyph = 0
        guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1),
              let path = CTFontCreatePathForGlyph(font, glyph, nil) else { return }
        let scale = min(rect.width, rect.height) / 24
        context.saveGState()
        context.translateBy(x: rect.midX - 12 * scale, y: rect.midY + 12 * scale)
        context.scaleBy(x: scale, y: -scale)
        context.setFillColor(color)
        context.addPath(path)
        context.fillPath()
        context.restoreGState()
    }
}
