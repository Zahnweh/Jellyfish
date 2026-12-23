import Cocoa
import Testing
@testable import Jellyfish

extension JellyfishTests {
    /// Speichert jemand anderes, lädt die Oberfläche neu. Der offene Baustein darf davon nichts merken.
    @Suite @MainActor struct OpenSnippet {
        private let environment = TestEnvironment.shared

        private func open(_ snippets: [Snippet], folder: SnippetFolder) throws -> (SnippetEditorWindowController, ChipTextView) {
            environment.fillShared(snippets: snippets, folders: [folder])
            let controller = SnippetEditorWindowController()
            controller.buildWindow()
            let content = try #require(controller.window?.contentView)
            content.layoutSubtreeIfNeeded()
            if snippets[0].folderId != nil {
                try #require(firstSubview(NSOutlineView.self, in: content)).selectRowIndexes([1], byExtendingSelection: false)
            } else {
                controller.folderSelectionChanged()
            }
            return (controller, controller.editorVC.textView)
        }

        private func type(_ text: String, in view: ChipTextView) {
            view.insertText(text, replacementRange: view.selectedRange())
        }

        /// Schreibt die Dateien wie ein anderer Rechner und wartet, bis die Oberfläche es übernommen hat.
        private func saveElsewhere(_ snippets: [Snippet], folder: SnippetFolder) async throws {
            try await pump(1.1)
            try environment.write(snippets: snippets, folders: [folder], to: environment.personal)
            try await pump(1.5)
            #expect(SnippetManager.shared.snippets == snippets)
        }

        @Test(arguments: [false, true]) func typingContinuesWhereItWas(inFolder: Bool) async throws {
            let folder = SnippetFolder(name: "Ordner")
            let mine = Snippet(trigger: "a#", expansion: "alt", folderId: inFolder ? folder.id : nil)
            var other = Snippet(trigger: "b#", expansion: "b", folderId: inFolder ? folder.id : nil)
            let (controller, view) = try open([mine, other], folder: folder)
            defer { controller.window?.close() }
            #expect(view.rawText == "alt")
            view.setSelectedRange(NSRange(location: 3, length: 0))
            type("1", in: view)

            other.expansion = "von jemand anderem"
            try await saveElsewhere([SnippetManager.shared.snippets[0], other], folder: folder)

            type("2", in: view)
            #expect(view.rawText == "alt12")
            #expect(SnippetManager.shared.snippets.map(\.expansion) == ["alt12", "von jemand anderem"])
        }

        @Test func changesToTheOpenSnippetAppearAndAreKept() async throws {
            let folder = SnippetFolder(name: "Ordner")
            var snippet = Snippet(trigger: "a#", expansion: "Hallo")
            let (controller, view) = try open([snippet], folder: folder)
            defer { controller.window?.close() }
            view.setSelectedRange(NSRange(location: 5, length: 0))

            snippet.expansion = "Hallo zusammen"
            try await saveElsewhere([snippet], folder: folder)

            #expect(view.rawText == "Hallo zusammen")
            type(",", in: view)
            #expect(SnippetManager.shared.snippets[0].expansion == "Hallo, zusammen")
        }

        @Test func aSnippetDeletedElsewhereCloses() async throws {
            let folder = SnippetFolder(name: "Ordner")
            let snippets = [Snippet(trigger: "a#", expansion: "eins"), Snippet(trigger: "b#", expansion: "zwei")]
            let (controller, view) = try open(snippets, folder: folder)
            defer { controller.window?.close() }

            try await saveElsewhere([snippets[1]], folder: folder)

            #expect(view.rawText != "eins")
            #expect(SnippetManager.shared.snippets == [snippets[1]])
        }
    }
}
