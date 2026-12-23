import Foundation

/// Inhalt eines Speicherorts (persönlich oder Team).
struct StoreContents: Equatable {
    var snippets: [Snippet] = []
    var folders: [SnippetFolder] = []

    var isEmpty: Bool { snippets.isEmpty && folders.isEmpty }

    func markingFolders(shared: Bool) -> StoreContents {
        var copy = self
        for i in copy.folders.indices { copy.folders[i].isShared = shared }
        return copy
    }

    /// Die Einträge, die es (mit gleicher ID) auch in `other` gibt.
    func entries(knownIn other: StoreContents) -> StoreContents {
        let snippetIds = Set(other.snippets.map(\.id)), folderIds = Set(other.folders.map(\.id))
        return StoreContents(snippets: snippets.filter { snippetIds.contains($0.id) },
                             folders: folders.filter { folderIds.contains($0.id) })
    }

    /// Führt den eigenen Stand (`mine`) mit dem auf der Platte (`theirs`) zusammen, Eintrag
    /// für Eintrag. `base` ist der letzte gemeinsame Stand. Haben beide Seiten denselben
    /// Eintrag geändert, gilt der eigene. Eine Änderung geht vor eine Löschung.
    static func merge(base: StoreContents, mine: StoreContents, theirs: StoreContents) -> StoreContents {
        var merged = StoreContents(snippets: merge(base.snippets, mine.snippets, theirs.snippets),
                                   folders: merge(base.folders, mine.folders, theirs.folders))
        // Blieb ein Eintrag erhalten, dessen Ordner die andere Seite gelöscht hat, bleibt auch der Ordner.
        var known = Set(merged.folders.map(\.id))
        var needed = merged.snippets.compactMap(\.folderId) + merged.folders.compactMap(\.parentId)
        let candidates = theirs.folders + mine.folders + base.folders
        while let id = needed.popLast() {
            guard !known.contains(id), let folder = candidates.first(where: { $0.id == id }) else { continue }
            merged.folders.append(folder)
            known.insert(id)
            if let parent = folder.parentId { needed.append(parent) }
        }
        return merged
    }

    private static func merge<T: Identifiable & Equatable>(_ base: [T], _ mine: [T], _ theirs: [T]) -> [T] {
        func byId(_ items: [T]) -> [T.ID: T] { Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }) }
        let baseById = byId(base), mineById = byId(mine), theirIds = Set(theirs.map(\.id))
        let kept = theirs.compactMap { their -> T? in
            let old = baseById[their.id]
            guard let my = mineById[their.id] else { return their == old ? nil : their }  // von mir gelöscht
            return my == old ? their : my
        }
        // Was nur ich habe, ist neu oder geändert. Unverändert heißt: dort gelöscht.
        return kept + mine.filter { !theirIds.contains($0.id) && $0 != baseById[$0.id] }
    }

    static func + (a: StoreContents, b: StoreContents) -> StoreContents {
        StoreContents(snippets: a.snippets + b.snippets, folders: a.folders + b.folders)
    }
}

/// Probleme beim Lesen und Schreiben, die der Nutzer erfahren muss.
enum StoreProblem: LocalizedError, Hashable {
    case folderMissing(URL)
    case unreadable(URL)
    case notWritable(URL, reason: String)

    /// Wer nicht weiß, was am Speicherort liegt, darf dort nicht schreiben.
    var blocksWriting: Bool {
        if case .notWritable = self { return false }
        return true
    }

    /// Datei oder Ordner, um die es geht.
    var url: URL {
        switch self {
        case .folderMissing(let url), .unreadable(let url), .notWritable(let url, _): return url
        }
    }

    var errorDescription: String? {
        switch self {
        case .folderMissing: return "Ordner mit Textbausteinen nicht erreichbar"
        case .unreadable:    return "Textbausteine konnten nicht gelesen werden"
        case .notWritable:   return "Textbausteine konnten nicht gespeichert werden"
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
        case .notWritable(let url, let reason):
            return "Die letzte Änderung steht noch nicht in „\(url.path)“.\n\n\(reason)\n\n"
                + "Jellyfish versucht es bei der nächsten Änderung erneut."
        }
    }
}

/// Liest und schreibt die beiden JSON-Dateien eines Speicherorts.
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

    /// Schreibt nur die Dateien, die sich gegenüber `old` geändert haben oder fehlen.
    func write(_ contents: StoreContents, replacing old: StoreContents?) throws {
        let fm = FileManager.default
        if contents.snippets != old?.snippets || !fm.fileExists(atPath: snippetsURL.path) {
            try write(contents.snippets, to: snippetsURL)
        }
        if contents.folders != old?.folders || !fm.fileExists(atPath: foldersURL.path) {
            try write(contents.folders, to: foldersURL)
        }
    }

    private func write<T: Encodable>(_ value: T, to url: URL) throws {
        do {
            // Atomar: Andere sehen immer die alte oder die neue Datei, nie eine halbe.
            try JSONEncoder().encode(value).write(to: url, options: .atomic)
        } catch {
            NSLog("[Speicher] %@ nicht schreibbar: %@", url.path, String(describing: error))
            throw StoreProblem.notWritable(url, reason: error.localizedDescription)
        }
    }

    /// Ändert sich, sobald eine der Dateien ersetzt oder überschrieben wurde.
    var fingerprint: [String] {
        [snippetsURL, foldersURL].map { url in
            guard let a = try? FileManager.default.attributesOfItem(atPath: url.path) else { return "fehlt" }
            let date = (a[.modificationDate] as? Date)?.timeIntervalSinceReferenceDate ?? 0
            return "\(a[.systemFileNumber] ?? 0)-\(a[.size] ?? 0)-\(date)"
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
