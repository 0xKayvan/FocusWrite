enum SettingsSection: String, CaseIterable, Identifiable {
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
