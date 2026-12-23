import Cocoa
import Testing
@testable import Jellyfish

extension JellyfishTests {
    /// Chips sind nur Darstellung: Gespeichert wird weiter die Textform, Zeichen für Zeichen.
    @Suite @MainActor struct Chips {
        nonisolated private static let letter = """
            {AUSWAHL:G1:Herr|Frau|Divers} Muster, {optional:G1:0,2:Anrede}geehrter {TT.MM.JJJJ}{/optional} \
            {optional:off:PS}Bis {RECHNUNG|+14|Tag|TT.MM.JJJJ}{/optional} {ZWISCHENABLAGE} {AUSWAHL:rot|blau}
            """

        private func editor(_ text: String) -> (ChipTextView, NSWindow) {
            let view = ChipTextView.make()
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            view.frame = NSRect(x: 0, y: 0, width: 600, height: 400)
            window.contentView?.addSubview(view)
            view.setText(text)
            return (view, window)
        }

        private func dropdown(_ view: ChipTextView) throws -> ChipAttachment {
            try #require(view.choices.first?.attachment)
        }

        @Test(arguments: [
            letter, "", "ohne Platzhalter", "{", "}", "{}", "{foo}", "{AUSWAHL:}", "{AUSWAHL:a|b", "{optional:x}offen",
            "{/optional}", "{optional:a}{optional:b}x{/optional}y{/optional}", "{optional:Text}{/optional}",
            "{AUSWAHL:1:a|b}", "{AUSWAHL:a||b|}", "{AUSWAHL:{TT.MM.JJJJ}|{RECHNUNG|+1|Tag|TT}|x}", "{RECHNUNG|x|Tag|TT}",
            "{RECHNUNG|0|Tag|TT}", "{optional:am {TT}. {MMMM}}{/optional}", "{{TT}}", "🎉{TT}👩‍👩‍👧{HH:MM}é\r\n{Q}", "\u{FFFC}{TT}\u{FFFC}",
            "{optional:G1:0:}x{/optional}", "{optional:G1::nie}x{/optional}", "{optional:}{/optional}",
        ])
        func showingATextNeverChangesIt(_ text: String) {
            let (view, window) = editor(text)
            defer { window.close() }
            #expect(view.rawText == text)
        }

        @Test func everyPlaceholderBecomesAChip() {
            let (view, window) = editor(Self.letter)
            defer { window.close() }
            #expect(!view.string.contains("{"))
            #expect(view.chips.count == 9)
            #expect(view.blocks.count == 2)
        }

        @Test func connectedPartsShareColorAndNumber() {
            let (view, window) = editor(Self.letter)
            defer { window.close() }
            let looks = view.chips.map { ChipAppearance($0.attachment.placeholder) }
            let group = looks.filter { $0.badge == 1 }
            #expect(group.count == 3)  // Auswahl, Anfang und Ende des abhängigen Blocks
            #expect(group.allSatisfy { $0.tint == ChipTint.group(1) })
            #expect(looks.filter { $0.badge == nil }.allSatisfy { $0.tint != ChipTint.group(1) })
        }

        @Test func clickingAChipReportsIt() throws {
            let (view, window) = editor("Hallo {AUSWAHL:rot|blau} Welt")
            defer { window.close() }
            var clicked: Placeholder?
            view.onChipClick = { chip, _ in clicked = chip.attachment.placeholder }
            let rect = view.rect(of: try #require(view.chips.first))
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try #require(NSEvent.mouseEvent(
                    with: type, location: view.convert(NSPoint(x: rect.midX, y: rect.midY), to: nil),
                    modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
                if type == .leftMouseDown { view.mouseDown(with: event) } else { view.mouseUp(with: event) }
            }
            #expect(clicked == .dropdown(options: ["rot", "blau"], groupId: nil))
        }

