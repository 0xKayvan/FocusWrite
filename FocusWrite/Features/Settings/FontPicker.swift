import SwiftUI

struct FontPicker: View {
    @Bindable var preferences: EditorPreferences
    var role: WritingFontRole = .body
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @FocusState private var searchFocused: Bool

    private let families = EditorPreferences.availableFontFamilies

    var body: some View {
        let selectedFamily = preferences.family(for: role)
        let weights = EditorFontWeight.choices(for: selectedFamily)
        let weightID = preferences.weightID(for: role)
        let selectedPreview = weights.first { $0.id == weightID }.map { EditorFonts.resize($0.font, to: 14) }
        let size = preferences.size(for: role)
        VStack(alignment: .leading, spacing: 12) {
            Text(role.pickerTitle)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            TextField("Search fonts", text: $search)
                .textFieldStyle(.roundedBorder)
                .focused($searchFocused)

            ScrollViewReader { proxy in
                List(families.filter { search.isEmpty || $0.localizedCaseInsensitiveContains(search) }, id: \.self) { family in
                    let isSelected = selectedFamily == family
                    let preview = (isSelected ? selectedPreview : nil) ?? EditorPreferences.font(for: family, size: 14)
                    Button {
                        preferences.setFamily(family, for: role)
                    } label: {
                        HStack {
                            Text(family)
                                .font(Font(preview))
                                .lineLimit(1)
                            Spacer()
                            if isSelected {
                                Lucide.image("check")
                                    .foregroundStyle(preferences.theme.palette.accent)
                                    .accessibilityHidden(true)
                            }
                        }
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .id(family)
                }
                #if os(macOS)
                .listStyle(.bordered)
                #else
                .listStyle(.plain)
                #endif
                .onAppear { proxy.scrollTo(selectedFamily, anchor: .center) }
            }

            if weights.count > 1 {
                Picker("Weight", selection: Binding(
                    get: {
                        let id = preferences.weightID(for: role)
                        return weights.contains { $0.id == id } ? id : nil
                    },
                    set: { preferences.setWeightID($0, for: role) }
                )) {
                    Text("Default").tag(nil as String?)
                    ForEach(weights) { weight in
                        Text(weight.title).tag(Optional(weight.id))
                    }
                }
                .pickerStyle(.menu)
            }

            HStack {
                Stepper(onIncrement: {
                    preferences.setSize(preferences.size(for: role) + 1, for: role)
                }, onDecrement: size > role.minimumSize ? {
                    preferences.setSize(preferences.size(for: role) - 1, for: role)
                } : nil) {
                    Text("Size \(size, format: .number.precision(.fractionLength(0...2))) pt")
                        .monospacedDigit()
                }
                .fixedSize()

                Spacer()

                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .foregroundStyle(preferences.theme.palette.ink)
        .tint(preferences.theme.palette.accent)
        .preferredColorScheme(preferences.theme.colorScheme)
        #if os(macOS)
        .frame(width: 380, height: 460)
        .onAppear { searchFocused = true }
        #endif
    }
}
