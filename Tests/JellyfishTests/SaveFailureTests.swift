import Foundation
import Testing
@testable import Jellyfish

extension JellyfishTests {
    /// Befund 3: Schreibfehler wurden verschluckt, beim Teilen gingen dadurch Bausteine verloren.
    @Suite @MainActor struct SaveFailures {
        private func setWritable(_ writable: Bool, _ dir: URL) throws {
            let fm = FileManager.default
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path)
            for file in try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            where file.pathExtension == "json" {
                try fm.setAttributes([.posixPermissions: writable ? 0o644 : 0o444], ofItemAtPath: file.path)
            }
            try fm.setAttributes([.posixPermissions: writable ? 0o755 : 0o555], ofItemAtPath: dir.path)
        }

        @Test func failedSharingKeepsSnippetsPersonal() throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            let folder = SnippetFolder(name: "Kunden")
            try env.write(snippets: [Snippet(trigger: "k#", expansion: "x", folderId: folder.id)],
                          folders: [folder], to: env.personal)
            try setWritable(false, env.team)
            let manager = env.makeManager()

            manager.toggleShared(folderId: folder.id)

            #expect(manager.folders.allSatisfy { !$0.isShared })
            let restarted = env.makeManager()
            #expect(restarted.snippets.map(\.trigger) == ["k#"])
            #expect(restarted.folders.map(\.name) == ["Kunden"])
        }

        @Test func failedUnsharingKeepsSnippetsInTeam() throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            let folder = SnippetFolder(name: "Team", isShared: true)
            try env.write(snippets: [], to: env.personal)
            try env.write(snippets: [Snippet(trigger: "t#", expansion: "x", folderId: folder.id)],
                          folders: [folder], to: env.team)
            let manager = env.makeManager()
            try setWritable(false, env.personal)
            defer { try? setWritable(true, env.personal) }

            manager.toggleShared(folderId: folder.id)

            #expect(try env.triggers(in: env.team) == ["t#"])
        }

        @Test func movingSnippetIntoUnwritableTeamFolderKeepsItOnDisk() throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            let folder = SnippetFolder(name: "Team", isShared: true)
            var snippet = Snippet(trigger: "p#", expansion: "x")
            try env.write(snippets: [snippet], to: env.personal)
            try env.write(snippets: [], folders: [folder], to: env.team)
            let manager = env.makeManager()
            try setWritable(false, env.team)

            snippet.folderId = folder.id
            manager.update(snippet)

            #expect(env.makeManager().snippets.map(\.trigger) == ["p#"])
        }

        @Test func sharingAndUnsharingMovesSnippetsBetweenFiles() throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            let folder = SnippetFolder(name: "Kunden")
            try env.write(snippets: [Snippet(trigger: "k#", expansion: "x", folderId: folder.id)],
                          folders: [folder], to: env.personal)
            let manager = env.makeManager()

            manager.toggleShared(folderId: folder.id)
            #expect(try env.triggers(in: env.team) == ["k#"])
            #expect(try env.triggers(in: env.personal) == [])

            manager.toggleShared(folderId: folder.id)
            #expect(try env.triggers(in: env.team) == [])
            #expect(try env.triggers(in: env.personal) == ["k#"])
        }

        @Test func failureIsReportedOnceAndSavedWhenPossibleAgain() throws {
            let env = try TestEnvironment()
            defer { env.cleanUp() }
            try env.write(snippets: [], to: env.personal)
            let manager = env.makeManager()
            var reported: [StoreProblem] = []
            manager.onProblem = { reported.append($0) }
            try setWritable(false, env.personal)

            manager.add(Snippet(trigger: "1#", expansion: "x"))
            manager.add(Snippet(trigger: "2#", expansion: "x"))
            #expect(reported.count == 1)

            try setWritable(true, env.personal)
            manager.add(Snippet(trigger: "3#", expansion: "x"))
            #expect(try env.triggers(in: env.personal) == ["1#", "2#", "3#"])
            #expect(reported.count == 1)
        }

        @Test func personalSnippetsAreSavedWhileTeamFolderIsMissing() throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            try env.write(snippets: [], to: env.personal)
            try FileManager.default.removeItem(at: env.team)

            #expect(env.makeManager().save())
            env.makeManager().add(Snippet(trigger: "p#", expansion: "x"))

            #expect(try env.triggers(in: env.personal) == ["p#"])
        }

        @Test func halfFinishedMoveDoesNotDuplicateSnippets() throws {
            let env = try TestEnvironment(teamConfigured: true)
            defer { env.cleanUp() }
            let folder = SnippetFolder(name: "Kunden")
            try env.write(snippets: [Snippet(trigger: "k#", expansion: "x", folderId: folder.id)],
                          folders: [folder], to: env.personal)
            let manager = env.makeManager()
            try setWritable(false, env.personal)
            defer { try? setWritable(true, env.personal) }
            var shared = folder
            shared.isShared = true
            manager.folders = [shared]
            manager.save()  // Ziel (Team) klappt, Entfernen an der Quelle nicht

            let restarted = env.makeManager()

            #expect(restarted.snippets.map(\.trigger) == ["k#"])
            #expect(restarted.folders.map(\.isShared) == [true])
        }
    }
}
