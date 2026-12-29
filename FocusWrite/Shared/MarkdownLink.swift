import Foundation

enum MarkdownLink {
    case external(URL)
    case note(file: String?, heading: String?)

    init?(_ address: String) {
        if let url = URL(string: address), let scheme = url.scheme?.lowercased() {
            guard ["https", "http", "mailto"].contains(scheme) else { return nil }
            self = .external(url)
            return
        }

        let parts = address.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        guard let first = parts.first, let path = first.removingPercentEncoding else { return nil }
        let heading = parts.count == 2 ? parts[1].removingPercentEncoding : nil
        if path.isEmpty {
            guard let heading, !heading.isEmpty else { return nil }
            self = .note(file: nil, heading: heading)
        } else {
            let file = path.hasPrefix("./") ? String(path.dropFirst(2)) : path
            guard file.lowercased().hasSuffix(".md"), !file.contains("/"), !file.contains("\\") else { return nil }
            self = .note(file: file, heading: heading)
        }
    }

    static func headingLocation(_ fragment: String, in headings: [MarkdownDocument.Heading]) -> Int? {
        let key = fragment.lowercased().precomposedStringWithCanonicalMapping
        var used = Set<String>()
        for heading in headings where !heading.title.isEmpty {
            let title = heading.title.lowercased().precomposedStringWithCanonicalMapping
            if key == title { return heading.location }
            let base = title.compactMap { character -> String? in
                if character.isWhitespace { return "-" }
                return character.isLetter || character.isNumber || character == "-" || character == "_" ? String(character) : nil
            }.joined()
            var slug = base
            var suffix = 1
            while !used.insert(slug).inserted {
                slug = "\(base)-\(suffix)"
                suffix += 1
            }
            if slug == key { return heading.location }
        }
        return nil
    }
}
