import Cocoa

class AppDelegate: NSObject, NSApplicationDelegate {
    static weak var shared: AppDelegate?

    let statusBar = StatusBarController()
    let keyboardMonitor = KeyboardMonitor()

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        stripQuarantine()
        NSApp.setActivationPolicy(.accessory)
        SnippetManager.shared.onProblem = { [weak self] problem in
            // Nicht mitten im Laden oder Speichern blockieren
            DispatchQueue.main.async { self?.showStoreProblem(problem) }
        }
        statusBar.setup()
        LoginItemManager.askOnce()  // vor der Tastatur, sonst überlagern sich zwei Dialoge
        keyboardMonitor.start()
        Updater.checkOnLaunch()
    }

    private func showStoreProblem(_ problem: StoreProblem) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = problem.errorDescription ?? "Problem mit den Textbausteinen"
        alert.informativeText = [
            problem.recoverySuggestion,
            "Eine Sicherungskopie vom letzten Programmstart liegt, falls vorhanden, unter:\n"
                + SnippetManager.shared.backupDirectory.path,
        ].compactMap { $0 }.joined(separator: "\n\n")
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Im Finder zeigen")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertSecondButtonReturn {
            NSWorkspace.shared.activateFileViewerSelecting([problem.url])
        }
    }

    // TCC persistiert Input-Monitoring-Grants nicht für quarantined Apps.
    // Sparkle hat das früher automatisch bereinigt; ohne Sparkle muss die App es selbst tun.
    private func stripQuarantine() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
        task.arguments = ["-dr", "com.apple.quarantine", Bundle.main.bundlePath]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try? task.run()
        task.waitUntilExit()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        keyboardMonitor.stop()
    }
}
