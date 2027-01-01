import Foundation

extension NSRange {
    /// The note may have become shorter since the range was saved.
    func clamped(toLength length: Int) -> NSRange {
        let start = Swift.min(location, length)
        return NSRange(location: start, length: Swift.min(self.length, length - start))
    }
}
