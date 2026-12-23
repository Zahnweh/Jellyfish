import Cocoa
import Testing
@testable import Jellyfish

extension JellyfishTests {
    /// Befund 1: „Mit Team teilen“ ohne Team-Ordner ließ Ordner und Bausteine verschwinden.
    @Suite @MainActor struct ShareWithoutTeamFolder {
        @Test func sharingWithoutTeamFolderKeepsEverything() throws {
            let env = try TestEnvironment()
            defer { env.cleanUp() }
            let folder = SnippetFolder(name: "Kunden")
            try env.write(snippets: [Snippet(trigger: "k#", expansion: "x", folderId: folder.id)],
                          folders: [folder], to: env.personal)

            env.makeManager().toggleShared(folderId: folder.id)

            let restarted = env.makeManager()
            #expect(restarted.snippets.map(\.trigger) == ["k#"])
            #expect(restarted.folders.map(\.name) == ["Kunden"])
            #expect(restarted.folders.allSatisfy { !$0.isShared })
        }

        @Test func shareMenuItemStaysDisabledWithoutTeamFolder() throws {
            let env = TestEnvironment.shared
            env.fillShared(snippets: [], folders: [SnippetFolder(name: "Kunden")])
            let controller = FolderViewController()
            let window = hostWindow(controller)
            defer { window.close() }
            let outline = try #require(firstSubview(NSOutlineView.self, in: controller.view))
            outline.selectRowIndexes([1], byExtendingSelection: false)
            let menu = try rightClick(row: 1, in: outline)
            let item = try #require(menu.items.first { $0.title == "Mit Team teilen" })

            controller.menuNeedsUpdate(menu)
            menu.update()  // hier schaltet AppKit Einträge automatisch frei

            #expect(!item.isEnabled)
            #expect(menu.items.first { $0.title == "Umbenennen" }?.isEnabled == true)
        }
    }
}
