import Foundation

@MainActor
final class MarkdownDiagrams {
    private struct Request: Hashable {
        let source: String
        let dark: Bool
    }

    var onChange: (() -> Void)?
    private var previews: [Request: MarkdownImages.State] = [:]

    func retainPreviews(for sources: Set<String>) {
        previews = previews.filter { sources.contains($0.key.source) }
    }

    func preview(for source: String, dark: Bool) -> MarkdownImages.State {
        guard !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, source.utf8.count <= 32_768 else { return .unavailable }
        let request = Request(source: source, dark: dark)
        if let preview = previews[request] { return preview }
        previews[request] = .loading

        Task { [weak self] in
            guard case .loading? = self?.previews[request] else { return }
            let image = await MermaidRenderer.shared.render(source, dark: dark)
            guard let self, case .loading? = self.previews[request] else { return }
            self.previews[request] = image.map(MarkdownImages.State.image) ?? .unavailable
            self.onChange?()
        }
        return .loading
    }
}
