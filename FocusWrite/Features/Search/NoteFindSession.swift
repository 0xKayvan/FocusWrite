import Foundation
import Observation

@MainActor
@Observable
final class NoteFindSession {
    private(set) var isPresented = false
    private(set) var focusRequest = UUID()
    var query = ""
    private(set) var matches: [NSRange] = []
    private(set) var index = 0
    @ObservationIgnored var returnFocus: (() -> Void)?

    var match: NSRange? { isPresented && matches.indices.contains(index) ? matches[index] : nil }

    func open(query: String? = nil) {
        if let query { self.query = query }
        isPresented = true
        focusRequest = UUID()
    }

    func update(source: String, reset: Bool = false) {
        let previous = reset ? nil : match?.location
        let text = source as NSString
        var found: [NSRange] = []
        var start = 0
        while !query.isEmpty, start < text.length {
            let range = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive],
                                   range: NSRange(location: start, length: text.length - start))
            guard range.location != NSNotFound, range.length > 0 else { break }
            found.append(range)
            start = NSMaxRange(range)
        }
        matches = found
        index = previous.flatMap { location in found.firstIndex { $0.location >= location } } ?? 0
    }

    func advance(forward: Bool) {
        guard !matches.isEmpty else { return }
        index = (index + (forward ? 1 : matches.count - 1)) % matches.count
    }

    func close(restoreFocus: Bool = true) {
        isPresented = false
        guard restoreFocus else { return }
        let request = focusRequest
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isPresented, self.focusRequest == request else { return }
            self.returnFocus?()
        }
    }
}
