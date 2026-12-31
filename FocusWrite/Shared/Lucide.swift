import CoreText
import SwiftUI

#if os(macOS)
import AppKit
#else
import UIKit
#endif

enum Lucide {
    static let defaultTagIcon = "hash"

    // Stroke widths are in units of the 24-unit icon grid.
    private static let fontStroke: CGFloat = 2
    private static let minimumStroke: CGFloat = 1

    /// Keeps lines 1 point wide at every icon size, except in large icons, where they would look too faint.
    private static func stroke(forSide side: CGFloat) -> CGFloat {
        min(fontStroke, max(minimumStroke, 24 / side))
    }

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

    static func hasIcon(_ name: String) -> Bool { codepoints[name] != nil }

    private static func resource(_ name: String, extension ext: String) -> URL? {
        Bundle.app.url(forResource: name, withExtension: ext) ??
            Bundle.app.url(forResource: name, withExtension: ext, subdirectory: "LucideResources")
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

    // NSCache is safe to share across threads.
    nonisolated(unsafe) private static let thinnedPaths = NSCache<NSString, CGPath>()

    private static func path(for name: String, stroke: CGFloat) -> CGPath? {
        let key = "\(name) \(stroke)" as NSString
        if let path = thinnedPaths.object(forKey: key) { return path }
        guard let font, var character = codepoints[name] else { return nil }
        var glyph: CGGlyph = 0
        guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1),
              let path = CTFontCreatePathForGlyph(font, glyph, nil) else { return nil }
        guard stroke < fontStroke else { return path }
        // Trimming the filled outline evenly on both sides leaves the same icon with a thinner stroke.
        let trim = path.copy(strokingWithWidth: fontStroke - stroke, lineCap: .round, lineJoin: .round, miterLimit: 1)
        let thinned = path.subtracting(trim)
        thinnedPaths.setObject(thinned, forKey: key)
        return thinned
    }

    static func draw(_ name: String, in rect: CGRect, context: CGContext, color: CGColor) {
        let side = min(rect.width, rect.height)
        guard side > 0, let path = path(for: name, stroke: stroke(forSide: side)) else { return }
        let scale = side / 24
        context.saveGState()
        context.translateBy(x: rect.midX - 12 * scale, y: rect.midY + 12 * scale)
        context.scaleBy(x: scale, y: -scale)
        context.setFillColor(color)
        context.addPath(path)
        context.fillPath()
        context.restoreGState()
    }
}
