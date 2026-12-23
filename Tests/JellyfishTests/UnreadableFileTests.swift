import Foundation
import Testing
@testable import Jellyfish

extension JellyfishTests {
    /// Befund 2: Beschädigte oder nicht erreichbare Dateien wurden beim nächsten Speichern überschrieben.
    @Suite @MainActor struct UnreadableFiles {
        private func damage(_ url: URL) throws -> Data {
            let half = try Data(contentsOf: url).dropLast(20)
            try half.write(to: url)
            return Data(half)
        }

        @Test func damagedPersonalFileIsNotOverwritten() throws {
            let env = try TestEnvironment()
            defer { env.cleanUp() }
            let file = env.personal.appendingPathComponent("snippets.json")
            try env.write(snippets: (1...50).map { Snippet(trigger: "t\($0)#", expansion: "x") }, to: env.personal)
            let damaged = try damage(file)

            env.makeManager().add(Snippet(trigger: "neu#", expansion: "y"))

            #expect(try Data(contentsOf: file) == damaged)
        }

        @Test func damagedTeamFileIsNotOverwritten() throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            let folder = SnippetFolder(name: "Team", isShared: true)
            let file = env.team.appendingPathComponent("snippets.json")
            try env.write(snippets: [Snippet(trigger: "team#", expansion: "x", folderId: folder.id)],
                          folders: [folder], to: env.team)
            let damaged = try damage(file)

            env.makeManager().add(Snippet(trigger: "neu#", expansion: "y"))

            #expect(try Data(contentsOf: file) == damaged)
            #expect(try env.triggers(in: env.personal).contains("neu#"))  // Persönliches geht weiter
        }

        @Test func damagedFolderListIsNotOverwritten() throws {
            let env = try TestEnvironment()
            defer { env.cleanUp() }
            let file = env.personal.appendingPathComponent("folders.json")
            try env.write(snippets: [], folders: [SnippetFolder(name: "Kunden")], to: env.personal)
            let damaged = try damage(file)

            env.makeManager().add(Snippet(trigger: "neu#", expansion: "y"))

            #expect(try Data(contentsOf: file) == damaged)
        }

        @Test func missingSyncFolderIsNotRecreated() throws {
            let env = try TestEnvironment()
            defer { env.cleanUp() }
            let unplugged = env.root.appendingPathComponent("USB-Stick")
            env.defaults.set(unplugged.path, forKey: "syncFolderPath")

            env.makeManager().add(Snippet(trigger: "neu#", expansion: "y"))

            #expect(!FileManager.default.fileExists(atPath: unplugged.path))
        }

        @Test func fileDamagedWhileRunningKeepsSnippetsInMemory() async throws {
            let env = try TestEnvironment()
            defer { env.cleanUp() }
            try env.write(snippets: [Snippet(trigger: "a#", expansion: "x")], to: env.personal)
            let manager = env.makeManager()

            try Data("[{".utf8).write(to: env.personal.appendingPathComponent("snippets.json"), options: .atomic)
            try await pump(0.3)

            #expect(manager.snippets.map(\.trigger) == ["a#"])
        }
    }
}

extension JellyfishTests.UnreadableFiles {
    @Test func problemIsReportedOnceEvenIfHandlerIsSetLater() throws {
        let env = try TestEnvironment()
        defer { env.cleanUp() }
        let file = env.personal.appendingPathComponent("snippets.json")
        try Data("kaputt".utf8).write(to: file)
        let manager = env.makeManager()
        manager.load()
        var reported: [StoreProblem] = []

        manager.onProblem = { reported.append($0) }

        #expect(reported == [.unreadable(file)])
    }

    @Test func readableStateIsBackedUpAtLaunchAndSurvivesDamage() throws {
        let env = try TestEnvironment()
        defer { env.cleanUp() }
        try env.write(snippets: [Snippet(trigger: "a#", expansion: "x")], to: env.personal)
        let backup = env.makeManager().backupDirectory.appendingPathComponent("personal")
        try Data("kaputt".utf8).write(to: env.personal.appendingPathComponent("snippets.json"))

        _ = env.makeManager()

        #expect(try env.triggers(in: backup) == ["a#"])
    }

    @Test func choosingEmptySyncFolderCopiesSnippetsIntoIt() throws {
        let env = try TestEnvironment()
        defer { env.cleanUp() }
        try env.write(snippets: [Snippet(trigger: "a#", expansion: "x")], to: env.personal)
        let sync = env.root.appendingPathComponent("sync")
        try FileManager.default.createDirectory(at: sync, withIntermediateDirectories: true)

        env.makeManager().setSyncFolder(sync)

        #expect(try env.triggers(in: sync) == ["a#"])
    }
}
