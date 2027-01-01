import Foundation
import Observation

/// Chooses the font family, weight and size for one kind of text.
@MainActor
@Observable
final class FontPickerViewModel {
    let role: WritingFontRole
    private let preferences: EditorPreferences
    private let allFamilies = EditorPreferences.availableFontFamilies

    var search = ""

    init(preferences: EditorPreferences, role: WritingFontRole) {
        self.preferences = preferences
        self.role = role
    }

    var families: [String] {
        allFamilies.filter { search.isEmpty || $0.localizedCaseInsensitiveContains(search) }
    }

    var family: String {
        get { preferences.family(for: role) }
        set { preferences.setFamily(newValue, for: role) }
    }

    var weights: [EditorFontWeight] { EditorFontWeight.choices(for: family) }

    /// The chosen weight, or `nil` for the default one. A saved weight that the font doesn’t have counts as the default.
    var weightID: String? {
        get {
            let id = preferences.weightID(for: role)
            return weights.contains { $0.id == id } ? id : nil
        }
        set { preferences.setWeightID(newValue, for: role) }
    }

    var size: Double { preferences.size(for: role) }
    var canDecreaseSize: Bool { size > role.minimumSize }

    func changeSize(by amount: Double) {
        preferences.setSize(size + amount, for: role)
    }
}