        @Test func removingAnOptionKeepsConditionsOnTheRightOptions() throws {
            let (view, window) = editor(Self.letter)
            defer { window.close() }
            let attachment = try dropdown(view)
            let block = try #require(view.dependentBlocks(of: 1).first)
            let model = ChoiceEditorModel(options: ["Herr", "Frau", "Divers"], groupId: 1,
                                          blocks: [(block, block.placeholder.optionalHeader!, "")])
            model.removeOption(model.options[1].id)
            model.move(model.options[1].id, by: -1)
            model.options[1].text = "Herrn"
            view.apply(try #require(model.result), to: attachment)
            #expect(view.rawText.hasPrefix("{AUSWAHL:G1:Divers|Herrn} Muster, {optional:G1:0,1:Anrede}geehrter"))

            model.blocks[0].visible = [model.options[0].id]
            let current = try dropdown(view)
            let again = try #require(view.dependentBlocks(of: 1).first)
            var edit = try #require(model.result)
            edit.blocks = [.init(attachment: again, label: "Anrede", visibleIndices: edit.blocks[0].visibleIndices)]
            view.apply(edit, to: current)
            #expect(view.rawText.contains("{optional:G1:0:Anrede}"))
        }

        @Test func synchronousDropdownsKeepTheSameOptions() throws {
            let (view, window) = editor("{AUSWAHL:G1:a|b} und {AUSWAHL:G1:a|b}, {AUSWAHL:a|b}")
            defer { window.close() }
            view.apply(ChoiceEdit(options: ["a", "c"]), to: try dropdown(view))
            #expect(view.rawText == "{AUSWAHL:G1:a|c} und {AUSWAHL:G1:a|c}, {AUSWAHL:a|b}")
        }

        @Test func addingAConditionNumbersTheDropdownAndIsOneUndoStep() throws {
            let text = "A {AUSWAHL:x|y} B {optional:G1:0:alt}t{/optional}"
            let (view, window) = editor(text)
            defer { window.close() }
            var edit = ChoiceEdit(options: ["x", "y"])
            edit.added = [.init(label: "Neu", content: "nur y", visibleIndices: [1])]
            view.apply(edit, to: try dropdown(view))
            // Gruppe 1 ist schon vergeben, auch wenn deren Auswahl fehlt.
            #expect(view.rawText == "A {AUSWAHL:G2:x|y}\n{optional:G2:1:Neu}nur y{/optional} B {optional:G1:0:alt}t{/optional}")
            view.undoManager?.undo()
            #expect(view.rawText == text)
            #expect(view.chips.count == 3)
        }

        @Test func deletingOneEndOfABlockDissolvesItAndUndoRestoresIt() throws {
            let text = "a {optional:Hinweis}Inhalt {TT}{/optional} b"
            let (view, window) = editor(text)
            defer { window.close() }
            view.remove(try #require(view.chips.last))
            #expect(view.rawText == "a Inhalt {TT} b")
            view.undoManager?.undo()
            #expect(view.rawText == text)
            #expect(view.blocks.count == 1)
            view.undoManager?.redo()
            #expect(view.rawText == "a Inhalt {TT} b")
        }

        @Test func typedPlaceholdersBecomeChips() {
            let (view, window) = editor("")
            defer { window.close() }
            for character in "am {TT.MM.JJJJ} da" { view.insertText(String(character), replacementRange: view.selectedRange()) }
            #expect(view.chips.count == 1)
            #expect(view.rawText == "am {TT.MM.JJJJ} da")
            #expect(view.textStorage?.attribute(.attachment, at: 5, effectiveRange: nil) == nil)
        }

        @Test func copyingYieldsTextAndPastingYieldsChips() {
            let (view, window) = editor("a {TT} {optional:x}y{/optional}")
            defer { window.close() }
            let board = NSPasteboard(name: NSPasteboard.Name("jellyfish-test-\(UUID().uuidString)"))
            defer { board.releaseGlobally() }
            view.selectAll(nil)
            _ = view.writeSelection(to: board, types: view.writablePasteboardTypes)
            #expect(board.string(forType: .string) == "a {TT} {optional:x}y{/optional}")

            view.setSelectedRange(NSRange(location: view.textStorage!.length, length: 0))
            _ = view.readSelection(from: board)
            #expect(view.rawText == "a {TT} {optional:x}y{/optional}a {TT} {optional:x}y{/optional}")
            #expect(view.blocks.count == 2)

            // Halb markierte Blöcke dürfen keine einzelnen Grenzen mitnehmen.
            view.setSelectedRange(NSRange(location: 0, length: 6))
            board.clearContents()
            _ = view.writeSelection(to: board, types: view.writablePasteboardTypes)
            #expect(board.string(forType: .string) == "a {TT} y")
        }

        @Test func wrappingTheSelectionKeepsFormattingAndChips() throws {
            let (view, window) = editor("")
            defer { window.close() }
            view.allowsFormatting = true
            let bold = NSFont.boldSystemFont(ofSize: 13)
            let text = NSMutableAttributedString(string: "eins {TT} drei", attributes: ChipTextView.plainAttributes)
            text.addAttribute(.font, value: bold, range: NSRange(location: 5, length: 4))
            view.setText(text)
            view.setSelectedRange(NSRange(location: 5, length: 1))
            #expect(view.canWrapSelection)
            view.apply(OptionalEdit(label: "Tag", rule: .checkbox(defaultOn: false), content: nil), to: nil)
            let raw = view.rawAttributedText
            #expect(raw.string == "eins {optional:off:Tag}{TT}{/optional} drei")
            #expect(raw.attribute(.attachment, at: 6, effectiveRange: nil) == nil)
            let position = (raw.string as NSString).range(of: "{TT}").location
            #expect(raw.attribute(.font, at: position, effectiveRange: nil) as? NSFont == bold)
        }

        @Test func blocksAreNeverNested() {
            let (view, window) = editor("{optional:a}innen{/optional} aussen")
            defer { window.close() }
            view.setSelectedRange(NSRange(location: 3, length: 0))
            view.insert(raw: "{optional:b}neu{/optional}")
            #expect(view.rawText == "{optional:a}innen{/optional}{optional:b}neu{/optional} aussen")
        }

        @Test func optionsWithTimesSurviveSaving() throws {
            let (view, window) = editor("")
            defer { window.close() }
            view.apply(ChoiceEdit(options: ["10:00 Uhr", "11:00 Uhr"]), to: nil)
            #expect(DropdownPlaceholder.parse(in: view.rawText).first?.options == ["10:00 Uhr", "11:00 Uhr"])
        }

        /// Erst beim Einfügen wird aus {HH:MM} etwas wie "09:55", das wie eine Gruppennummer aussieht.
        @Test(arguments: ["{HH:MM} Uhr", "{HH}:00 Uhr", "{RECHNUNG|+1|Stunde|HH:MM}", "{KW}: Kalenderwoche"])
        func optionsStartingWithTheCurrentTimeStayComplete(_ option: String) throws {
            let (view, window) = editor("")
            defer { window.close() }
            view.apply(ChoiceEdit(options: [option, "später"]), to: nil)
            let now = Date()
            func resolve(_ text: String) -> String { DateArithmetic.resolve(in: DatePlaceholder.resolve(in: text, at: now), at: now) }
            #expect(DropdownPlaceholder.parse(in: resolve(view.rawText)).first?.options == [resolve(option), "später"])
        }

        @Test func specialCharactersCannotBreakThePlaceholder() throws {
            let model = ChoiceEditorModel(options: ["a|b", "{c}", "{TT.MM.JJJJ}", "  "])
            #expect(try #require(model.result).options == ["a/b", "(c)", "{TT.MM.JJJJ}"])
        }

        @Test func listPreviewShowsNoBraces() {
            #expect(PlaceholderParser.readable("Hallo {AUSWAHL:Herr|Frau} {optional:x}Test{/optional}") == "Hallo Herr/Frau Test")
        }

        // MARK: Auflösen beim Einfügen

        @Test func equalPlaceholdersAreAnsweredIndependently() {
            let text = "{AUSWAHL:a|b} {AUSWAHL:a|b} {optional:x}1{/optional}{optional:x}1{/optional}"
            let chosen = DropdownPlaceholder.resolve(text: text, selections: ["b", "a"])
            #expect(OptionalPlaceholder.resolve(text: chosen, included: [1]) == "b a 1")

            let formatted = NSMutableAttributedString(string: text)
            DropdownPlaceholder.resolve(in: formatted, selections: ["b", "a"])
            OptionalPlaceholder.resolve(in: formatted, included: [0])
            #expect(formatted.string == "b a 1")
        }

        @Test func formattedBlocksWithoutContentInsertTheirLabel() {
            let formatted = NSMutableAttributedString(string: "A {optional:off:Gruß 👋}{/optional} {optional:x}é👋{/optional} B")
            OptionalPlaceholder.resolve(in: formatted, included: [0, 1])
            #expect(formatted.string == "A Gruß 👋 é👋 B")
        }

        @Test func fillWindowShowsNoRawPlaceholders() throws {
            let panel = SnippetPreviewWindowController.shared.prepare(expansion: Self.letter) { _, _ in }
            defer { panel.close() }
            let content = try #require(panel.contentView)
            let preview = try #require(firstSubview(NSTextView.self, in: content))
            #expect(!preview.string.contains("{"))
            // "Herr" hat einen bedingten Text, also steht nur dieser da.
            #expect(preview.string.hasPrefix(" Muster, geehrter "))
        }
    }
}
