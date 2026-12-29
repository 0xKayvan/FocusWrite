import Foundation
import JavaScriptCore
import Synchronization

enum MarkdownResources {
    static func url(_ name: String, extension fileExtension: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: fileExtension) ??
            Bundle.main.url(forResource: name, withExtension: fileExtension, subdirectory: "MarkdownResources")
    }
}

struct MarkdownMetadata {
    struct Field {
        let name: String
        let value: String
    }

    let source: NSRange
    let fields: [Field]

    var title: String? {
        fields.first { $0.name == "title" }.map(\.value).flatMap { $0.isEmpty ? nil : $0 }
    }

    private struct Parser {
        let context: JSContext

        init?() {
            guard let url = MarkdownResources.url("js-yaml.min", extension: "js"),
                  let script = try? String(contentsOf: url, encoding: .utf8), let context = JSContext() else { return nil }
            context.evaluateScript(script)
            context.evaluateScript("""
                function focusWriteMetadata(source) {
                    try {
                        const metadata = jsyaml.load(source, { maxAliases: 0, maxDepth: 12 });
                        if (!metadata || Array.isArray(metadata) || typeof metadata !== 'object') return null;
                        function display(value) {
                            if (Array.isArray(value)) return value.map(display).join(', ');
                            if (value && typeof value === 'object') return JSON.stringify(value);
                            return String(value ?? '');
                        }
                        return Object.entries(metadata).map(([name, value]) => [name, display(value)]);
                    } catch { return null; }
                }
                """)
            self.context = context
        }

        func fields(in source: String) -> [Field]? {
            let rows = context.objectForKeyedSubscript("focusWriteMetadata")?.call(withArguments: [source])?.toArray() as? [[String]]
            return rows?.compactMap { $0.count == 2 ? Field(name: $0[0], value: $0[1]) : nil }
        }
    }

    private struct Cache {
        var parser: Parser?
        var content: String?
        var fields: [Field]?
    }

    private static let cache = Mutex(Cache())

    static func read(from source: String) -> Self? {
        guard source.hasPrefix("---") || source.hasPrefix("\u{FEFF}---") else { return nil }
        let text = source as NSString
        var firstEnd = 0
        var firstContentEnd = 0
        text.getLineStart(nil, end: &firstEnd, contentsEnd: &firstContentEnd, for: NSRange(location: 0, length: 0))
        let opening = text.substring(to: firstContentEnd).trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\u{FEFF}")))
        guard opening == "---" else { return nil }
        var location = firstEnd
        while location < min(text.length, 32_768) {
            var end = location
            var contentEnd = location
            text.getLineStart(nil, end: &end, contentsEnd: &contentEnd, for: NSRange(location: location, length: 0))
            let line = text.substring(with: NSRange(location: location, length: contentEnd - location))
            let marker = line.trimmingCharacters(in: .whitespaces)
            if (marker == "---" || marker == "...") && line.hasPrefix(marker) {
                let raw = text.substring(with: NSRange(location: firstEnd, length: location - firstEnd))
                let fields = cache.withLock { cache in
                    if raw != cache.content {
                        if cache.parser == nil { cache.parser = Parser() }
                        cache.content = raw
                        cache.fields = cache.parser?.fields(in: raw)
                    }
                    return cache.fields
                }
                guard let fields, !fields.isEmpty else { return nil }
                return Self(source: NSRange(location: 0, length: end), fields: fields)
            }
            location = end
        }
        return nil
    }
}
