import CoreGraphics
import CoreText
import Foundation

enum MarkdownMath {
    indirect enum Node {
        case row([Node])
        case text(String)
        case fraction(Node, Node)
        case root(Node)
        case script(base: Node, subscript: Node?, superscript: Node?)
        case superscriptLabel(String)
    }

    struct Box {
        let width: CGFloat
        let ascent: CGFloat
        let descent: CGFloat
        let draw: (CGContext, CGPoint) -> Void
    }

    private static let symbols = [
        "alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ", "epsilon": "ε", "varepsilon": "ϵ",
        "zeta": "ζ", "eta": "η", "theta": "θ", "vartheta": "ϑ", "iota": "ι", "kappa": "κ",
        "lambda": "λ", "mu": "μ", "nu": "ν", "xi": "ξ", "pi": "π", "rho": "ρ", "sigma": "σ",
        "tau": "τ", "phi": "φ", "varphi": "ϕ", "chi": "χ", "psi": "ψ", "omega": "ω",
        "Gamma": "Γ", "Delta": "Δ", "Theta": "Θ", "Lambda": "Λ", "Xi": "Ξ", "Pi": "Π",
        "Sigma": "Σ", "Phi": "Φ", "Psi": "Ψ", "Omega": "Ω",
        "pm": "±", "mp": "∓", "times": "×", "div": "÷", "cdot": "·", "le": "≤", "leq": "≤",
        "ge": "≥", "geq": "≥", "neq": "≠", "ne": "≠", "approx": "≈", "equiv": "≡", "sim": "∼",
        "infty": "∞", "partial": "∂", "nabla": "∇", "sum": "∑", "prod": "∏", "int": "∫",
        "oint": "∮", "in": "∈", "notin": "∉", "subset": "⊂", "subseteq": "⊆", "cup": "∪", "cap": "∩",
        "emptyset": "∅", "forall": "∀", "exists": "∃", "to": "→", "rightarrow": "→", "leftarrow": "←",
        "Rightarrow": "⇒", "Leftarrow": "⇐", "Leftrightarrow": "⇔", "ldots": "…", "cdots": "⋯",
        "langle": "⟨", "rangle": "⟩", "lvert": "|", "rvert": "|", "lVert": "‖", "rVert": "‖",
        "sin": "sin", "cos": "cos", "tan": "tan", "log": "log", "ln": "ln", "exp": "exp",
        "lim": "lim", "max": "max", "min": "min", "det": "det", "gcd": "gcd",
        "quad": "  ", "qquad": "    ", "limits": "", "nolimits": "", "displaystyle": ""
    ]

    static func parse(_ source: String) -> Node? {
        let text = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf16.count <= 2000 else { return nil }
        var parser = Parser(characters: Array(text))
        return parser.row(depth: 0, grouped: false)
    }

    private struct Parser {
        let characters: [Character]
        var index = 0

        mutating func row(depth: Int, grouped: Bool) -> Node? {
            guard depth < 24 else { return nil }
            var children: [Node] = []
            while index < characters.count {
                if characters[index] == "}" {
                    guard grouped else { return nil }
                    index += 1
                    return .row(children)
                }
                guard let base = atom(depth: depth) else { return nil }
                var above: Node?
                var below: Node?
                while index < characters.count, characters[index] == "^" || characters[index] == "_" {
                    let isAbove = characters[index] == "^"
                    index += 1
                    skipSpace()
                    guard let script = atom(depth: depth + 1) else { return nil }
                    if isAbove, above == nil {
                        above = script
                    } else if !isAbove, below == nil {
                        below = script
                    } else {
                        return nil
                    }
                }
                if above != nil || below != nil {
                    children.append(.script(base: base, subscript: below, superscript: above))
                } else {
                    children.append(base)
                }
            }
            return grouped ? nil : .row(children)
        }

        mutating func atom(depth: Int) -> Node? {
            guard depth < 24, index < characters.count else { return nil }
            let character = characters[index]
            index += 1
            switch character {
            case "{":
                return row(depth: depth + 1, grouped: true)
            case "}", "^", "_":
                return nil
            case "\\":
                return command(depth: depth + 1)
            case "-":
                return .text("−")
            default:
                if character.isWhitespace {
                    skipSpace()
                    return .text(" ")
                }
                return .text(String(character))
            }
        }

        mutating func command(depth: Int) -> Node? {
            guard index < characters.count else { return nil }
            let start = index
            while index < characters.count, characters[index].isLetter { index += 1 }
            if index == start {
                let escaped = characters[index]
                index += 1
                if escaped == "!" { return .text("") }
                if ",;: \\".contains(escaped) { return .text(" ") }
                return .text(String(escaped))
            }
            let name = String(characters[start..<index])
            if let symbol = MarkdownMath.symbols[name] {
                skipSpace()
                return .text(symbol)
            }
            switch name {
            case "frac", "dfrac", "tfrac":
                skipSpace()
                guard let numerator = atom(depth: depth) else { return nil }
                skipSpace()
                guard let denominator = atom(depth: depth) else { return nil }
                return .fraction(numerator, denominator)
            case "sqrt":
                skipSpace()
                guard let radicand = atom(depth: depth) else { return nil }
                return .root(radicand)
            case "left", "right":
                skipSpace()
                if index < characters.count, characters[index] == "." {
                    index += 1
                    return .text("")
                }
                return atom(depth: depth)
            case "text", "mathrm", "mathbf", "mathit", "operatorname":
                skipSpace()
                return atom(depth: depth)
            default:
                return nil
            }
        }

