import Foundation

/// Text read from a file outside the library, with what’s needed to write it back in the same form.
struct TextFile {
    private static let byteOrderMarks: [(bytes: [UInt8], encoding: String.Encoding)] = [
        ([0xEF, 0xBB, 0xBF], .utf8), ([0xFF, 0xFE], .utf16LittleEndian), ([0xFE, 0xFF], .utf16BigEndian)
    ]

    let text: String
    private let encoding: String.Encoding
    private let byteOrderMark: [UInt8]
    private let usesCRLF: Bool

    init(data: Data) throws {
        let mark = Self.byteOrderMarks.first { data.starts(with: $0.bytes) }
        let content = data.dropFirst(mark?.bytes.count ?? 0)
        let encoding = mark?.encoding ?? (String(data: content, encoding: .utf8) == nil ? Self.legacyEncoding(of: data) : .utf8)
        guard let encoding, let decoded = String(data: content, encoding: encoding), !decoded.utf16.contains(0),
              decoded.data(using: encoding) == Data(content) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        self.encoding = encoding
        byteOrderMark = mark?.bytes ?? []

        // The editor writes LF, so convert only files that can be restored exactly.
        let unified = decoded.replacingOccurrences(of: "\r\n", with: "\n")
        usesCRLF = unified != decoded && unified.replacingOccurrences(of: "\n", with: "\r\n") == decoded
        text = usesCRLF ? unified : decoded
    }

    /// Falls back to UTF-8 if the original encoding can’t represent the text.
    func data(for text: String) -> Data {
        let text = usesCRLF
            ? text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: "\r\n")
            : text
        guard let data = text.data(using: encoding) else { return Data(text.utf8) }
        return Data(byteOrderMark) + data
    }

    private static func legacyEncoding(of data: Data) -> String.Encoding? {
        let encoding = NSString.stringEncoding(for: data, encodingOptions: [.allowLossyKey: false],
                                               convertedString: nil, usedLossyConversion: nil)
        return encoding == 0 ? nil : String.Encoding(rawValue: encoding)
    }
}
