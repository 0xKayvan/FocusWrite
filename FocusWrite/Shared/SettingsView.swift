import SwiftUI

private enum SettingsSection: String, CaseIterable, Identifiable {
    case theme = "Theme"
    case fonts = "Fonts"
    case writing = "Writing"
    case focus = "Focus"
    #if os(macOS)
    case general = "General"
    #endif
    case shortcuts = "Shortcuts"
    case about = "About"

    var id: Self { self }

    var icon: String {
        switch self {
        case .theme: "palette"
        case .fonts: "type"
        case .writing: "text-align-start"
        case .focus: "focus"
        #if os(macOS)
        case .general: "settings"
        #endif
        case .shortcuts: "keyboard"
        case .about: "info"
        }
    }
}

struct SettingsView: View {
    let preferences: EditorPreferences
    #if os(macOS)
    let desktop: DesktopController
    #endif
    @State private var selection = SettingsSection.theme
    #if os(iOS)
    @Environment(\.dismiss) private var dismiss
    #endif

    private var palette: EditorPalette { preferences.theme.palette }

    var body: some View {
        navigation
            .foregroundStyle(palette.ink)
            .background(palette.paper.ignoresSafeArea())
            .tint(palette.accent)
            .preferredColorScheme(preferences.theme.colorScheme)
    }

    @ViewBuilder private var navigation: some View {
        #if os(macOS)
        splitView
            .frame(width: 620, height: 380)
        #else
        GeometryReader { geometry in
            NavigationStack {
                Group {
                    if geometry.size.width < 500 {
                        List(SettingsSection.allCases) { section in
                            NavigationLink {
                                page(for: section, showsTitle: false)
                                    .navigationTitle(section.rawValue)
                                    .navigationBarTitleDisplayMode(.inline)
                                    .toolbar { doneButton }
                                    .onAppear { selection = section }
                            } label: {
                                sectionLabel(section, selected: false)
                            }
                            .listRowBackground(palette.sidebar)
                        }
                        .listStyle(.insetGrouped)
                        .scrollContentBackground(.hidden)
                    } else {
                        splitView
                    }
                }
                .background(palette.paper)
                .navigationTitle("Settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { doneButton }
            }
        }
        #endif
    }

    #if os(iOS)
    private var doneButton: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button("Done") { dismiss() }
        }
    }
    #endif

    private var splitView: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(SettingsSection.allCases) { section in
                        let isSelected = selection == section
                        Button {
                            selection = section
                        } label: {
                            sectionLabel(section, selected: isSelected)
                                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                                .padding(.horizontal, 10)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(SurfaceButtonStyle(palette: palette, isActive: isSelected))
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(10)
            }
            .frame(width: 154)
            .background(palette.sidebar)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Settings sections")

            Rectangle().fill(palette.rule).frame(width: 1)
            page(for: selection, showsTitle: true)
                .id(selection)
        }
    }

    private func sectionLabel(_ section: SettingsSection, selected: Bool) -> some View {
        Label {
            Text(section.rawValue)
                .fontWeight(selected ? .semibold : .regular)
        } icon: {
            Lucide.image(section.icon)
                .foregroundStyle(selected ? palette.accent : palette.secondary)
        }
    }

    private func page(for section: SettingsSection, showsTitle: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if showsTitle {
                    Text(section.rawValue)
                        .font(.title2.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                }
                switch section {
                case .theme: ThemeSettingsView(preferences: preferences)
                case .fonts: FontSettingsView(preferences: preferences)
                case .writing: WritingSettingsView(preferences: preferences)
                case .focus: FocusSettingsView(preferences: preferences)
                #if os(macOS)
                case .general: DesktopGeneralSettingsView(desktop: desktop)
                #endif
                case .shortcuts:
                    #if os(macOS)
                    ShortcutSettingsView(palette: palette, desktop: desktop)
                    #else
                    ShortcutSettingsView(palette: palette)
                    #endif
                case .about: AboutSettingsView(palette: palette)
                }
            }
            .padding(24)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.paper)
    }
}

private struct AboutSettingsView: View {
    let palette: EditorPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("FocusWrite")
                .font(.title.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                Text("Version \(version)")
                    .foregroundStyle(palette.secondary)
            }

            if let repository = URL(string: "https://github.com/0xKayvan/FocusWrite") {
                Link(destination: repository) {
                    Lucide.label("github.com/0xKayvan/FocusWrite", "external-link")
                        .foregroundStyle(palette.accent)
                }
                .accessibilityHint("Opens the FocusWrite repository on GitHub")
            }
        }
    }
}

private struct ThemeSettingsView: View {
    let preferences: EditorPreferences

