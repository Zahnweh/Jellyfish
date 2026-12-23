import Cocoa
import Testing
@testable import Jellyfish

extension JellyfishTests {
    /// Befund 5: Das Kontextmenü wirkte auf den markierten statt auf den angeklickten Eintrag.
    @Suite @MainActor struct ContextMenu {
        private func list(_ triggers: [String]) throws -> (SnippetListViewController, NSTableView, NSWindow) {
            TestEnvironment.shared.fillShared(snippets: triggers.map { Snippet(trigger: $0, expansion: $0) }, folders: [])
            let controller = SnippetListViewController()
            let window = hostWindow(controller)
            return (controller, try #require(firstSubview(NSTableView.self, in: controller.view)), window)
        }

        private var triggers: [String] { SnippetManager.shared.snippets.map(\.trigger) }

        @Test func deletingRemovesTheClickedSnippetAndKeepsTheSelection() throws {
            let (controller, table, window) = try list(["apfel#", "birne#", "clown#"])
            defer { window.close() }
            var questions: [String] = []
            controller.presentAlert = { alert, _, answer in
                questions.append(alert.messageText)
                answer(.alertFirstButtonReturn)
            }
            table.selectRowIndexes([1], byExtendingSelection: false)

            try choose("Löschen", in: rightClick(row: 0, in: table))

            #expect(triggers == ["birne#", "clown#"])
            #expect(controller.selectedSnippet?.trigger == "birne#")
            #expect(questions == ["Textbaustein „apfel#“ löschen?"])
        }

        @Test func cancellingTheQuestionDeletesNothing() throws {
            let (controller, table, window) = try list(["apfel#", "birne#"])
            defer { window.close() }
            controller.presentAlert = { _, _, answer in answer(.alertSecondButtonReturn) }
            table.selectRowIndexes([0], byExtendingSelection: false)

            try choose("Löschen", in: rightClick(row: 0, in: table))

            #expect(triggers == ["apfel#", "birne#"])
        }

        @Test func minusButtonDeletesTheSelectedSnippet() throws {
            let (controller, table, window) = try list(["apfel#", "birne#"])
            defer { window.close() }
            controller.presentAlert = { _, _, answer in answer(.alertFirstButtonReturn) }
            table.selectRowIndexes([1], byExtendingSelection: false)
            _ = try rightClick(row: 0, in: table)  // Menü geöffnet und wieder geschlossen
            let action = try #require(table.menu?.items.last?.action)

            NSApplication.shared.sendAction(action, to: controller, from: NSButton())

            #expect(triggers == ["apfel#"])
            #expect(controller.selectedSnippet == nil)
        }

        @Test func duplicatingCopiesTheClickedSnippet() throws {
            let (controller, table, window) = try list(["apfel#", "birne#"])
            defer { window.close() }
            table.selectRowIndexes([0], byExtendingSelection: false)

            try choose("Duplizieren", in: rightClick(row: 1, in: table))

            #expect(SnippetManager.shared.snippets.map(\.expansion) == ["apfel#", "birne#", "birne#"])
            #expect(controller.selectedSnippet?.id == SnippetManager.shared.snippets.last?.id)
        }

        @Test func folderMenuActsOnTheClickedFolder() throws {
            let a = SnippetFolder(name: "A"), b = SnippetFolder(name: "B")
            TestEnvironment.shared.fillShared(snippets: [], folders: [a, b])
            let controller = FolderViewController()
            let window = hostWindow(controller)
            defer { window.close() }
            let outline = try #require(firstSubview(NSOutlineView.self, in: controller.view))
            controller.presentAlert = { _, _, answer in answer(.alertFirstButtonReturn) }
            outline.selectRowIndexes([1], byExtendingSelection: false)

            let menu = try rightClick(row: 2, in: outline)
            controller.menuNeedsUpdate(menu)
            try choose("Löschen", in: menu)

            #expect(SnippetManager.shared.folders.map(\.name) == ["A"])
            // „Alle“ (Zeile 0) lässt sich nicht löschen, auch wenn ein Ordner markiert ist
            outline.selectRowIndexes([1], byExtendingSelection: false)
            let allMenu = try rightClick(row: 0, in: outline)
            controller.menuNeedsUpdate(allMenu)
            #expect(allMenu.items.allSatisfy { !$0.isEnabled })
        }
    }
}
