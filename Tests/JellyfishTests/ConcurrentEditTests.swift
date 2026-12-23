import Foundation
import Testing
@testable import Jellyfish

extension JellyfishTests {
    /// Befund 4: Gleichzeitiges Arbeiten überschrieb Änderungen aus dem Team.
    @Suite @MainActor struct ConcurrentEdits {
        private let folder = SnippetFolder(name: "Team", isShared: true)
        private func shared(_ trigger: String, _ expansion: String = "x") -> Snippet {
            Snippet(trigger: trigger, expansion: expansion, folderId: folder.id)
        }

        @Test func colleaguesNewSnippetSurvivesMyNextSave() async throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            var mine = shared("a#")
            try env.write(snippets: [mine], folders: [folder], to: env.team)
            let manager = env.makeManager()

            mine.name = "1"
            manager.update(mine)
            try await pump(0.1)
            var stored = mine
            stored.name = "1"
            try env.write(snippets: [stored, shared("kollege#")], folders: [folder], to: env.team)
            try await pump(0.7)
            mine.name = "2"
            manager.update(mine)

            #expect(try env.triggers(in: env.team) == ["a#", "kollege#"])
            #expect(manager.snippets.map(\.trigger) == ["a#", "kollege#"])
        }

        @Test func editsToDifferentSnippetsAreBothKept() throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            var a = shared("a#"), b = shared("b#")
            try env.write(snippets: [a, b], folders: [folder], to: env.team)
            let manager = env.makeManager()

            b.expansion = "vom Kollegen"
            try env.write(snippets: [a, b], folders: [folder], to: env.team)
            a.expansion = "von mir"
            manager.update(a)

            #expect(env.makeManager().snippets.map(\.expansion) == ["von mir", "vom Kollegen"])
        }

        @Test func colleaguesDeletionIsRespectedAndMineToo() throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            let a = shared("a#"), b = shared("b#"), c = shared("c#")
            try env.write(snippets: [a, b, c], folders: [folder], to: env.team)
            let manager = env.makeManager()

            try env.write(snippets: [a, c], folders: [folder], to: env.team)
            manager.remove(id: c.id)

            #expect(try env.triggers(in: env.team) == ["a#"])
        }

        @Test func snippetChangedByColleagueIsNotLostWhenIDeleteIt() throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            var a = shared("a#")
            try env.write(snippets: [a], folders: [folder], to: env.team)
            let manager = env.makeManager()

            a.expansion = "gerade überarbeitet"
            try env.write(snippets: [a], folders: [folder], to: env.team)
            manager.removeFolder(id: folder.id, moveToRoot: false)

            let restarted = env.makeManager()
            #expect(restarted.snippets.map(\.expansion) == ["gerade überarbeitet"])
            #expect(restarted.folders.map(\.name) == ["Team"])  // sonst wäre er verwaist
        }

        @Test func closingTheEditorDoesNotWriteBackOldState() throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            try env.write(snippets: [shared("a#")], folders: [folder], to: env.team)
            let manager = env.makeManager()
            try env.write(snippets: [shared("neu#")], folders: [folder], to: env.team)

            manager.save()

            #expect(try env.triggers(in: env.team) == ["neu#"])
        }

        @Test func changesWrittenInPlaceAreNoticed() async throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            try env.write(snippets: [shared("a#")], folders: [folder], to: env.team)
            let manager = env.makeManager()
            manager.pollInterval = 0.1

            // So schreiben ältere Jellyfish-Versionen: ohne neue Datei
            try JSONEncoder().encode([shared("a#"), shared("b#")])
                .write(to: env.team.appendingPathComponent("snippets.json"))
            try await pump(1)

            #expect(manager.snippets.map(\.trigger) == ["a#", "b#"])
        }

        @Test func filesAreReplacedAtomically() throws {
            let env = try TestEnvironment()
            defer { env.cleanUp() }
            try env.write(snippets: [], to: env.personal)
            let path = env.personal.appendingPathComponent("snippets.json").path
            func inode() throws -> Int { try #require(FileManager.default.attributesOfItem(atPath: path)[.systemFileNumber] as? Int) }
            let before = try inode()

            env.makeManager().add(Snippet(trigger: "a#", expansion: "x"))

            #expect(try inode() != before)
        }

        @Test func ownSavesDoNotTriggerReload() async throws {
            let env = try TestEnvironment()
            defer { env.cleanUp() }
            try env.write(snippets: [], to: env.personal)
            let manager = env.makeManager()
            var reloads = 0
            let token = NotificationCenter.default.addObserver(forName: .snippetsDidReloadExternally, object: nil,
                                                               queue: nil) { _ in reloads += 1 }
            defer { NotificationCenter.default.removeObserver(token) }

            manager.add(Snippet(trigger: "a#", expansion: "x"))
            try await pump(1.2)

            #expect(reloads == 0)  // ein Neuladen würde den geöffneten Editor leeren
        }

        @Test func unsavedEditSurvivesWhenFileBecomesReadableAgain() async throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            var a = shared("a#")
            try env.write(snippets: [a], folders: [folder], to: env.team)
            let manager = env.makeManager()
            let file = env.team.appendingPathComponent("snippets.json")
            let good = try Data(contentsOf: file)

            try good.dropLast(10).write(to: file, options: .atomic)
            a.expansion = "von mir"
            manager.update(a)
            try good.write(to: file, options: .atomic)
            try await pump(2)

            #expect(env.makeManager().snippets.map(\.expansion) == ["von mir"])
        }

        @Test func colleaguesWorkSurvivesWhenIUnshareTheFolder() throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            var a = shared("a#")
            try env.write(snippets: [a], folders: [folder], to: env.team)
            let manager = env.makeManager()

            a.expansion = "vom Kollegen"
            try env.write(snippets: [a, shared("neu#")], folders: [folder], to: env.team)
            manager.toggleShared(folderId: folder.id)

            let restarted = env.makeManager()
            #expect(try env.triggers(in: env.team) == [])
            #expect(try env.triggers(in: env.personal) == ["a#", "neu#"])
            #expect(restarted.snippets.first?.expansion == "vom Kollegen")
        }

        @Test func snippetArrivingBeforeItsFolderStaysInTeam() throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            try env.write(snippets: [], to: env.personal)
            let late = SnippetFolder(name: "Neu", isShared: true)
            try env.write(snippets: [Snippet(trigger: "n#", expansion: "x", folderId: late.id)],
                          folders: [folder], to: env.team)

            env.makeManager().add(Snippet(trigger: "p#", expansion: "x"))

            #expect(try env.triggers(in: env.team) == ["n#"])
            #expect(try env.triggers(in: env.personal) == ["p#"])
        }

        @Test func reloadIsAnnouncedOnceAfterColleaguesChange() async throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            var mine = shared("a#")
            try env.write(snippets: [mine], folders: [folder], to: env.team)
            let manager = env.makeManager()
            var reloads = 0
            let token = NotificationCenter.default.addObserver(forName: .snippetsDidReloadExternally, object: nil,
                                                               queue: nil) { _ in reloads += 1 }
            defer { NotificationCenter.default.removeObserver(token) }

            try env.write(snippets: [mine, shared("b#")], folders: [folder], to: env.team)
            mine.name = "1"
            manager.update(mine)
            try await pump(0.4)
            #expect(reloads == 0)  // noch mitten im Tippen
            try await pump(1.2)
            #expect(reloads == 1)
        }
    }
}
