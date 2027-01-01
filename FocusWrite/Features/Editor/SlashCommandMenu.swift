import Foundation
import Observation

@MainActor
@Observable
final class SlashCommandMenu {
    struct Query: Equatable {
        let range: NSRange
        let text: String
    }

    private(set) var query: Query?
    private(set) var anchor: CGRect = .zero
    private(set) var selectedIndex = 0

    @ObservationIgnored var perform: ((SlashCommand, NSRange) -> Void)?
    @ObservationIgnored private var dismissedLocation: Int?

    static func query(in source: String, at selection: NSRange) -> Query? {
        let text = source as NSString
        guard selection.length == 0, selection.location > 0, selection.location <= text.length else { return nil }

        var lineStart = 0
        var lineEnd = 0
        text.getLineStart(&lineStart, end: nil, contentsEnd: &lineEnd, for: selection)
        guard selection.location == lineEnd else { return nil }
        let line = text.substring(with: NSRange(location: lineStart, length: selection.location - lineStart))
        let indent = line.prefix { $0 == " " || $0 == "\t" }.utf16.count
        let command = line.dropFirst(indent)
        guard command.first == "/" else { return nil }
        let filter = command.dropFirst()
        guard filter.count <= 30, filter.allSatisfy({ $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" }) else {
            return nil
        }
        let start = lineStart + indent
        return Query(range: NSRange(location: start, length: selection.location - start), text: String(filter))
    }

    var matches: [SlashCommand] {
        let terms = query?.text.split(whereSeparator: \.isWhitespace) ?? []
        return SlashCommand.allCases.filter { command in
            (command != .metadata || query?.range.location == 0) &&
                terms.allSatisfy { command.rawValue.localizedCaseInsensitiveContains(String($0)) }
        }
    }

    func update(_ next: Query?, at rectangle: CGRect) {
        guard let next else {
            if query != nil { query = nil }
            dismissedLocation = nil
            return
        }
        guard next.range.location != dismissedLocation else { return }
        if query != next {
            query = next
            selectedIndex = 0
        }
        reposition(to: rectangle)
    }

    func reposition(to rectangle: CGRect) {
        guard query != nil, rectangle != anchor, rectangle.height > 0 else { return }
        anchor = rectangle
    }

    func moveSelection(by offset: Int) {
        guard !matches.isEmpty else { return }
        selectedIndex = max(0, min(matches.count - 1, selectedIndex + offset))
    }

    @discardableResult
    func chooseSelected() -> Bool {
        guard matches.indices.contains(selectedIndex) else { return false }
        return choose(matches[selectedIndex])
    }

    @discardableResult
    func choose(_ command: SlashCommand) -> Bool {
        guard let range = query?.range, let perform else { return false }
        dismiss()
        perform(command, range)
        return true
    }

    func dismiss() {
        dismissedLocation = query?.range.location
        query = nil
    }
}
