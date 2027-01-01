import Foundation

enum WritingDirection: String, CaseIterable, Identifiable {
    case automatic = "Automatic"
    case leftToRight = "Left to Right"
    case rightToLeft = "Right to Left"

    var id: Self { self }
}
