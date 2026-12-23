import Cocoa
import Testing
@testable import Jellyfish

extension JellyfishTests {
    /// Befund 6: Die Rückfrage verschwieg, was in Unterordnern mitgelöscht wird.
    @Suite @MainActor struct DeleteFolder {
        /// Öffnet die Rückfrage für den ersten Ordner und beantwortet sie.
        private func delete(snippets: [Snippet], folders: [SnippetFolder],
                            answering response: NSApplication.ModalResponse) throws -> NSAlert {
            TestEnvironment.shared.fillShared(snippets: snippets, folders: folders)
            let controller = FolderViewController()
            let window = hostWindow(controller)
            defer { window.close() }
            let outline = try #require(firstSubview(NSOutlineView.self, in: controller.view))
            var shown: NSAlert?
            controller.presentAlert = { alert, _, answer in shown = alert; answer(response) }
            try choose("Löschen", in: rightClick(row: 1, in: outline))
            return try #require(shown)
        }

        private let top = SnippetFolder(name: "Kunden")

        @Test func questionCountsSnippetsInSubfolders() throws {
            let sub = SnippetFolder(name: "Alt", parentId: top.id), deep = SnippetFolder(name: "2020", parentId: sub.id)
            let snippets = [top, sub, sub, deep].map { Snippet(trigger: "x#", expansion: "x", folderId: $0.id) }

            let alert = try delete(snippets: snippets, folders: [top, sub, deep], answering: .alertThirdButtonReturn)

            #expect(alert.informativeText.hasPrefix("4 Textbausteine, davon 3 in 2 Unterordnern."))
            #expect(SnippetManager.shared.snippets.count == 4)  // abgebrochen
        }

        @Test func folderWithFilledSubfolderIsNotCalledEmpty() throws {
            let sub = SnippetFolder(name: "Alt", parentId: top.id)
            let alert = try delete(snippets: [Snippet(trigger: "x#", expansion: "x", folderId: sub.id)],
                                   folders: [top, sub], answering: .alertFirstButtonReturn)

            #expect(alert.informativeText.hasPrefix("1 Textbaustein in 1 Unterordner."))
            #expect(alert.buttons.map(\.title) == ["In »Alle« verschieben", "Alle löschen", "Abbrechen"])
            #expect(SnippetManager.shared.snippets.map(\.folderId) == [nil])  // verschoben, nicht gelöscht
        }

        @Test func emptySubfoldersAreMentioned() throws {
            let sub = SnippetFolder(name: "Alt", parentId: top.id)
            let alert = try delete(snippets: [], folders: [top, sub], answering: .alertSecondButtonReturn)
            #expect(alert.informativeText == "Der Ordner enthält keine Textbausteine. 1 Unterordner wird mitgelöscht.")
        }

        @Test func simpleCasesStaySimple() throws {
            var alert = try delete(snippets: [], folders: [top], answering: .alertSecondButtonReturn)
            #expect(alert.informativeText == "Der Ordner ist leer.")
            alert = try delete(snippets: [Snippet(trigger: "x#", expansion: "x", folderId: top.id)], folders: [top],
                               answering: .alertThirdButtonReturn)
            #expect(alert.informativeText == "1 Textbaustein ist in diesem Ordner.")
        }
    }
}
