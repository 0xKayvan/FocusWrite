import Foundation

enum MarkdownResources {
    static func url(_ name: String, extension fileExtension: String) -> URL? {
        Bundle.app.url(forResource: name, withExtension: fileExtension) ??
            Bundle.app.url(forResource: name, withExtension: fileExtension, subdirectory: "MarkdownResources")
    }
}
