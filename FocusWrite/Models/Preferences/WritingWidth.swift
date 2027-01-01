import Foundation

enum WritingWidth: String, CaseIterable, Identifiable {
    case narrow = "Narrow"
    case medium = "Medium"
    case wide = "Wide"

    var id: Self { self }

    var points: CGFloat {
        switch self {
        case .narrow: 440
        case .medium: 620
        case .wide: 880
        }
    }

    var columnFraction: CGFloat {
        switch self {
        case .narrow: 0.78
        case .medium: 0.90
        case .wide: 1
        }
    }
}
