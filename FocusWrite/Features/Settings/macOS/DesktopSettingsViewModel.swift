#if os(macOS)
import Foundation
import Observation
import ServiceManagement

/// The settings that only the Mac app has: its icons, opening at login, and the shortcuts that work in every app.
@MainActor
@Observable
final class DesktopSettingsViewModel {
    var hidesDockIcon: Bool {
        didSet {
            defaults.set(hidesDockIcon, forKey: "hidesDockIcon")
            onDockIconChange?()
        }
    }
    var hidesMenuBarIcon: Bool {
        didSet {
            defaults.set(hidesMenuBarIcon, forKey: "hidesMenuBarIcon")
            onMenuBarIconChange?()
        }
    }

    private(set) var loginStatus: SMAppService.Status = .notRegistered
    private(set) var loginError: String?
    private(set) var unavailableShortcuts: Set<DesktopAction> = []
    private var shortcuts: [DesktopAction: DesktopShortcut]

    @ObservationIgnored var onDockIconChange: (() -> Void)?
    @ObservationIgnored var onMenuBarIconChange: (() -> Void)?
    /// Receives the shortcuts that are pressed while a new one is being recorded, instead of running their actions.
    @ObservationIgnored var shortcutInput: ((DesktopShortcut) -> Void)?

    private let defaults: UserDefaults
    private let globalShortcuts = GlobalShortcuts()
    private let loginService = SMAppService.mainApp

    init(defaults: UserDefaults) {
        self.defaults = defaults
        hidesDockIcon = defaults.bool(forKey: "hidesDockIcon")
        hidesMenuBarIcon = defaults.bool(forKey: "hidesMenuBarIcon")
        shortcuts = Dictionary(uniqueKeysWithValues: DesktopAction.allCases.map { action in
            let shortcut = defaults.data(forKey: "globalShortcut.\(action)")
                .flatMap { try? JSONDecoder().decode(DesktopShortcut.self, from: $0) } ?? action.defaultShortcut
            return (action, shortcut)
        })
    }

    // MARK: - Shortcuts

    func startShortcuts(run: @escaping (DesktopAction) -> Void) {
        globalShortcuts.onAction = { [weak self] action in
            guard let self else { return }
            if let shortcutInput { shortcutInput(shortcut(for: action)) } else { run(action) }
        }
        for action in DesktopAction.allCases where !globalShortcuts.register(shortcut(for: action), for: action) {
            unavailableShortcuts.insert(action)
        }
    }

    func stopShortcuts() { globalShortcuts.stop() }

    func shortcut(for action: DesktopAction) -> DesktopShortcut {
        shortcuts[action] ?? action.defaultShortcut
    }

    /// Returns what went wrong, or `nil` if the shortcut works now.
    func setShortcut(_ shortcut: DesktopShortcut, for action: DesktopAction) -> String? {
        if let other = DesktopAction.allCases.first(where: { $0 != action && self.shortcut(for: $0).matches(shortcut) }) {
            return "This shortcut is already assigned to \(other.rawValue)."
        }
        guard globalShortcuts.register(shortcut, for: action) else {
            return "macOS couldn’t register this shortcut. Choose another combination."
        }
        shortcuts[action] = shortcut
        defaults.set(try? JSONEncoder().encode(shortcut), forKey: "globalShortcut.\(action)")
        unavailableShortcuts.remove(action)
        return nil
    }

    // MARK: - Opening at login

    var opensAtLogin: Bool { loginStatus == .enabled || loginStatus == .requiresApproval }

    func setOpensAtLogin(_ enabled: Bool) {
        loginError = nil
        do {
            if enabled { try loginService.register() }
            else { try loginService.unregister() }
        } catch {
            loginError = error.localizedDescription
        }
        loginStatus = loginService.status
    }

    func updateLoginStatus() { loginStatus = loginService.status }

    func openLoginItems() { SMAppService.openSystemSettingsLoginItems() }
}
#endif
