import Foundation

enum EditorLayout {
    static func horizontalInset(viewport: CGFloat, writingWidth: WritingWidth) -> CGFloat {
        let margin: CGFloat = viewport < 440 ? 32 : 40
        let available = (viewport - 2 * margin) * writingWidth.columnFraction
        let column = max(1, min(writingWidth.points, available))
        return floor((viewport - column) / 2)
    }

    static func verticalInset(viewport: CGFloat, lineHeight: CGFloat, typewriterMode: Bool) -> CGFloat {
        typewriterMode ? max(0, floor((viewport - lineHeight) / 2)) : 42
    }
}