        mutating func skipSpace() {
            while index < characters.count, characters[index].isWhitespace { index += 1 }
        }
    }

    static func typeset(_ node: Node, size: CGFloat, color: @escaping () -> CGColor) -> Box {
        switch node {
        case .text(let text):
            return textBox(text, size: size, color: color)
        case .row(let items):
            let boxes = items.map { typeset($0, size: size, color: color) }
            return Box(
                width: boxes.reduce(0) { $0 + $1.width },
                ascent: boxes.map(\.ascent).max() ?? 0,
                descent: boxes.map(\.descent).max() ?? 0
            ) { context, baseline in
                var start = baseline
                for box in boxes {
                    box.draw(context, start)
                    start.x += box.width
                }
            }
        case .fraction(let top, let bottom):
            let numerator = typeset(top, size: size * 0.79, color: color)
            let denominator = typeset(bottom, size: size * 0.79, color: color)
            let width = max(numerator.width, denominator.width) + size * 0.24
            let axis = size * 0.24
            let gap = size * 0.12
            let topOffset = axis + gap + numerator.descent
            let bottomOffset = gap + denominator.ascent - axis
            return Box(width: width, ascent: topOffset + numerator.ascent, descent: bottomOffset + denominator.descent) {
                context, baseline in
                numerator.draw(context, CGPoint(x: baseline.x + (width - numerator.width) / 2, y: baseline.y - topOffset))
                denominator.draw(context, CGPoint(x: baseline.x + (width - denominator.width) / 2, y: baseline.y + bottomOffset))
                stroke(in: context, from: CGPoint(x: baseline.x, y: baseline.y - axis),
                       to: CGPoint(x: baseline.x + width, y: baseline.y - axis), size: size, color: color())
            }
        case .root(let content):
            let radicand = typeset(content, size: size, color: color)
            let radical = textBox("√", size: max(size, radicand.ascent + radicand.descent), color: color)
            let ascent = max(radical.ascent, radicand.ascent + size * 0.08)
            return Box(
                width: radical.width + radicand.width + 1, ascent: ascent,
                descent: max(radical.descent, radicand.descent)
            ) { context, baseline in
                radical.draw(context, baseline)
                let x = baseline.x + radical.width
                radicand.draw(context, CGPoint(x: x, y: baseline.y))
                stroke(in: context, from: CGPoint(x: x - 1, y: baseline.y - ascent),
                       to: CGPoint(x: x + radicand.width + 1, y: baseline.y - ascent), size: size, color: color())
            }
        case .script(let base, let below, let above):
            let item = typeset(base, size: size, color: color)
            let sub = below.map { typeset($0, size: size * 0.69, color: color) }
            let sup = above.map { typeset($0, size: size * 0.69, color: color) }
            let subOffset = max(item.descent, size * 0.24)
            let supOffset = max(item.ascent * 0.66, size * 0.46)
            return Box(
                width: item.width + max(sub?.width ?? 0, sup?.width ?? 0) + 1,
                ascent: max(item.ascent, sup.map { $0.ascent + supOffset } ?? 0),
                descent: max(item.descent, sub.map { $0.descent + subOffset } ?? 0)
            ) { context, baseline in
                item.draw(context, baseline)
                let x = baseline.x + item.width + 1
                sup?.draw(context, CGPoint(x: x, y: baseline.y - supOffset))
                sub?.draw(context, CGPoint(x: x, y: baseline.y + subOffset))
            }
        case .superscriptLabel(let label):
            let box = textBox(label, size: size * 0.72, color: color)
            let lift = size * 0.35
            return Box(width: box.width + 2, ascent: box.ascent + lift, descent: 0) { context, baseline in
                box.draw(context, CGPoint(x: baseline.x + 1, y: baseline.y - lift))
            }
        }
    }

    private static func textBox(_ text: String, size: CGFloat, color: @escaping () -> CGColor) -> Box {
        let font = CTFontCreateWithName("TimesNewRomanPSMT" as CFString, size, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true
        ]))
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        let width = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
        return Box(width: CGFloat(width), ascent: ascent, descent: descent) { context, baseline in
            context.saveGState()
            context.setFillColor(color())
            context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            context.textPosition = baseline
            CTLineDraw(line, context)
            context.restoreGState()
        }
    }

    private static func stroke(in context: CGContext, from start: CGPoint, to end: CGPoint, size: CGFloat, color: CGColor) {
        context.saveGState()
        context.setStrokeColor(color)
        context.setLineWidth(max(0.65, size * 0.052))
        context.move(to: start)
        context.addLine(to: end)
        context.strokePath()
        context.restoreGState()
    }
}
