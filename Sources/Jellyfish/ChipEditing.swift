import Foundation
import AppKit

/// Auswahl im Text, von der ein optionaler Block abhängen kann.
struct ChoiceRef: Identifiable {
    let id: Int
    let attachment: ChipAttachment
    let options: [String]
    let groupId: Int?
}

/// Ergebnis des Auswahl-Editors.
struct ChoiceEdit {
    struct ExistingBlock {
        let attachment: ChipAttachment
        var label: String
        var visibleIndices: Set<Int>
    }

    struct NewBlock {
        var label: String
        var content: String
        var visibleIndices: Set<Int>
    }

    var options: [String]
    var blocks: [ExistingBlock] = []
    var removed: [ChipAttachment] = []
    var added: [NewBlock] = []
}

/// Ergebnis des Editors für optionale Blöcke.
struct OptionalEdit {
    enum Rule {
        case checkbox(defaultOn: Bool)
        case choice(ChoiceRef, visibleIndices: Set<Int>)
        /// Verweist auf eine Auswahl, die es im Text nicht mehr gibt.
        case unchanged
    }

    var label: String
    var rule: Rule
    /// Nur bei neuen Blöcken. `nil`: Der markierte Text wird zum Block.
    var content: String?
}

extension ChipTextView {
    /// Jede Auswahl im Text; synchrone Auswahlen derselben Gruppe zählen einmal.
    var choices: [ChoiceRef] {
        var seen: Set<Int> = []
        var result: [ChoiceRef] = []
        for chip in chips {
            guard case .dropdown(let options, let group) = chip.attachment.placeholder else { continue }
            if let group, !seen.insert(group).inserted { continue }
            result.append(ChoiceRef(id: result.count, attachment: chip.attachment, options: options, groupId: group))
        }
        return result
    }

    /// Anfangs-Chips aller Blöcke, die von dieser Gruppe abhängen.
    func dependentBlocks(of group: Int?) -> [ChipAttachment] {
        guard let group else { return [] }
        return chips.map(\.attachment).filter { $0.placeholder.groupId == group && $0.placeholder.optionalHeader != nil && !$0.isEnd }
    }

    /// Lesbarer Inhalt eines Blocks, für Vorschauen.
    func content(of start: ChipAttachment) -> String {
        guard let block = blocks.first(where: { $0.start === start }) else {
            return PlaceholderParser.readable(start.placeholder.optionalHeader?.label ?? "")
        }
        return PlaceholderParser.readable(rawText(in: block.contentRange).string)
    }

    // MARK: Einzelne Chips ersetzen

    func replace(_ attachment: ChipAttachment, with placeholder: Placeholder) {
        apply(edits(replacing: attachment, with: placeholder))
    }

    private func edits(replacing attachment: ChipAttachment, with placeholder: Placeholder) -> [Edit] {
        guard attachment.placeholder != placeholder,
              let chip = chips.first(where: { $0.attachment === attachment }) else { return [] }
        return [Edit(range: chip.range, text: chipText(placeholder, pairID: attachment.pairID, like: chip.index))]
    }

    /// Ändert den Kopf eines Blocks an beiden Enden.
    private func edits(settingHeader header: OptionalHeader, of attachment: ChipAttachment) -> [Edit] {
        guard let block = blocks.first(where: { $0.start === attachment || $0.end === attachment }) else {
            return edits(replacing: attachment, with: .optionalInline(header))
        }
        return edits(replacing: block.start, with: .optionalStart(header))
            + edits(replacing: block.end, with: .optionalEnd(header))
    }

    // MARK: Auswahl

