import Foundation

extension Notification.Name {
    static let snippetsDidReloadExternally = Notification.Name("snippetsDidReloadExternally")
}

class SnippetManager {
    /// Tests ersetzen das vor dem ersten Zugriff auf `shared`, damit sie nie
    /// echte Bausteine lesen oder schreiben.
    static var makeShared: () -> SnippetManager = { SnippetManager() }
    static let shared = makeShared()

    private let defaults: UserDefaults
    private let supportDirectory: URL
    private let syncFolderKey = "syncFolderPath"
    private let teamFolderKey = "teamFolderPath"
    private var lastSave = Date.distantPast
    private var externalChangePending = false
    private var personalWatcher: DispatchSourceFileSystemObject?
    private var teamWatcher: DispatchSourceFileSystemObject?
    private var poller: DispatchSourceTimer?
    /// Abstand, in dem nach direkt überschriebenen Dateien gesehen wird.
    var pollInterval: TimeInterval = 5 { didSet { startPolling() } }

    // MARK: - Configured paths

    var syncFolderURL: URL? {
        guard let path = defaults.string(forKey: syncFolderKey) else { return nil }
        return URL(fileURLWithPath: path)
    }

    var teamFolderURL: URL? {
        guard let path = defaults.string(forKey: teamFolderKey) else { return nil }
        return URL(fileURLWithPath: path)
    }

    private var personalDirectory: URL {
        // Einen fehlenden Sync-Ordner nicht anlegen: Er ist nur gerade nicht erreichbar.
        if let sync = syncFolderURL { return sync }
        try? FileManager.default.createDirectory(at: supportDirectory, withIntermediateDirectories: true)
        return supportDirectory
    }

    private var personalStore: SnippetStore { SnippetStore(directory: personalDirectory) }
    private var teamStore: SnippetStore? { teamFolderURL.map(SnippetStore.init(directory:)) }

    /// Letzter gut lesbarer Stand beim Programmstart, immer lokal.
    var backupDirectory: URL { supportDirectory.appendingPathComponent("Backup", isDirectory: true) }

    // MARK: - Data

    var snippets: [Snippet] = []
    var folders: [SnippetFolder] = []

    // MARK: - Problems

    private struct StoreState {
        /// Letzter gemeinsamer Stand, gegen den eigene und fremde Änderungen erkannt werden.
        var base = StoreContents()
        /// Zuletzt gelesener oder geschriebener Dateiinhalt, `nil` ohne Dateien.
        var disk: StoreContents?
        var problem: StoreProblem?

        var isBlocked: Bool { problem?.blocksWriting ?? false }
    }
    private var personalState = StoreState()
    private var teamState = StoreState()
    private var unreportedProblems: [StoreProblem] = []

    /// Meldet jedes Problem einmal. Beim Setzen werden frühere Meldungen nachgeholt.
    var onProblem: ((StoreProblem) -> Void)? {
        didSet {
            guard let onProblem else { return }
            unreportedProblems.forEach(onProblem)
            unreportedProblems = []
        }
    }

    private func report(_ problem: StoreProblem) {
        if let onProblem { onProblem(problem) } else { unreportedProblems.append(problem) }
    }

