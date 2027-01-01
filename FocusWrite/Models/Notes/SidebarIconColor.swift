import Foundation

enum SidebarIconColor: String, CaseIterable, Identifiable {
    case red, orange, yellow, green, teal, blue, purple, pink

    var id: Self { self }
    var title: String { rawValue.capitalized }

    /// New tags take colors in this order, which keeps similar hues apart.
    static let assignmentOrder: [Self] = [.blue, .orange, .green, .purple, .pink, .teal, .yellow, .red]
}
