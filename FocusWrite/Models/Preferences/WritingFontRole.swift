import Foundation

enum WritingFontRole: String, CaseIterable, Identifiable {
    case body = "Body"
    case heading = "Headings"
    case code = "Code Blocks"

    var id: Self { self }
    var minimumSize: Double { self == .heading ? 12 : 11 }

    func validatedSize(_ size: Double?) -> Double? {
        guard let size, size.isFinite else { return nil }
        return max(minimumSize, size)
    }

    func defaultSize(bodySize: Double = 16) -> Double {
        self == .heading ? (bodySize * 1.5).rounded() : bodySize
    }

    var pickerTitle: String {
        switch self {
        case .body: "Body Font"
        case .heading: "Heading Font"
        case .code: "Code Block Font"
        }
    }
}
