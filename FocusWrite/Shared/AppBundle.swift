import Foundation

extension Bundle {
    private final class Token {}

    /// The app’s own bundle, also when running inside one of its extensions. In tests, it’s the test bundle.
    static let app: Bundle = {
        let bundle = Bundle(for: Token.self)
        guard bundle.bundleURL.pathExtension == "appex" else { return bundle }
        // FocusWrite.app/Contents/PlugIns/Extension.appex
        let url = bundle.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return Bundle(url: url) ?? bundle
    }()
}