    func apply(_ edit: ChoiceEdit, to attachment: ChipAttachment?) {
        let options = edit.options
        var oldOptions: [String] = []
        var group: Int?
        if let attachment, case .dropdown(let old, let oldGroup) = attachment.placeholder {
            oldOptions = old
            group = oldGroup
        }
        if group == nil, !edit.added.isEmpty || DropdownPlaceholder.needsGroup(options) { group = nextFreeGroup }

        let newBlocks = edit.added.map { block in
            let header = OptionalHeader(label: block.label,
                                        binding: GroupBinding(groupId: group ?? 1, includedIndices: block.visibleIndices))
            return "\n" + Self.blockText(header, content: block.content)
        }.joined()

        guard let attachment, let chip = chips.first(where: { $0.attachment === attachment }) else {
            // Der Chip kann inzwischen gelöscht sein. Dann gibt es nichts zu ändern.
            if attachment == nil { insert(raw: DropdownPlaceholder.make(options: options, groupId: group) + newBlocks) }
            return
        }

        // Auswahlen einer Gruppe laufen synchron und müssen dieselben Optionen behalten.
        let new = Placeholder.dropdown(options: options, groupId: group)
        var edits: [Edit] = chips.filter {
            guard case .dropdown(let other, let otherGroup) = $0.attachment.placeholder else { return false }
            return $0.attachment === attachment || (group != nil && otherGroup == group && other == oldOptions)
        }.flatMap { self.edits(replacing: $0.attachment, with: new) }

        for block in edit.blocks {
            guard let group else { break }
            edits += self.edits(settingHeader: OptionalHeader(
                label: block.label, binding: GroupBinding(groupId: group, includedIndices: block.visibleIndices)),
                of: block.attachment)
        }
        for removed in edit.removed {
            if let range = blocks.first(where: { $0.start === removed })?.range
                ?? chips.first(where: { $0.attachment === removed })?.range {
                edits.append(Edit(range: range, text: NSAttributedString()))
            }
        }
        if !newBlocks.isEmpty {
            let kept = edit.blocks.map(\.attachment)
            let last = blocks.last { block in kept.contains { $0 === block.start } }.map { NSMaxRange($0.range) }
            let position = blockInsertionRange(for: NSRange(location: max(last ?? 0, NSMaxRange(chip.range)), length: 0))
            edits.append(Edit(range: position, text: Self.chipped(
                NSAttributedString(string: newBlocks, attributes: Self.plainAttributes))))
        }
        apply(edits)
    }

    // MARK: Optionale Blöcke

    func apply(_ edit: OptionalEdit, to attachment: ChipAttachment?) {
        var header = OptionalHeader(label: edit.label)
        var edits: [Edit] = []
        switch edit.rule {
        case .checkbox(let defaultOn):
            header.defaultEnabled = defaultOn
        case .choice(let choice, let indices):
            let group = choice.groupId ?? nextFreeGroup
            header.binding = GroupBinding(groupId: group, includedIndices: indices)
            edits = self.edits(replacing: choice.attachment, with: .dropdown(options: choice.options, groupId: group))
        case .unchanged:
            header.binding = attachment?.placeholder.optionalHeader?.binding
        }

        if let attachment {
            apply(edits + self.edits(settingHeader: header, of: attachment))
        } else {
            undoManager?.beginUndoGrouping()
            // Erst die Auswahl nummerieren: Das ersetzt nur einen Chip und verschiebt den Cursor nicht.
            let selection = selectedRange()
            apply(edits)
            setSelectedRange(selection)
            if let content = edit.content {
                insert(raw: Self.blockText(header, content: content))
            } else {
                wrapSelection(in: header)
            }
            undoManager?.endUndoGrouping()
        }
    }

    /// Textform eines neuen Blocks. Ein Block im Block würde beim Einfügen nicht aufgelöst.
    static func blockText(_ header: OptionalHeader, content: String) -> String {
        let clean = content.replacingOccurrences(of: OptionalPlaceholder.closeTag, with: "")
            .replacingOccurrences(of: OptionalPlaceholder.openPrefix, with: "(")
        return OptionalPlaceholder.openPrefix + header.rawValue + "}" + clean + OptionalPlaceholder.closeTag
    }

    /// Kurze Beschriftung aus dem Inhalt, falls keine eingegeben wurde.
    static func defaultLabel(for content: String) -> String {
        let line = PlaceholderParser.readable(content).split(separator: "\n").first.map(String.init) ?? "Optional"
        return PlaceholderParser.sanitized(line.count > 40 ? line.prefix(38) + "…" : line)
    }
}
