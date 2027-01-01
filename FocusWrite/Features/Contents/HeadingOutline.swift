import Foundation
import Observation

@MainActor
@Observable
final class HeadingOutline {
    private(set) var headings: [MarkdownDocument.Heading] = []
    private(set) var collapsed = Set<Int>()
    private(set) var branches = Set<Int>()
    @ObservationIgnored private var source: String?
    @ObservationIgnored var jumpToHeading: ((Int) -> Void)?

    func update(_ headings: [MarkdownDocument.Heading], source: String) {
        let titled = headings.filter { !$0.title.isEmpty }
        let branches = Set(zip(titled, titled.dropFirst()).compactMap { heading, next -> Int? in
            next.level > heading.level && NSLocationInRange(next.id, heading.section) ? heading.id : nil
        })
        let surviving: Set<Int>
        if let previous = self.source, previous != source, !collapsed.isEmpty {
            let change = MarkdownDocument.SourceChange(from: previous, to: source)
            let idsByLocation = Dictionary(uniqueKeysWithValues: titled.map { ($0.location, $0.id) })
            surviving = Set(self.headings.filter { collapsed.contains($0.id) }.compactMap { heading in
                change.remap(heading.location).flatMap { idsByLocation[$0] } ?? change.remap(heading.id)
            })
        } else {
            surviving = collapsed
        }
        self.source = source
        let retained = surviving.intersection(branches)
        if collapsed != retained { collapsed = retained }
        if self.headings != titled { self.headings = titled }
        if self.branches != branches { self.branches = branches }
    }

    func toggleBranch(_ id: Int) {
        guard branches.contains(id) else { return }
        if !collapsed.insert(id).inserted { collapsed.remove(id) }
    }

    var visibleHeadings: [MarkdownDocument.Heading] {
        var hiddenUntil = 0
        return headings.filter { heading in
            guard heading.id >= hiddenUntil else { return false }
            if collapsed.contains(heading.id) { hiddenUntil = NSMaxRange(heading.section) }
            return true
        }
    }
}
