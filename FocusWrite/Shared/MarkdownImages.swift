import Foundation
import ImageIO
import UniformTypeIdentifiers

@MainActor
final class MarkdownImages {
    enum State {
        case loading
        case image(CGImage)
        case unavailable
    }

    var directory: URL?
    var loadsRemoteImages = true
    var onChange: (() -> Void)?

    private var images: [URL: State] = [:]

    func preview(for destination: String) -> State {
        guard let url = url(for: destination) else { return .unavailable }
        if let state = images[url] { return state }
        images[url] = .loading

        Task { [weak self] in
            let image = await Self.load(url)
            guard let self else { return }
            self.images[url] = image.map(State.image) ?? .unavailable
            self.onChange?()
        }
        return .loading
    }

    func savePNG(_ data: Data) throws -> String {
        try save(data, extension: "png")
    }

    func saveImage(_ data: Data) throws -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0,
              let type = CGImageSourceGetType(source),
              let extensionName = UTType(type as String)?.preferredFilenameExtension else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return try save(data, extension: extensionName)
    }

    func importImage(from url: URL) throws -> String {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        return try saveImage(Data(contentsOf: url, options: .mappedIfSafe))
    }

    private func save(_ data: Data, extension extensionName: String) throws -> String {
        guard let directory else { throw CocoaError(.fileNoSuchFile) }
        let attachments = directory.appending(path: "Attachments", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: true)
        let filename = UUID().uuidString + "." + extensionName
        try data.write(to: attachments.appending(path: filename), options: .atomic)
        return "![Image](Attachments/\(filename))"
    }

    private func url(for destination: String) -> URL? {
        let path = destination.removingPercentEncoding ?? destination
        if let url = URL(string: destination), let scheme = url.scheme?.lowercased() {
            switch scheme {
            case "https", "http": return url.host == nil || !loadsRemoteImages ? nil : url
            case "file": return url
            default: return nil
            }
        }
        if path.hasPrefix("/") { return URL(fileURLWithPath: path) }
        return directory?.appending(path: path).standardizedFileURL
    }

    nonisolated private static func load(_ url: URL) async -> CGImage? {
        if url.isFileURL { return thumbnail(at: url) }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForResource = 25
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }

        guard let (file, response) = try? await session.download(from: url),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else { return nil }

        defer { try? FileManager.default.removeItem(at: file) }
        return thumbnail(at: file)
    }

    nonisolated private static func thumbnail(at url: URL) -> CGImage? {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
              values.isRegularFile == true, let size = values.fileSize, size > 0, size <= 30_000_000,
              let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1600
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
