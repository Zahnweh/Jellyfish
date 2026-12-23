import Foundation

/// Inhalt eines Speicherorts (persönlich oder Team).
struct StoreContents {
    var snippets: [Snippet] = []
    var folders: [SnippetFolder] = []
}

/// Probleme beim Lesen, die der Nutzer erfahren muss.
enum StoreProblem: LocalizedError, Hashable {
    case folderMissing(URL)
    case unreadable(URL)

    /// Datei oder Ordner, um die es geht.
    var url: URL {
        switch self {
        case .folderMissing(let url), .unreadable(let url): return url
        }
    }

    var errorDescription: String? {
        switch self {
        case .folderMissing: return "Ordner mit Textbausteinen nicht erreichbar"
        case .unreadable:    return "Textbausteine konnten nicht gelesen werden"
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .folderMissing(let url):
            return "Der Ordner „\(url.path)“ wurde nicht gefunden. Ist das Laufwerk verbunden und der Cloud-Dienst gestartet?\n\n"
                + "Bis er wieder da ist, speichert Jellyfish dort nichts."
        case .unreadable(let url):
            return "Die Datei „\(url.path)“ ist beschädigt oder noch nicht vollständig geladen.\n\n"
                + "Jellyfish überschreibt sie nicht und speichert dort nichts, bis sie wieder lesbar ist."
        }
    }
}

/// Liest die beiden JSON-Dateien eines Speicherorts.
struct SnippetStore {
    let directory: URL

    var snippetsURL: URL { directory.appendingPathComponent("snippets.json") }
    var foldersURL: URL  { directory.appendingPathComponent("folders.json") }

    /// `nil` heißt: Hier wurde noch nie gespeichert. Alles, was da ist, sich aber
    /// nicht lesen lässt, ist ein Fehler und darf nicht überschrieben werden.
    func read() throws -> StoreContents? {
        guard FileManager.default.fileExists(atPath: directory.path) else {
            throw StoreProblem.folderMissing(directory)
        }
        let snippets: [Snippet]? = try decode(snippetsURL)
        let folders: [SnippetFolder]? = try decode(foldersURL)
        if snippets == nil && folders == nil { return nil }
        // Ordner ohne Bausteindatei: Die Synchronisierung ist noch nicht fertig.
        guard let snippets else { throw StoreProblem.unreadable(snippetsURL) }
        return StoreContents(snippets: snippets, folders: folders ?? [])
    }

    private func decode<T: Decodable>(_ url: URL) throws -> T? {
        guard FileManager.default.fileExists(atPath: url.path) else {
            // Platzhalter von iCloud Drive für noch nicht geladene Dateien
            let placeholder = directory.appendingPathComponent(".\(url.lastPathComponent).icloud")
            if FileManager.default.fileExists(atPath: placeholder.path) { throw StoreProblem.unreadable(url) }
            return nil
        }
        do {
            return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
        } catch {
            NSLog("[Speicher] %@ nicht lesbar: %@", url.path, String(describing: error))
            throw StoreProblem.unreadable(url)
        }
    }

    /// Legt eine Kopie der Dateien in `target` ab.
    func backUp(to target: URL) {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: target, withIntermediateDirectories: true)
            for url in [snippetsURL, foldersURL] where fm.fileExists(atPath: url.path) {
                try Data(contentsOf: url).write(to: target.appendingPathComponent(url.lastPathComponent),
                                                options: .atomic)
            }
        } catch {
            NSLog("[Speicher] Sicherungskopie fehlgeschlagen: %@", String(describing: error))
        }
    }
}
