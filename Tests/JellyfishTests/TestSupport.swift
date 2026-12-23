import Cocoa
import Testing
@testable import Jellyfish

/// Klammer um alle Tests: nacheinander und auf dem Main Thread, weil
/// SnippetManager und AppKit beides voraussetzen.
@Suite(.serialized) @MainActor struct JellyfishTests {}

/// Einstellungen nur im Arbeitsspeicher, damit keine Dateien in ~/Library/Preferences liegen bleiben.
final class InMemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]
    override func object(forKey key: String) -> Any? { values[key] }
    override func string(forKey key: String) -> String? { values[key] as? String }
    override func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func set(_ value: Bool, forKey key: String) { values[key] = value }
    override func removeObject(forKey key: String) { values[key] = nil }
}

/// Eigene Ordner und Einstellungen je Test. Echte Bausteine werden nie berührt.
@MainActor final class TestEnvironment {
    let root: URL
    let personal: URL
    let team: URL
    let defaults: UserDefaults = InMemoryDefaults()

    init(teamConfigured: Bool = false) throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("jellyfish-tests-\(UUID().uuidString)")
        personal = root.appendingPathComponent("personal")
        team = root.appendingPathComponent("team")
        for dir in [personal, team] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        if teamConfigured { defaults.set(team.path, forKey: "teamFolderPath") }
    }

    func cleanUp() {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: team.path)
        try? FileManager.default.removeItem(at: root)
    }

    func makeManager() -> SnippetManager {
        SnippetManager(defaults: defaults, supportDirectory: personal)
    }

    func write(snippets: [Snippet], folders: [SnippetFolder] = [], to dir: URL) throws {
        try JSONEncoder().encode(snippets).write(to: dir.appendingPathComponent("snippets.json"), options: .atomic)
        try JSONEncoder().encode(folders).write(to: dir.appendingPathComponent("folders.json"), options: .atomic)
    }

    func triggers(in dir: URL) throws -> [String] {
        let data = try Data(contentsOf: dir.appendingPathComponent("snippets.json"))
        return try JSONDecoder().decode([Snippet].self, from: data).map(\.trigger)
    }

    /// Umgebung hinter `SnippetManager.shared`, für Tests der Oberfläche.
    static let shared: TestEnvironment = {
        let env = try! TestEnvironment()
        SnippetManager.makeShared = { env.makeManager() }
        return env
    }()

    /// Setzt den Inhalt von `SnippetManager.shared` für einen Oberflächentest.
    func fillShared(snippets: [Snippet], folders: [SnippetFolder]) {
        SnippetManager.shared.folders = folders
        SnippetManager.shared.snippets = snippets
        SnippetManager.shared.save()
    }
}

/// Gibt den Main Thread frei, damit Dateiüberwachung und verzögerte Aufrufe laufen.
/// (Eine verschachtelte RunLoop reicht nicht: Sie leert die Main Queue hier nicht.)
func pump(_ seconds: TimeInterval) async throws {
    try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
}

@MainActor func firstSubview<T: NSView>(_ type: T.Type, in view: NSView) -> T? {
    if let match = view as? T { return match }
    for sub in view.subviews {
        if let match = firstSubview(type, in: sub) { return match }
    }
    return nil
}

/// Setzt einen Controller in ein unsichtbares Fenster, damit Layout und Klickpositionen stimmen.
@MainActor func hostWindow(_ controller: NSViewController) -> NSWindow {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 400),
                          styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    controller.view.translatesAutoresizingMaskIntoConstraints = true
    controller.view.frame = NSRect(x: 0, y: 0, width: 300, height: 400)
    window.contentView = controller.view
    controller.view.layoutSubtreeIfNeeded()
    return window
}

/// Löst das Kontextmenü einer Zeile aus wie ein Rechtsklick. Setzt `clickedRow`, nicht die Auswahl.
@MainActor func rightClick(row: Int, in table: NSTableView) throws -> NSMenu {
    let rect = table.rect(ofRow: row)
    let event = try #require(NSEvent.mouseEvent(
        with: .rightMouseDown, location: table.convert(NSPoint(x: rect.midX, y: rect.midY), to: nil),
        modifierFlags: [], timestamp: 0, windowNumber: table.window?.windowNumber ?? 0,
        context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    return try #require(table.menu(for: event))
}

/// Wählt einen Menüeintrag, wie AppKit es nach dem Klick tut.
@MainActor func choose(_ title: String, in menu: NSMenu) throws {
    let item = try #require(menu.items.first { $0.title == title })
    NSApplication.shared.sendAction(try #require(item.action), to: item.target, from: item)
}
