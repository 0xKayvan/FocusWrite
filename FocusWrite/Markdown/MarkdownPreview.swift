#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct MarkdownPreview {
    let size: CGSize
    let baseline: CGFloat
    let draw: (CGContext, CGRect) -> Void

    static func lineAnchor(font: EditorFont) -> Self {
        Self(size: CGSize(width: 0, height: ceil(font.ascender - font.descender)), baseline: ceil(font.ascender)) { _, _ in }
    }

    static func callout(
        _ kind: MarkdownDocument.Callout, usesDefaultTitle: Bool, font: EditorFont, color: EditorColor, rightToLeft: Bool
    ) -> Self {
        let label = usesDefaultTitle ? NSAttributedString(string: kind.rawValue, attributes: [
            .font: font, .foregroundColor: color
        ]) : nil
        let labelSize = label?.size() ?? .zero
        let iconSide = ceil(font.pointSize * 0.9)
        let iconAdvance = calloutIconAdvance(for: font)
        let height = ceil(max(iconSide, labelSize.height, font.ascender - font.descender))
        return Self(size: CGSize(width: iconAdvance + ceil(labelSize.width), height: height), baseline: ceil(font.ascender)) { context, rect in
            let iconOrigin = rightToLeft ? rect.maxX - iconSide : rect.minX
            Lucide.draw(kind.symbol, in: CGRect(x: iconOrigin, y: rect.midY - iconSide / 2, width: iconSide, height: iconSide),
                        context: context, color: color.cgColor)
            let labelOrigin = rightToLeft ? rect.minX : rect.minX + iconAdvance
            label?.draw(at: CGPoint(x: labelOrigin, y: rect.midY - labelSize.height / 2))
        }
    }

    static func calloutIconAdvance(for font: EditorFont) -> CGFloat { ceil(font.pointSize * 0.9) + 6 }

    static func metadata(
        _ fields: [MarkdownMetadata.Field], width: CGFloat, font: EditorFont, palette: EditorPalette, dimmed: Bool, rightToLeft: Bool
    ) -> Self {
        let inset = min(12, width / 4)
        let textWidth = max(1, width - inset * 2)
        let rowFont = EditorFonts.resize(font, to: max(11, (font.pointSize * 0.84).rounded()))
        let keyFont = MarkdownLayoutManager.styledFont(rowFont, bold: true, italic: false)
        let color = dimmed ? palette.dimmedInk : palette.inkColor
        let direction: NSWritingDirection = rightToLeft ? .rightToLeft : .leftToRight
        let style = MarkdownLayoutManager.paragraphStyle(direction: direction)
        let rows = fields.map { field in
            let text = NSMutableAttributedString(string: field.name + "  ", attributes: [
                .font: keyFont, .foregroundColor: dimmed ? palette.dimmedInk : palette.secondaryColor, .paragraphStyle: style
            ])
            text.append(NSAttributedString(string: field.value, attributes: [
                .font: rowFont, .foregroundColor: color, .paragraphStyle: style
            ]))
            let bounds = text.boundingRect(with: CGSize(width: textWidth, height: .greatestFiniteMagnitude),
                                           options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            return (text, ceil(bounds.height) + 3)
        }
        let height = rows.reduce(inset * 2) { $0 + $1.1 }
        return Self(size: CGSize(width: width, height: height), baseline: height) { context, rect in
            context.setFillColor(palette.raisedColor.withAlphaComponent(dimmed ? 0.35 : 0.85).cgColor)
            context.addPath(CGPath(roundedRect: rect, cornerWidth: 6, cornerHeight: 6, transform: nil))
            context.fillPath()
            var y = rect.minY + inset
            for (text, rowHeight) in rows {
                text.draw(with: CGRect(x: rect.minX + inset, y: y, width: textWidth, height: rowHeight),
                          options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
                y += rowHeight
            }
        }
    }

    static func diagram(
        _ state: MarkdownImages.State, width: CGFloat, font: EditorFont, palette: EditorPalette, dimmed: Bool
    ) -> Self {
        if case .image(let image) = state {
            let scale = min(width / CGFloat(image.width), 520 / CGFloat(image.height), 0.8)
            let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
            return Self(size: CGSize(width: width, height: max(24, size.height)), baseline: size.height) { context, rect in
                let bounds = CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height)
                context.saveGState()
                context.addPath(CGPath(roundedRect: bounds, cornerWidth: 5, cornerHeight: 5, transform: nil))
                context.clip()
                context.setAlpha(dimmed ? 0.44 : 1)
                context.interpolationQuality = .high
                context.translateBy(x: bounds.minX, y: bounds.maxY)
                context.scaleBy(x: 1, y: -1)
                context.draw(image, in: CGRect(origin: .zero, size: size))
                context.restoreGState()
            }
        }

        let status: String
        if case .loading = state { status = "Rendering Mermaid diagram…" }
        else { status = "Mermaid diagram unavailable" }
        let font = EditorFonts.resize(font, to: max(11, font.pointSize * 0.82))
        let label = NSAttributedString(string: status, attributes: [
            .font: font, .foregroundColor: dimmed ? palette.dimmedInk : palette.secondaryColor
        ])
        let height = ceil(label.size().height) + 16
        return Self(size: CGSize(width: width, height: height), baseline: height) { _, rect in
            label.draw(in: rect.insetBy(dx: 8, dy: 8))
        }
    }

    static func table(
        _ row: MarkdownDocument.TableRow, width: CGFloat, fonts: EditorFonts, palette: EditorPalette, dimmed: Bool
    ) -> Self {
        let inset = min(8, width / CGFloat(row.cells.count) / 4)
        let totalWeight = row.weights.reduce(0, +)
        let equalWidth = width / CGFloat(row.cells.count)
        let widths = row.weights.map { equalWidth * 0.55 + width * 0.45 * $0 / totalWeight }
        let cellFont = row.isHeader ? MarkdownLayoutManager.styledFont(fonts.body, bold: true, italic: false) : fonts.body
        let codeFont = EditorFonts.resize(fonts.code, to: fonts.body.pointSize)
        let color = dimmed ? palette.dimmedInk : palette.inkColor
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let cells = row.cells.enumerated().map { index, text in
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byWordWrapping
            switch row.alignments[index] {
            case .leading: paragraph.alignment = .left
            case .center: paragraph.alignment = .center
            case .trailing: paragraph.alignment = .right
            }
            let label = NSMutableAttributedString()
            if let formatted = try? AttributedString(markdown: text, options: options) {
                for run in formatted.runs {
                    let intent = run.inlinePresentationIntent ?? []
                    let isCode = intent.contains(.code)
                    let bold = row.isHeader || intent.contains(.stronglyEmphasized)
                    let italic = intent.contains(.emphasized)
                    let baseFont = isCode ? codeFont : cellFont
                    let font = bold || italic ? MarkdownLayoutManager.styledFont(baseFont, bold: bold, italic: italic) : baseFont
                    let isLink = run.link != nil
                    var attributes: [NSAttributedString.Key: Any] = [
                        .font: font, .foregroundColor: isLink && !dimmed ? palette.accentColor : color
                    ]
                    if isCode && !dimmed {
                        attributes[.backgroundColor] = palette.raisedColor.withAlphaComponent(0.65)
                    }
                    if intent.contains(.strikethrough) {
                        attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                    }
                    if isLink { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
                    label.append(NSAttributedString(string: String(formatted[run.range].characters), attributes: attributes))
                }
            } else {
                label.append(NSAttributedString(string: text, attributes: [.font: cellFont, .foregroundColor: color]))
            }
            paragraph.baseWritingDirection = WritingParagraphs.naturalDirection(in: label.string) ?? .leftToRight
            label.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: label.length))
            return label
        }

        let cellHeights = zip(cells, widths).map { cell, width in
            cell.boundingRect(with: CGSize(width: max(1, width - 2 * inset), height: CGFloat.greatestFiniteMagnitude),
                              options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height
        }
        let height = ceil(max(fonts.body.pointSize * 1.15, cellHeights.max() ?? 0)) + 12

        return Self(size: CGSize(width: width, height: height), baseline: height) { context, rect in
            context.saveGState()
            defer { context.restoreGState() }
            context.clip(to: rect)
            if row.isHeader {
                context.setFillColor(palette.raisedColor.withAlphaComponent(dimmed ? 0.33 : 0.85).cgColor)
                context.fill(rect)
            }
            context.setFillColor(palette.secondaryColor.withAlphaComponent(dimmed ? 0.18 : 0.32).cgColor)
            context.fill(CGRect(x: rect.minX, y: rect.maxY - 0.65, width: rect.width, height: 0.65))
            if row.isHeader {
                context.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 0.65))
            }

            var x = rect.minX
            for index in cells.indices {
                context.fill(CGRect(x: x, y: rect.minY, width: 0.65, height: rect.height))
                cells[index].draw(with: CGRect(
                    x: x + inset, y: rect.minY + 6, width: max(1, widths[index] - 2 * inset), height: rect.height - 12
                ), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
                x += widths[index]
            }
            context.fill(CGRect(x: rect.maxX - 0.65, y: rect.minY, width: 0.65, height: rect.height))
        }
    }

    static func image(
        _ state: MarkdownImages.State, alt: String, block: Bool, width: CGFloat,
        font: EditorFont, palette: EditorPalette, dimmed: Bool
    ) -> Self {
        let maximumWidth = max(1, min(width, block ? 620 : font.pointSize * 8))
        let maximumHeight = block ? 360 : font.pointSize * 4.5
        let color = dimmed ? palette.dimmedInk : palette.secondaryColor
        let captionFont = EditorFont.systemFont(ofSize: max(10, font.pointSize * 0.82), weight: .regular)
        let caption = NSAttributedString(string: alt, attributes: [.font: captionFont, .foregroundColor: color])

        if case .image(let image) = state {
            let ratio = min(1, maximumWidth / CGFloat(image.width), maximumHeight / CGFloat(image.height))
            let imageSize = CGSize(width: CGFloat(image.width) * ratio, height: CGFloat(image.height) * ratio)
            let showCaption = block && !alt.isEmpty
            let captionHeight = showCaption ? ceil(caption.boundingRect(
                with: CGSize(width: imageSize.width, height: CGFloat.greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil
            ).height) + 5 : 0
            let height = imageSize.height + captionHeight
            return Self(size: CGSize(width: imageSize.width, height: height), baseline: height) { context, rect in
                context.saveGState()
                let area = CGRect(origin: rect.origin, size: imageSize)
                context.addPath(CGPath(roundedRect: area, cornerWidth: 4, cornerHeight: 4, transform: nil))
                context.clip()
                context.setAlpha(dimmed ? 0.44 : 1)
                context.interpolationQuality = .high
                context.translateBy(x: area.minX, y: area.maxY)
                context.scaleBy(x: 1, y: -1)
                context.draw(image, in: CGRect(origin: .zero, size: imageSize))
                context.restoreGState()
                if showCaption {
                    caption.draw(with: CGRect(
                        x: area.minX, y: area.maxY + 5, width: area.width, height: captionHeight - 5
                    ), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
                }
            }
        }

        let fallback = alt.isEmpty ? "Image" : alt
        let status: String
        switch state {
        case .unavailable: status = "Image unavailable"
        default: status = "Loading image…"
        }
        let label = NSAttributedString(
            string: block ? (alt.isEmpty ? status : "\(fallback) · \(status)") : fallback,
            attributes: [.font: captionFont, .foregroundColor: color]
        )
        let labelWidth = min(maximumWidth, max(block ? 90 : 22, label.size().width + 16))
        let height = ceil(max(font.pointSize * 1.2, label.boundingRect(
            with: CGSize(width: max(1, labelWidth - 16), height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil
        ).height)) + (block ? 12 : 4)
        return Self(size: CGSize(width: labelWidth, height: height), baseline: height - 3) { context, rect in
            context.saveGState()
            context.setFillColor(palette.raisedColor.withAlphaComponent(dimmed ? 0.4 : 0.8).cgColor)
            context.addPath(CGPath(roundedRect: rect, cornerWidth: 4, cornerHeight: 4, transform: nil))
            context.fillPath()
            label.draw(with: rect.insetBy(dx: 8, dy: block ? 6 : 2),
                       options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            context.restoreGState()
        }
    }

    static func math(
        _ formula: MarkdownMath.Node, block: Bool, width: CGFloat, font: EditorFont, color: EditorColor
    ) -> Self {
        let box = MarkdownMath.typeset(formula, size: font.pointSize * (block ? 1.17 : 1)) { color.cgColor }
        let scale = min(1, width / max(1, box.width))
        let boxWidth = box.width * scale
        let padding: CGFloat = block ? 7 : 0
        let height = (box.ascent + box.descent) * scale + 2 * padding
        let displayedWidth = block ? width : max(1, boxWidth)

        return Self(size: CGSize(width: displayedWidth, height: max(1, height)), baseline: box.ascent * scale + padding) {
            context, rect in
            context.saveGState()
            context.translateBy(x: rect.minX + (block ? (width - boxWidth) / 2 : 0), y: rect.minY + padding)
            context.scaleBy(x: scale, y: scale)
            box.draw(context, CGPoint(x: 0, y: box.ascent))
            context.restoreGState()
        }
    }
}
