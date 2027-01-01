import SwiftUI

struct FontPicker: View {
    let preferences: EditorPreferences

    @State private var model: FontPickerViewModel
    @FocusState private var searchFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(preferences: EditorPreferences, role: WritingFontRole = .body) {
        self.preferences = preferences
        _model = State(initialValue: FontPickerViewModel(preferences: preferences, role: role))
    }

    var body: some View {
        let selectedFamily = model.family
        let weights = model.weights
        let weightID = model.weightID
        let selectedPreview = weights.first { $0.id == weightID }.map { EditorFonts.resize($0.font, to: 14) }
        let size = model.size
        VStack(alignment: .leading, spacing: 12) {
            Text(model.role.pickerTitle)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            TextField("Search fonts", text: $model.search)
                .textFieldStyle(.roundedBorder)
                .focused($searchFocused)

            ScrollViewReader { proxy in
                List(model.families, id: \.self) { family in
                    let isSelected = selectedFamily == family
                    let preview = (isSelected ? selectedPreview : nil) ?? EditorPreferences.font(for: family, size: 14)
                    Button {
                        model.family = family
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
                Picker("Weight", selection: $model.weightID) {
                    Text("Default").tag(nil as String?)
                    ForEach(weights) { weight in
                        Text(weight.title).tag(Optional(weight.id))
                    }
                }
                .pickerStyle(.menu)
            }

            HStack {
                Stepper(onIncrement: { model.changeSize(by: 1) },
                        onDecrement: model.canDecreaseSize ? { model.changeSize(by: -1) } : nil) {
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
