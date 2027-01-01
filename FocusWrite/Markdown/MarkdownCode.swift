import Foundation

enum MarkdownCode {
    enum TokenKind: Equatable {
        case keyword, string, comment, number
    }

    struct Token {
        let kind: TokenKind
        let range: NSRange
    }

    private static let universal = """
        as async await break case catch class const continue default do else enum false for func function guard if import in
        let new nil null private public repeat return static struct super switch this throw true try type var void while yield
        """

    private static let languages: [String: String] = [
        "swift": "actor any associatedtype convenience deinit defer didSet extension fallthrough fileprivate final get inout init internal isolated mutating nonisolated open operator override package protocol required self Self set some throws typealias weak where willSet",
        "python": "and assert def del elif except False finally from global is lambda None nonlocal not or pass raise True with",
        "js": "debugger delete export extends finally from get instanceof of set typeof undefined with",
        "ts": "abstract any declare implements interface keyof never readonly satisfies type undefined unknown",
        "c": "auto char double extern float goto int long register short signed sizeof typedef union unsigned volatile",
        "cpp": "auto constexpr decltype delete friend namespace nullptr operator template typename using virtual void",
        "java": "abstract boolean byte char extends final finally implements int interface long native package protected short synchronized throws transient",
        "rust": "crate dyn impl loop match mod move mut pub ref self trait unsafe use where",
        "go": "chan defer fallthrough go goto interface map package range select",
        "sh": "done echo esac eval export fi function local then unset until",
        "json": ""
    ]

    private static let aliases = [
        "py": "python", "python3": "python", "javascript": "js", "jsx": "js",
        "typescript": "ts", "tsx": "ts", "c++": "cpp", "csharp": "java",
        "cs": "java", "rs": "rust", "golang": "go", "bash": "sh", "zsh": "sh", "shell": "sh"
    ]

    static func tokens(in source: String, range: NSRange, language: String) -> [Token] {
        let key = language.lowercased()
        guard range.length > 0, !key.isEmpty else { return [] }
        let name = aliases[key] ?? key
        let comments = (name == "python" || name == "sh") ? #"#[^\r\n]*"# : #"//[^\r\n]*|/\*[\s\S]*?\*/"#
        let strings = #""(?:\\.|[^"\\\r\n])*"|'(?:\\.|[^'\\\r\n])*'|`(?:\\.|[^`\\])*`"#
        let numbers = #"\b(?:0[xX][0-9A-Fa-f]+|0[bB][01]+|\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)\b"#
        let words = name == "json" ? "true false null" : universal + " " + (languages[name] ?? "")
        let keywords = Set(words.split(whereSeparator: \.isWhitespace)).sorted().joined(separator: "|")
        let pattern = "(?<comment>\(comments))|(?<string>\(strings))|(?<number>\(numbers))|(?<keyword>\\b(?:\(keywords))\\b)"
        guard let lexer = try? NSRegularExpression(pattern: pattern) else { return [] }

        let groups: [(String, TokenKind)] = [
            ("comment", .comment), ("string", .string), ("number", .number), ("keyword", .keyword)
        ]
        let text = source as NSString
        return lexer.matches(in: source, range: range).flatMap { match -> [Token] in
            guard let (_, kind) = groups.first(where: { match.range(withName: $0.0).location != NSNotFound }) else {
                return []
            }
            // Keep each token on one source line so Paragraph Focus can dim it correctly.
            var tokens: [Token] = []
            var position = match.range.location
            while position < NSMaxRange(match.range) {
                var lineEnd = position
                text.getLineStart(nil, end: &lineEnd, contentsEnd: nil, for: NSRange(location: position, length: 0))
                let end = min(lineEnd, NSMaxRange(match.range))
                tokens.append(Token(kind: kind, range: NSRange(location: position, length: end - position)))
                position = end
            }
            return tokens
        }
    }
}