    private var palette: EditorPalette { preferences.theme.palette }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 106), spacing: 10)], spacing: 10) {
            ForEach(EditorTheme.allCases) { theme in
                themeChoice(theme)
            }
        }
    }

    private func themeChoice(_ theme: EditorTheme) -> some View {
        let sample = theme.palette
        let isSelected = preferences.theme == theme
        return Button {
            preferences.theme = theme
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 0) {
                    palettePreview(EditorPalette(light: sample.light), sidebar: EditorPalette(light: theme.browserPalette.light))
                    if let dark = sample.dark {
                        let darkSample = EditorPalette(light: dark)
                        palettePreview(darkSample, sidebar: darkSample)
                    }
                }
                .frame(height: 47)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay {
                    RoundedRectangle(cornerRadius: 4).strokeBorder(sample.rule)
                }
                .accessibilityHidden(true)

                HStack(spacing: 4) {
                    Text(theme.rawValue)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if isSelected {
                        Lucide.image("check")
                            .foregroundStyle(palette.accent)
                            .accessibilityHidden(true)
                    }
                }
                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
            }
            .padding(6)
            .background(palette.sidebar, in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(isSelected ? palette.accent : palette.rule, lineWidth: isSelected ? 1.5 : 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func palettePreview(_ sample: EditorPalette, sidebar: EditorPalette) -> some View {
        HStack(spacing: 0) {
            sidebar.sidebar
                .frame(width: 18)
                .overlay(alignment: .top) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(sidebar.selected)
                        .frame(height: 7)
                        .padding(.horizontal, 3)
                        .padding(.top, 8)
                }
            VStack(alignment: .leading, spacing: 4) {
                Capsule().fill(sample.accent).frame(maxWidth: 23).frame(height: 3)
                Capsule().fill(sample.ink).frame(height: 2)
                Capsule().fill(sample.secondary).frame(maxWidth: 34).frame(height: 2)
            }
            .padding(.horizontal, 7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(sample.paper)
        }
    }
}

private struct FontSettingsView: View {
    let preferences: EditorPreferences
    @State private var fontRole: WritingFontRole?

    private var palette: EditorPalette { preferences.theme.palette }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(WritingFontRole.allCases) { role in
                LabeledContent(role.rawValue) {
                    Button {
                        fontRole = role
                    } label: {
                        HStack(spacing: 5) {
                            Text(preferences.family(for: role))
                                .lineLimit(1)
                            Text("\(preferences.size(for: role), format: .number.precision(.fractionLength(0...2))) pt")
                                .monospacedDigit()
                                .foregroundStyle(palette.secondary)
                                .fixedSize()
                        }
                    }
                }
                if role != .code { Divider().overlay(palette.rule) }
            }
        }
        .sheet(item: $fontRole) { role in
            FontPicker(preferences: preferences, role: role)
        }
    }
}

private struct WritingSettingsView: View {
    @Bindable var preferences: EditorPreferences

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Width").accessibilityHidden(true)
            Picker("Width", selection: $preferences.width) {
                ForEach(WritingWidth.allCases) { width in
                    Text(width.rawValue).tag(width)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)

            Divider().padding(.vertical, 4)

            Picker("Text Direction", selection: $preferences.writingDirection) {
                ForEach(WritingDirection.allCases) { direction in
                    Text(direction.rawValue).tag(direction)
                }
            }

            Divider().padding(.vertical, 4)

            Picker("Daily Note Title", selection: $preferences.dailyNoteDateFormat) {
                ForEach(DailyNoteDateFormat.allCases) { format in
                    Text(format.example()).tag(format)
                }
            }
        }
    }
}

private struct FocusSettingsView: View {
    @Bindable var preferences: EditorPreferences

    private var palette: EditorPalette { preferences.theme.palette }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Paragraph Focus", isOn: $preferences.dimsParagraphs)
            Divider().overlay(palette.rule)
            Toggle("Typewriter Mode", isOn: $preferences.typewriterMode)
            Divider().overlay(palette.rule)
            #if os(macOS)
            Toggle("Show Sidebars", isOn: $preferences.showsSidebar)
            Toggle("Show Library Beside Notes", isOn: $preferences.showsLibrarySidebar)
            #else
            Toggle("Show Sidebars on Wide Screens", isOn: $preferences.showsSidebar)
            Toggle("Show Library Beside Notes", isOn: $preferences.showsLibrarySidebar)
            #endif
        }
    }
}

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
        .background(preferences.theme.palette.paper)
        .preferredColorScheme(preferences.theme.colorScheme)
        #if os(macOS)
        .frame(width: 380, height: 460)
        .onAppear { searchFocused = true }
        #endif
    }
}
