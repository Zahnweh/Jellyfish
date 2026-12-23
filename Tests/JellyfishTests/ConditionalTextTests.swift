import Cocoa
import Testing
@testable import Jellyfish

extension JellyfishTests {
    /// Hat die gewählte Option einen bedingten Text, wird nur dieser eingefügt.
    @MainActor struct ConditionalTextTests {
        /// Füllt das Fenster aus wie ein Nutzer und liefert den eingefügten Text, schlicht und formatiert.
        private func insert(_ text: String, choosing option: Int = 0) async throws -> (plain: String, formatted: String, preview: String) {
            var inserted: (String, String)?
            let panel = SnippetPreviewWindowController.shared.prepare(
                expansion: text, rtfAttrStr: NSMutableAttributedString(string: text)
            ) { inserted = ($0, $1?.string ?? "") }
            defer { panel.close() }
            let content = try #require(panel.contentView)
            if option > 0 {
                let popup = try #require(firstSubview(SelectButton.self, in: content))
                popup.selectItem(at: option)
                NSApplication.shared.sendAction(try #require(popup.action), to: popup.target, from: popup)
            }
            let preview = try #require(firstSubview(NSTextView.self, in: content)).string
            let button = try #require(buttons(in: content).first { $0.keyEquivalent == "\r" })
            NSApplication.shared.sendAction(try #require(button.action), to: button.target, from: button)
            try await pump(0.3)
            let result = try #require(inserted)
            return (result.0, result.1, preview)
        }

        private func buttons(in view: NSView) -> [NSButton] {
            ((view as? NSButton).map { [$0] } ?? []) + view.subviews.flatMap(buttons)
        }

        @Test("Der Name der Option wird nicht mit eingefügt, leere Zeilen bleiben nicht zurück", arguments: [
            (0, "Kontakt:\nvertrieb@firma.de"), (1, "Kontakt:\nsupport@firma.de"),
        ])
        func insertsOnlyTheConditionalText(option: Int, expected: String) async throws {
            let result = try await insert("""
                Kontakt:
                {AUSWAHL:G1:Vertrieb|Support}
                {optional:G1:0:V}vertrieb@firma.de{/optional}
                {optional:G1:1:S}support@firma.de{/optional}
                """, choosing: option)
            #expect(result.plain == expected)
            #expect(result.formatted == expected)
            #expect(!result.preview.contains("Vertrieb") && !result.preview.contains("Support"))
        }

        @Test("Eine Option ohne bedingten Text wird selbst eingefügt", arguments: [
            (0, "Prüfe\nalles\n\nEnde"), (1, "Prüfe\nDatei A\nDatei B\nEnde"),
        ])
        func optionWithoutConditionalText(option: Int, expected: String) async throws {
            let result = try await insert(
                "Prüfe\n{AUSWAHL:G1:alles|Dateien}\n{optional:G1:1:D}Datei A\nDatei B{/optional}\nEnde", choosing: option)
            #expect(result.plain == expected)
            #expect(result.formatted == expected)
            #expect(result.preview.contains("alles") == (option == 0))
            #expect(!result.preview.contains("Dateien"))
        }

        @Test("Auswahlen ohne bedingte Texte bleiben, wie sie sind")
        func plainChoices() async throws {
            let result = try await insert("{AUSWAHL:G1:Herr|Frau} {AUSWAHL:x|y} {optional:G2:0:l}t{/optional}", choosing: 1)
            #expect(result.plain.hasPrefix("Frau x"))
        }

        @Test("In einer Zeile mit anderem Text bleibt die Zeile stehen")
        func inlineChoice() async throws {
            let text = "a {AUSWAHL:G1:x|y}b\r\n{optional:G1:1:l}c{/optional}\r\nd"
            #expect(try await insert(text).plain == "a xb\r\n\r\nd")
            #expect(try await insert(text, choosing: 1).plain == "a b\r\nc\r\nd")
        }
    }
}
