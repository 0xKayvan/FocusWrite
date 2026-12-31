import Foundation

extension Bundle {
    /// The app’s own bundle, also when running inside one of its extensions.
    static let app: Bundle = {
        guard main.bundleURL.pathExtension == "appex" else { return main }
        // FocusWrite.app/Contents/PlugIns/Extension.appex
        let url = main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return Bundle(url: url) ?? main
    }()
}