    private static var defaultSupportDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Jellyfish", isDirectory: true)
    }

    init(defaults: UserDefaults = .standard, supportDirectory: URL? = nil) {
        self.defaults = defaults
        self.supportDirectory = supportDirectory ?? Self.defaultSupportDirectory
        load()
        backUp()
        startWatching()
    }

    private func backUp() {
        let (personal, team) = splitMemory()
        if personalState.problem == nil, !personal.snippets.isEmpty {
            personalStore.backUp(to: backupDirectory.appendingPathComponent("personal"))
        }
        if let teamStore, teamState.problem == nil, !team.snippets.isEmpty {
            teamStore.backUp(to: backupDirectory.appendingPathComponent("team"))
        }
    }

    // MARK: - Load

    func load() {
        // Ein schon gemeldetes Problem behalten, sonst käme die Meldung doppelt.
        personalState = StoreState(problem: personalState.problem)
        teamState = StoreState(problem: teamFolderURL == nil ? nil : teamState.problem)
        readStores()
        if personalState.disk == nil, !personalState.isBlocked {
            personalState.base = StoreContents(snippets: Self.sampleSnippets())
        }
        let loaded = combinedBase()
        snippets = loaded.snippets
        folders = loaded.folders
    }

    private func readStores() {
        read(personalStore, shared: false, state: &personalState)
        if let teamStore { read(teamStore, shared: true, state: &teamState) }
    }

    /// Bei einem Fehler bleibt der bisherige Stand stehen und `state.problem` ist gesetzt.
    private func read(_ store: SnippetStore, shared: Bool, state: inout StoreState) {
        do {
            let contents = try store.read()?.markingFolders(shared: shared)
            state.disk = contents
            if let contents { state.base = contents }
            if state.isBlocked { state.problem = nil }
        } catch {
            note(error as? StoreProblem ?? .unreadable(store.snippetsURL), in: &state)
        }
    }

    /// Nach einem abgebrochenen Umzug kann ein Eintrag an beiden Orten liegen. Dann zählt der im Team.
    private func combinedBase() -> StoreContents {
        let personal = personalState.base, team = teamState.base
        let duplicates = personal.entries(knownIn: team)
        let snippetIds = Set(duplicates.snippets.map(\.id)), folderIds = Set(duplicates.folders.map(\.id))
        return StoreContents(snippets: personal.snippets.filter { !snippetIds.contains($0.id) },
                             folders: personal.folders.filter { !folderIds.contains($0.id) }) + team
    }

    /// Übernimmt Änderungen aus den Dateien in den Speicher, ohne eigene zu verlieren.
    /// Beide Orte zusammen, damit das auch gilt, während etwas zwischen ihnen umzieht.
    private func mergeFromDisk() {
        let base = combinedBase()
        readStores()
        let theirs = combinedBase()
        guard theirs != base else { return }
        let mine = StoreContents(snippets: snippets, folders: folders)
        let merged = StoreContents.merge(base: base, mine: mine, theirs: theirs)
        guard merged != mine else { return }
        snippets = merged.snippets
        folders = merged.folders
        externalChangePending = true
    }

    /// Merkt sich das Problem und meldet es, wenn es neu ist.
    private func note(_ problem: StoreProblem, in state: inout StoreState) {
        if problem != state.problem { report(problem) }
        state.problem = problem
    }

    private static func sampleSnippets() -> [Snippet] {
        guard let url = Bundle.main.url(forResource: "snippets", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Snippet].self, from: data)) ?? []
    }

    private func splitMemory() -> (personal: StoreContents, team: StoreContents) {
        let sharedFolderIds = Set(folders.filter(\.isShared).map(\.id))
        let folderIds = Set(folders.map(\.id)), teamSnippetIds = Set(teamState.base.snippets.map(\.id))
        func isShared(_ s: Snippet) -> Bool {
            guard let folderId = s.folderId else { return false }
            // Ordner noch unbekannt: Die Bausteine wurden vor der Ordnerliste synchronisiert.
            guard folderIds.contains(folderId) else { return teamSnippetIds.contains(s.id) }
            return sharedFolderIds.contains(folderId)
        }
        return (StoreContents(snippets: snippets.filter { !isShared($0) }, folders: folders.filter { !$0.isShared }),
                StoreContents(snippets: snippets.filter(isShared), folders: folders.filter(\.isShared)))
    }

    // MARK: - Save

    /// Übernimmt zuerst fremde Änderungen, damit sie nicht überschrieben werden.
    /// Wechselt ein Eintrag den Speicherort, wird er erst am Ziel geschrieben und dann an
    /// der Quelle entfernt. Scheitert das Ziel, bleibt er an der Quelle stehen.
    /// - Returns: `false`, wenn nicht alles gespeichert werden konnte.
    @discardableResult
    func save() -> Bool {
        mergeFromDisk()
        lastSave = Date()
        defer { announceExternalChange() }

        let (personal, team) = splitMemory()
        let leavingTeam = (teamState.disk ?? StoreContents()).entries(knownIn: personal)
        let leavingPersonal = team.entries(knownIn: personalState.disk ?? StoreContents()).markingFolders(shared: false)

        var teamSaved = true
        if let teamStore { teamSaved = write(team + leavingTeam, to: teamStore, state: &teamState) }
        let personalSaved = write(teamSaved ? personal : personal + leavingPersonal,
                                  to: personalStore, state: &personalState)
        if let teamStore, personalSaved, !leavingTeam.isEmpty {
            teamSaved = write(team, to: teamStore, state: &teamState)
        }
        return teamSaved && personalSaved
    }

    private func write(_ contents: StoreContents, to store: SnippetStore, state: inout StoreState) -> Bool {
        if contents == state.disk ?? StoreContents() { return true }
        if state.isBlocked { return false }
        do {
            try store.write(contents, replacing: state.disk)
            state = StoreState(base: contents, disk: contents)
            return true
        } catch {
            note(error as? StoreProblem ?? .notWritable(store.snippetsURL, reason: error.localizedDescription),
                 in: &state)
            return false
        }
    }

    // MARK: - Sync folder config

    func setSyncFolder(_ url: URL?) {
        let currentSnippets = snippets
        let currentFolders = folders

        if let url = url {
            defaults.set(url.path, forKey: syncFolderKey)
        } else {
            defaults.removeObject(forKey: syncFolderKey)
        }

        load()
        if personalState.problem == nil, !FileManager.default.fileExists(atPath: personalStore.snippetsURL.path) {
            snippets = currentSnippets
            folders = currentFolders
            save()
        }

        startWatching()
        NotificationCenter.default.post(name: .snippetsDidReloadExternally, object: nil)
    }

    func setTeamFolder(_ url: URL?) {
        if let url = url {
            defaults.set(url.path, forKey: teamFolderKey)
        } else {
            defaults.removeObject(forKey: teamFolderKey)
            // Remove shared flag from all folders
            for i in folders.indices { folders[i].isShared = false }
        }

        load()
        startWatching()
        NotificationCenter.default.post(name: .snippetsDidReloadExternally, object: nil)
    }

    // MARK: - Toggle shared

    func toggleShared(folderId: UUID) {
        // Ohne Team-Ordner gäbe es kein Ziel: save() würde den Ordner aus der
        // persönlichen Datei nehmen und nirgends wieder ablegen.
        guard teamFolderURL != nil else { return }
        mergeFromDisk()  // damit auch gerade erst angelegte Unterordner mitgehen
        guard let idx = folders.firstIndex(where: { $0.id == folderId }) else { return }
        let foldersBefore = folders
        let knownProblem = teamState.problem ?? personalState.problem
        let nowShared = !folders[idx].isShared
        folders[idx].isShared = nowShared
        let descendants = descendantFolderIds(of: folderId)
        for did in descendants {
            if let didx = folders.firstIndex(where: { $0.id == did }) {
                folders[didx].isShared = nowShared
            }
        }
        if !save() {
            folders = foldersBefore
            save()
            // Ein schon gemeldetes Problem erneut zeigen, sonst wirkt der Klick folgenlos.
            if let knownProblem { report(knownProblem) }
        }
    }

    // MARK: - File watching

    private func startWatching() {
        startWatcher(for: personalDirectory, source: &personalWatcher)
        if let teamDir = teamFolderURL {
            startWatcher(for: teamDir, source: &teamWatcher)
        } else {
            teamWatcher?.cancel()
            teamWatcher = nil
        }
        startPolling()
    }

    /// Die Ordnerüberwachung bemerkt nur ersetzte Dateien, keine direkt überschriebenen und
    /// keinen wieder aufgetauchten Ordner. Geprüft wird im Hintergrund, damit ein hängendes
    /// Netzlaufwerk nicht die Texterkennung blockiert.
    private func startPolling() {
        let stores = [personalStore] + (teamStore.map { [$0] } ?? [])
        var last: [[String]]?
        let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        timer.schedule(deadline: .now() + pollInterval, repeating: pollInterval, leeway: .milliseconds(100))
        timer.setEventHandler { [weak self] in
            let current = stores.map(\.fingerprint)
            guard current != last else { return }
            last = current
            DispatchQueue.main.async { self?.filesDidChange() }
        }
        timer.resume()
        poller?.cancel()
        poller = timer
    }

    private func filesDidChange() {
        let wasBlocked = (personalState.isBlocked, teamState.isBlocked)
        mergeFromDisk()
        // Wieder erreichbar: nachholen, was in der Zwischenzeit nicht gespeichert werden konnte.
        if (wasBlocked.0 && !personalState.isBlocked) || (wasBlocked.1 && !teamState.isBlocked) { save() }
        announceExternalChange()
    }

    /// Die Oberfläche lädt daraufhin neu, deshalb nicht mitten im Tippen.
    private func announceExternalChange() {
        guard externalChangePending else { return }
        let quietTime = Date().timeIntervalSince(lastSave)
        guard quietTime >= 1 else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.05 - quietTime) { [weak self] in
                self?.announceExternalChange()
            }
            return
        }
        externalChangePending = false
        NotificationCenter.default.post(name: .snippetsDidReloadExternally, object: nil)
    }

    private func startWatcher(for dir: URL,
                               source: inout DispatchSourceFileSystemObject?) {
        source?.cancel()
        source = nil
        let fd = open(dir.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let s = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: .write,
            queue: .main
        )
        s.setEventHandler { [weak self] in self?.filesDidChange() }
        s.setCancelHandler { close(fd) }
        s.resume()
        source = s
    }

    // MARK: - Snippet management

    func add(_ snippet: Snippet) {
        snippets.append(snippet)
        save()
    }

    func batchAdd(_ newSnippets: [Snippet]) {
        snippets.append(contentsOf: newSnippets)
        save()
    }

    func remove(at index: Int) {
        snippets.remove(at: index)
        save()
    }

    func remove(id: UUID) {
        snippets.removeAll { $0.id == id }
        save()
    }

    func update(_ snippet: Snippet) {
        if let index = snippets.firstIndex(where: { $0.id == snippet.id }) {
            snippets[index] = snippet
            save()
        }
    }

    @discardableResult
    func duplicate(_ snippet: Snippet) -> Snippet {
        var copy = snippet
        copy.id = UUID()
        copy.name = snippet.name.isEmpty ? "" : snippet.name + " (Kopie)"
        copy.trigger = ""
        snippets.append(copy)
        save()
        return copy
    }

    // MARK: - Folder management

    func addFolder(name: String, parentId: UUID? = nil) -> SnippetFolder {
        // Inherit isShared from parent
        let parentShared = parentId.flatMap { pid in folders.first { $0.id == pid } }?.isShared ?? false
        let folder = SnippetFolder(name: name, parentId: parentId, isShared: parentShared)
        folders.append(folder)
        save()
        return folder
    }

    func descendantFolderIds(of folderId: UUID) -> Set<UUID> {
        var result = Set<UUID>()
        var queue = [folderId]
        while !queue.isEmpty {
            let current = queue.removeFirst()
            let children = folders.filter { $0.parentId == current }
            for child in children {
                result.insert(child.id)
                queue.append(child.id)
            }
        }
        return result
    }

    func renameFolder(id: UUID, newName: String) {
        if let index = folders.firstIndex(where: { $0.id == id }) {
            folders[index].name = newName
            save()
        }
    }

    func removeFolder(id: UUID, moveToRoot: Bool) {
        var idsToRemove = [id]
        var queue = [id]
        while !queue.isEmpty {
            let current = queue.removeFirst()
            let children = folders.filter { $0.parentId == current }.map { $0.id }
            idsToRemove.append(contentsOf: children)
            queue.append(contentsOf: children)
        }
        for rid in idsToRemove {
            folders.removeAll { $0.id == rid }
            if moveToRoot {
                for i in snippets.indices where snippets[i].folderId == rid {
                    snippets[i].folderId = nil
                }
            } else {
                snippets.removeAll { $0.folderId == rid }
            }
        }
        save()
    }

    // MARK: - Text expansion

    func match(buffer: String) -> (trigger: String, expansion: String, rtf: Data?)? {
        let sorted = snippets.sorted { $0.trigger.count > $1.trigger.count }
        for snippet in sorted where !snippet.trigger.isEmpty && buffer.hasSuffix(snippet.trigger) {
            // Nur am Wortanfang, sonst löst „sg“ in „losgehen“ aus.
            if let before = buffer.dropLast(snippet.trigger.count).last, before.isLetter || before.isNumber { continue }
            let expanded = DateArithmetic.resolve(in: DatePlaceholder.resolve(in: snippet.expansion))
            return (snippet.trigger, expanded, snippet.expansionRTF)
        }
        return nil
    }
}
