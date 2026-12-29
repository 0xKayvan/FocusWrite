import CoreText

#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct EditorFontWeight: Identifiable {
    let id: String
    let title: String
    let font: EditorFont

    static let standardWeights: [(coordinate: CGFloat, title: String, system: EditorFont.Weight)] = [
        (100, "Thin", .ultraLight),
        (200, "Extra Light", .thin),
        (300, "Light", .light),
        (400, "Regular", .regular),
        (500, "Medium", .medium),
        (600, "Semibold", .semibold),
        (700, "Bold", .bold),
        (800, "Heavy", .heavy),
        (900, "Black", .black)
    ]

    @MainActor static func choices(for family: String) -> [Self] {
        let size: CGFloat = 16
        if family == EditorPreferences.systemMonospace {
            return systemChoices(size: size)
        }

        let names: [String]
        if family == BundledEditorFonts.persianFamily {
            names = ["KawkabMono-Regular", "KawkabMono-Bold"]
        } else {
            #if os(macOS)
            names = NSFontManager.shared.availableMembers(ofFontFamily: family)?.compactMap { $0.first as? String } ?? []
            #else
            names = UIFont.fontNames(forFamilyName: family)
            #endif
        }
        guard !names.isEmpty else { return [] }

        let base = EditorPreferences.font(for: family, size: size)
        let baseFace = CTFontCreateWithName(base.fontName as CFString, size, nil)
        let variations = variableWeights(for: base, face: baseFace)
        if variations.count > 1 { return variations }

        let isItalic = CTFontGetSymbolicTraits(baseFace).contains(.traitItalic)
        let baseWidth = trait(kCTFontWidthTrait, of: baseFace)
        var candidates: [(choice: Self, weight: CGFloat, widthDistance: CGFloat)] = []
        for name in names {
            guard let font = EditorFont(name: name, size: size) else { continue }
            let face = CTFontCreateWithName(name as CFString, size, nil)
            guard CTFontGetSymbolicTraits(face).contains(.traitItalic) == isItalic else { continue }
            let title = (CTFontCopyLocalizedName(face, kCTFontStyleNameKey, nil) as String?) ?? name
            candidates.append((Self(id: name, title: title, font: font), trait(kCTFontWeightTrait, of: face),
                               abs(trait(kCTFontWidthTrait, of: face) - baseWidth)))
        }

        // Prefer the default face and the closest width when several faces share a weight.
        candidates.sort { lhs, rhs in
            if lhs.weight != rhs.weight { return lhs.weight < rhs.weight }
            if lhs.widthDistance != rhs.widthDistance { return lhs.widthDistance < rhs.widthDistance }
            if lhs.choice.id == base.fontName { return rhs.choice.id != base.fontName }
            if rhs.choice.id == base.fontName { return false }
            return lhs.choice.title.count < rhs.choice.title.count
        }
        var seenWeights = Set<CGFloat>()
        return candidates.filter { seenWeights.insert($0.weight).inserted }.map(\.choice)
    }

    private static func systemChoices(size: CGFloat) -> [Self] {
        let candidates = standardWeights.map { weight in
            let font = EditorFont.monospacedSystemFont(ofSize: size, weight: weight.system)
            let traits = font.fontDescriptor.object(forKey: .traits) as? [String: Any]
            let actualWeight = (traits?[kCTFontWeightTrait as String] as? NSNumber)?.doubleValue
            let requestedWeight = Double(weight.system.rawValue)
            let title = switch weight.system {
            case .ultraLight: "Ultra Light"
            case .thin: "Thin"
            default: weight.title
            }
            let choice = Self(id: "system-\(Int(weight.coordinate))", title: title, font: font)
            return (choice: choice, coordinate: weight.coordinate, distance: abs((actualWeight ?? requestedWeight) - requestedWeight))
        }

        // The system can return the same face for several requested weights.
        var seen = Set<EditorFont>()
        return candidates.sorted { $0.distance < $1.distance }
            .filter { seen.insert($0.choice.font).inserted }
            .sorted { $0.coordinate < $1.coordinate }
            .map(\.choice)
    }

    private static func trait(_ key: CFString, of font: CTFont) -> CGFloat {
        ((CTFontCopyTraits(font) as NSDictionary)[key] as? NSNumber).map { CGFloat($0.doubleValue) } ?? 0
    }

    private static func variableWeights(for font: EditorFont, face: CTFont) -> [Self] {
        let weightAxis = NSNumber(value: 0x77676874) // wght
        guard CTFontCopyTable(face, 0x66766172, []) != nil, // fvar
              let axes = CTFontCopyVariationAxes(face) as? [[String: Any]],
              let axis = axes.first(where: { $0[kCTFontVariationAxisIdentifierKey as String] as? NSNumber == weightAxis }),
              let minimum = axis[kCTFontVariationAxisMinimumValueKey as String] as? NSNumber,
              let maximum = axis[kCTFontVariationAxisMaximumValueKey as String] as? NSNumber,
              let defaultValue = axis[kCTFontVariationAxisDefaultValueKey as String] as? NSNumber else { return [] }

        let range = CGFloat(minimum.doubleValue)...CGFloat(maximum.doubleValue)
        var coordinates = Set(standardWeights.map(\.coordinate).filter(range.contains))
        coordinates.formUnion([range.lowerBound, CGFloat(defaultValue.doubleValue), range.upperBound])
        return coordinates.sorted().compactMap { coordinate in
            let descriptor = font.fontDescriptor.addingAttributes([
                .init(rawValue: kCTFontVariationAttribute as String): [weightAxis: coordinate]
            ])
            let weighted: EditorFont? = EditorFont(descriptor: descriptor, size: font.pointSize)
            guard let weighted else { return nil }
            let title = standardWeights.first { $0.coordinate == coordinate }?.title ?? coordinate.formatted()
            return Self(id: "wght-\(coordinate)", title: title, font: weighted)
        }
    }
}
