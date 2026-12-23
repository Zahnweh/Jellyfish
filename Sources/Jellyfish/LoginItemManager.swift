import Cocoa
import ServiceManagement

class LoginItemManager {
    private static let askedKey = "loginItemAsked"

    /// Fragt einmalig nach dem Autostart. Danach ändert ihn nur noch der Nutzer selbst.
    static func askOnce(defaults: UserDefaults = .standard,
                        status: SMAppService.Status = SMAppService.mainApp.status,
                        ask: () -> Bool = showQuestion,
                        enable: () -> Void = LoginItemManager.enable) {
        guard !defaults.bool(forKey: askedKey) else { return }
        // Schon eingeschaltet oder in den Systemeinstellungen abgeschaltet: Die Wahl steht fest.
        if status != .enabled, status != .requiresApproval, ask() { enable() }
        defaults.set(true, forKey: askedKey)
    }

    private static func showQuestion() -> Bool {
        let alert = NSAlert()
        alert.messageText = "Jellyfish beim Login starten?"
        alert.informativeText = "Jellyfish läuft dann immer im Hintergrund mit. "
            + "Du kannst das jederzeit in den Einstellungen ändern."
        alert.addButton(withTitle: "Beim Login starten")
        alert.addButton(withTitle: "Nicht starten")
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }

    static func enable() {
        if #available(macOS 13.0, *) {
            try? SMAppService.mainApp.register()
        }
    }

    static func disable() {
        if #available(macOS 13.0, *) {
            try? SMAppService.mainApp.unregister()
        }
    }

    static var isEnabled: Bool {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return false
    }
}
