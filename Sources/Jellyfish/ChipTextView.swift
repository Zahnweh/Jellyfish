import Cocoa

// MARK: - Chip im Text

/// Steht im Text für genau einen Platzhalter und merkt sich dessen Textform unverändert.
final class ChipAttachment: NSTextAttachment {
    let placeholder: Placeholder
    let rawText: String
    /// Gleich bei Anfang und Ende eines optionalen Blocks.
    let pairID: UUID?

    init(_ placeholder: Placeholder, rawText: String? = nil, pairID: UUID? = nil) {
        self.placeholder = placeholder
        self.rawText = rawText ?? placeholder.rawValue
        self.pairID = pairID
        super.init(data: nil, ofType: nil)
        attachmentCell = ChipCell(attachment: self)
    }

    required init?(coder: NSCoder) { fatalError("Chips werden nur als Text gespeichert") }

    /// Chips mit derselben Familie gehören zusammen und leuchten gemeinsam auf.
    enum Family: Hashable {
        case group(Int)
        case block(UUID)
        case single(ObjectIdentifier)
    }

    var family: Family {
        if let group = placeholder.groupId { return .group(group) }
        if let pairID { return .block(pairID) }
        return .single(ObjectIdentifier(self))
    }

    var isEnd: Bool { if case .optionalEnd = placeholder { return true } else { return false } }
    var isStart: Bool { if case .optionalStart = placeholder { return true } else { return false } }
}

private final class ChipCell: NSTextAttachmentCell {
    static let height: CGFloat = 20
    private static let font = NSFont.systemFont(ofSize: 12, weight: .medium)
    private static let iconSize: CGFloat = 12
    private static let badgeSize: CGFloat = 14
    private static let margin: CGFloat = 2.5

    private unowned let chip: ChipAttachment
    /// Optionen der zugehörigen Auswahl, vom Text-View gesetzt.
    var options: [String]? { didSet { if options != oldValue { look = ChipAppearance(chip.placeholder, options: options) } } }
    private(set) var look: ChipAppearance

    init(attachment: ChipAttachment) {
        chip = attachment
        look = ChipAppearance(attachment.placeholder)
        super.init(textCell: "")
    }

    required init(coder: NSCoder) { fatalError() }

    private var titleWidth: CGFloat {
        ceil((look.title as NSString).size(withAttributes: [.font: Self.font]).width)
    }

    private var leading: CGFloat {
        var x: CGFloat = look.badge == nil ? 8 : 4
        if look.badge != nil { x += Self.badgeSize + 4 }
        if look.icon != nil { x += Self.iconSize + 4 }
        return x
    }

    override func cellSize() -> NSSize {
        NSSize(width: leading + titleWidth + 9 + Self.margin * 2, height: Self.height)
    }

    override func cellBaselineOffset() -> NSPoint { NSPoint(x: 0, y: -5.5) }

    override func cellFrame(for textContainer: NSTextContainer, proposedLineFragment lineFrag: NSRect,
                            glyphPosition position: NSPoint, characterIndex charIndex: Int) -> NSRect {
        var size = cellSize()
        size.width = min(size.width, max(60, textContainer.size.width - 2 * textContainer.lineFragmentPadding))
        return NSRect(origin: cellBaselineOffset(), size: size)
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView?, characterIndex: Int,
                       layoutManager: NSLayoutManager) {
        let textView = controlView as? ChipTextView
        let isSelected = textView?.selectedRanges.contains { NSLocationInRange(characterIndex, $0.rangeValue) } ?? false
        let isActive = isSelected || textView?.highlightedFamily == chip.family
        draw(in: cellFrame, isActive: isActive)
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView?) {
        draw(in: cellFrame, isActive: false)
    }

    private func draw(in cellFrame: NSRect, isActive: Bool) {
        let frame = cellFrame.insetBy(dx: Self.margin, dy: 0.5)
        let pill = NSBezierPath(roundedRect: frame.insetBy(dx: 0.5, dy: 0.5),
                                xRadius: frame.height / 2, yRadius: frame.height / 2)
        look.tint.fill(isActive ? 0.30 : 0.15).setFill()
        pill.fill()
        (isActive ? look.tint.text : look.tint.border).setStroke()
        pill.lineWidth = 1
        pill.stroke()

        var x = frame.minX + (look.badge == nil ? 8 : 4)
        if let badge = look.badge {
            let circle = NSRect(x: x, y: frame.midY - Self.badgeSize / 2, width: Self.badgeSize, height: Self.badgeSize)
            look.tint.text.setFill()
            NSBezierPath(ovalIn: circle).fill()
            let number = NSAttributedString(string: "\(badge)", attributes: [
                .font: NSFont.systemFont(ofSize: badge > 9 ? 8 : 9.5, weight: .bold),
                .foregroundColor: Theme.canvas,
            ])
            let size = number.size()
            number.draw(at: NSPoint(x: circle.midX - size.width / 2, y: circle.midY - size.height / 2))
            x += Self.badgeSize + 4
        }
        if let icon = look.icon {
            icon.tinted(look.tint.text, size: Self.iconSize, strokeWidth: 2.25)
                .draw(in: NSRect(x: x, y: frame.midY - Self.iconSize / 2, width: Self.iconSize, height: Self.iconSize),
                      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            x += Self.iconSize + 4
        }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let title = NSAttributedString(string: look.title, attributes: [
            .font: Self.font, .foregroundColor: look.tint.text, .paragraphStyle: style,
        ])
        let height = ceil(title.size().height)
        title.draw(with: NSRect(x: x, y: frame.midY - height / 2, width: frame.maxX - 7 - x, height: height),
                   options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
}

// MARK: - Layout: verbindet Anfang und Ende eines Blocks mit einer Fläche

private final class ChipLayoutManager: NSLayoutManager, NSLayoutManagerDelegate {
    override init() {
        super.init()
        delegate = self
    }

    required init?(coder: NSCoder) { fatalError() }

    func layoutManager(_ layoutManager: NSLayoutManager, lineSpacingAfterGlyphAt glyphIndex: Int,
                       withProposedLineFragmentRect rect: NSRect) -> CGFloat { 5 }

    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        if let textView = firstTextView as? ChipTextView, let container = textView.textContainer {
            for block in textView.blocks {
                let glyphs = glyphRange(forCharacterRange: block.range, actualCharacterRange: nil)
                guard NSIntersectionRange(glyphs, glyphsToShow).length > 0 else { continue }
                let isActive = textView.highlightedFamily == block.start.family
                ChipAppearance(block.start.placeholder).tint.fill(isActive ? 0.16 : 0.08).setFill()
                enumerateLineFragments(forGlyphRange: glyphs) { line, _, _, lineGlyphs, _ in
                    let visible = NSIntersectionRange(lineGlyphs, glyphs)
                    let used = self.boundingRect(forGlyphRange: visible, in: container)
                    guard used.width > 2 else { return }
                    let rect = NSRect(x: used.minX, y: line.minY, width: used.width, height: ChipCell.height)
                        .offsetBy(dx: origin.x, dy: origin.y + max(0, (line.height - 5 - ChipCell.height) / 2))
                    NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10).fill()
                }
            }
        }
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
    }
}

// MARK: - Text-View

/// Textfeld, das Platzhalter als Chips zeigt. Nach außen gibt es nur die Textform:
/// hinein über `setText`, heraus über `rawText` und `rawAttributedText`.
final class ChipTextView: NSTextView {
    struct Chip {
        let index: Int
        let attachment: ChipAttachment
        var range: NSRange { NSRange(location: index, length: 1) }
    }

    struct Block {
        let start: ChipAttachment
        let end: ChipAttachment
        /// Einschließlich der beiden Chips.
        let range: NSRange
        var contentRange: NSRange { NSRange(location: range.location + 1, length: range.length - 2) }
    }

    /// Klick auf einen Chip, mit seiner Fläche in Koordinaten dieser Ansicht.
    var onChipClick: ((Chip, NSRect) -> Void)?
    var onChipsChange: (() -> Void)?

    /// Reiner Text nimmt beim Einsetzen keine Formatierung an.
    var allowsFormatting = false {
        didSet { typingAttributes = Self.plainAttributes }
    }

    private(set) var chips: [Chip] = []
    private(set) var blocks: [Block] = []
    /// Unterdrückt Meldungen über Zwischenstände, während Text in Chips verwandelt wird.
    private(set) var isNormalizing = false
    private var ownedStorage: NSTextStorage?
    private var pressedChip: (chip: Chip, event: NSEvent)?

    var highlightedFamily: ChipAttachment.Family? {
        didSet { if highlightedFamily != oldValue { needsDisplay = true } }
    }

    static let plainAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 13),
        .foregroundColor: NSColor.labelColor,
    ]

    static func make() -> ChipTextView {
        let storage = NSTextStorage()
        let layout = ChipLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layout.addTextContainer(container)

        let view = ChipTextView(frame: .zero, textContainer: container)
        view.ownedStorage = storage
        // Chips sind Attribute. Ohne Rich Text gingen sie beim Widerrufen verloren.
        view.isRichText = true
        view.importsGraphics = false
        view.usesFontPanel = false
        view.allowsUndo = true
        view.drawsBackground = false
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.autoresizingMask = [.width]
        view.textContainerInset = NSSize(width: 12, height: 14)
        view.typingAttributes = plainAttributes
        view.insertionPointColor = Theme.accent
        return view
    }

    // MARK: Inhalt

    func setText(_ text: NSAttributedString) {
        undoManager?.removeAllActions(withTarget: self)
        breakUndoCoalescing()
        textStorage?.setAttributedString(Self.chipped(text))
        undoManager?.removeAllActions(withTarget: textStorage as Any)
        typingAttributes = Self.plainAttributes
        setSelectedRange(NSRange(location: 0, length: 0))
        highlightedFamily = nil
        refreshChips()
        scroll(.zero)
    }

    func setText(_ text: String) {
        setText(NSAttributedString(string: text, attributes: Self.plainAttributes))
    }

    var rawText: String { rawAttributedText.string }

    var rawAttributedText: NSAttributedString {
        rawText(in: NSRange(location: 0, length: textStorage?.length ?? 0))
    }

    /// Textform eines Ausschnitts. Beim Kopieren bleiben Blockgrenzen weg, deren Gegenstück fehlt.
    func rawText(in range: NSRange, completeBlocksOnly: Bool = false) -> NSAttributedString {
        guard let storage = textStorage else { return NSAttributedString() }
        let result = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: range))
        for chip in chips.reversed() where NSLocationInRange(chip.index, range) {
            let local = NSRange(location: chip.index - range.location, length: 1)
            var raw = chip.attachment.rawText
            if completeBlocksOnly, let pair = chip.attachment.pairID,
               let block = blocks.first(where: { $0.start.pairID == pair }),
               NSIntersectionRange(block.range, range).length < block.range.length {
                raw = ""
            }
            result.removeAttribute(.attachment, range: local)
            result.replaceCharacters(in: local, with: raw)
        }
        return result
    }

    static func chipped(_ text: NSAttributedString) -> NSAttributedString {
        let result = NSMutableAttributedString(attributedString: text)
        for token in PlaceholderParser.tokens(in: text.string).reversed() {
            let raw = (text.string as NSString).substring(with: token.range)
            let chip = ChipAttachment(token.placeholder, rawText: raw, pairID: token.pairID)
            var attributes = text.attributes(at: token.range.location, effectiveRange: nil)
            attributes[.attachment] = chip
            result.replaceCharacters(in: token.range, with: NSAttributedString(string: "\u{FFFC}", attributes: attributes))
        }
        return result
    }

    private func refreshChips() {
        guard let storage = textStorage else { return }
        chips = []
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
            guard let attachment = value as? ChipAttachment else { return }
            chips.append(Chip(index: range.location, attachment: attachment))
        }
        blocks = []
        var open: Chip?
        for chip in chips {
            if chip.attachment.isStart { open = chip }
            if chip.attachment.isEnd, let start = open, start.attachment.pairID == chip.attachment.pairID {
                blocks.append(Block(start: start.attachment, end: chip.attachment,
                                    range: NSRange(location: start.index, length: chip.index - start.index + 1)))
                open = nil
            }
        }
        let groups = groupOptions
        for chip in chips {
            guard let cell = chip.attachment.attachmentCell as? ChipCell,
                  let group = chip.attachment.placeholder.groupId, cell.options != groups[group] else { continue }
            cell.options = groups[group]
            layoutManager?.invalidateLayout(forCharacterRange: chip.range, actualCharacterRange: nil)
        }
        needsDisplay = true
        onChipsChange?()
    }

    // MARK: Gruppen

    /// Optionen je Gruppe, aus der ersten Auswahl mit dieser Nummer.
    var groupOptions: [Int: [String]] {
        var result: [Int: [String]] = [:]
        for chip in chips {
            if case .dropdown(let options, let group?) = chip.attachment.placeholder, result[group] == nil {
                result[group] = options
            }
        }
        return result
    }

    var nextFreeGroup: Int {
        let used = Set(chips.compactMap(\.attachment.placeholder.groupId))
        return (1...).first { !used.contains($0) }!
    }

    // MARK: Änderungen

    struct Edit {
        let range: NSRange
        let text: NSAttributedString
    }

    func chipText(_ placeholder: Placeholder, pairID: UUID? = nil, like index: Int? = nil) -> NSAttributedString {
        var attributes = index.flatMap { index in
            textStorage.flatMap { index < $0.length ? $0.attributes(at: index, effectiveRange: nil) : nil }
        } ?? typingAttributes
        attributes[.attachment] = ChipAttachment(placeholder, pairID: pairID)
        return NSAttributedString(string: "\u{FFFC}", attributes: attributes)
    }

    /// Führt mehrere Änderungen als einen einzigen widerrufbaren Schritt aus.
    @discardableResult
    func apply(_ edits: [Edit]) -> Bool {
        guard let storage = textStorage, !edits.isEmpty else { return false }
        let sorted = edits.enumerated().sorted {
            ($0.element.range.location, $0.offset) < ($1.element.range.location, $1.offset)
        }.map(\.element)
        breakUndoCoalescing()
        guard shouldChangeText(inRanges: sorted.map { NSValue(range: $0.range) },
                               replacementStrings: sorted.map(\.text.string)) else { return false }
        storage.beginEditing()
        for edit in sorted.reversed() { storage.replaceCharacters(in: edit.range, with: edit.text) }
        storage.endEditing()
        didChangeText()
        return true
    }

    /// Fügt Text mit Platzhaltern an der Auswahl ein. Optionale Blöcke lassen sich nicht
    /// ineinander verschachteln und landen deshalb hinter dem Block, in dem der Cursor steht.
    func insert(raw: String) {
        let containsBlock = PlaceholderParser.tokens(in: raw).contains { $0.placeholder.optionalHeader != nil }
        let range = containsBlock ? blockInsertionRange(for: selectedRange()) : selectedRange()
        let text = Self.chipped(NSAttributedString(string: raw, attributes: insertionAttributes))
        guard apply([Edit(range: range, text: text)]) else { return }
        setSelectedRange(NSRange(location: range.location + text.length, length: 0))
        scrollRangeToVisible(selectedRange())
    }

    private var insertionAttributes: [NSAttributedString.Key: Any] {
        var attributes = typingAttributes
        attributes[.attachment] = nil
        return attributes
    }

    /// Macht aus der Auswahl einen optionalen Block, samt Formatierung und Chips darin.
    func wrapSelection(in header: OptionalHeader) {
        let range = selectedRange()
        let id = UUID()
        apply([
            Edit(range: NSRange(location: range.location, length: 0),
                 text: chipText(.optionalStart(header), pairID: id, like: range.location)),
            Edit(range: NSRange(location: NSMaxRange(range), length: 0),
                 text: chipText(.optionalEnd(header), pairID: id, like: range.location)),
        ])
        setSelectedRange(NSRange(location: NSMaxRange(range) + 2, length: 0))
    }

    /// Die Auswahl darf nicht leer sein und keinen anderen Block berühren.
    var canWrapSelection: Bool {
        let range = selectedRange()
        return range.length > 0 && !chips.contains {
            NSLocationInRange($0.index, range) && $0.attachment.placeholder.optionalHeader != nil
        } && blockInsertionRange(for: range) == range
    }

    func blockInsertionRange(for range: NSRange) -> NSRange {
        for block in blocks where range.location > block.range.location && range.location < NSMaxRange(block.range) {
            return NSRange(location: NSMaxRange(block.range), length: 0)
        }
        return range
    }

    override func didChangeText() {
        let isReverting = undoManager?.isUndoing == true || undoManager?.isRedoing == true
        refreshChips()
        if !isNormalizing, !isReverting, !hasMarkedText() {
            isNormalizing = true
            convertTypedPlaceholders()
            removeUnpairedMarkers()
            isNormalizing = false
        }
        super.didChangeText()
    }

    /// Verwandelt getippte oder eingesetzte Textformen in Chips.
    private func convertTypedPlaceholders() {
        guard let storage = textStorage, storage.string.contains("{") else { return }
        let ns = storage.string as NSString
        let tokens = PlaceholderParser.tokens(in: storage.string)
        var edits: [Edit] = []
        for token in tokens {
            // Blöcke lassen sich nicht verschachteln. Was einen bestehenden berührt, bleibt Text.
            let span = tokens.filter { $0.pairID == token.pairID && token.pairID != nil }
                .reduce(token.range) { NSUnionRange($0, $1.range) }
            if token.placeholder.optionalHeader != nil,
               blocks.contains(where: { NSIntersectionRange($0.range, span).length > 0 }) { continue }
            var raw = ns.substring(with: token.range)
            var placeholder = token.placeholder
            if raw.contains("\u{FFFC}") {
                // Enthält bereits Chips, z. B. ein Datum in der Beschriftung.
                raw = rawText(in: token.range).string
                let probe = token.pairID == nil ? raw : raw + "x" + OptionalPlaceholder.closeTag
                guard let parsed = PlaceholderParser.tokens(in: probe).first else { continue }
                placeholder = parsed.placeholder
            }
            var attributes = storage.attributes(at: token.range.location, effectiveRange: nil)
            attributes[.attachment] = ChipAttachment(placeholder, rawText: raw, pairID: token.pairID)
            edits.append(Edit(range: token.range, text: NSAttributedString(string: "\u{FFFC}", attributes: attributes)))
        }
        guard !edits.isEmpty else { return }
        let cursor = selectedRange().location
        let shift = edits.reduce(0) { sum, edit in
            NSMaxRange(edit.range) <= cursor ? sum + edit.range.length - 1 : sum
        }
        apply(edits)
        setSelectedRange(NSRange(location: min(cursor - shift, storage.length), length: 0))
    }

    /// Wer eine Grenze eines Blocks löscht, löst ihn auf. Der Inhalt bleibt als normaler Text stehen.
    private func removeUnpairedMarkers() {
        let paired = Set(blocks.compactMap(\.start.pairID))
        let edits = chips.filter { chip in
            chip.attachment.pairID.map { !paired.contains($0) } ?? false
        }.map { Edit(range: $0.range, text: NSAttributedString()) }
        apply(edits)
    }

    // MARK: Kopieren, Ausschneiden, Ziehen

    override var writablePasteboardTypes: [NSPasteboard.PasteboardType] {
        allowsFormatting ? [.rtf, .string] : [.string]
    }

    override func writeSelection(to pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        let text = NSMutableAttributedString()
        for range in selectedRanges { text.append(rawText(in: range.rangeValue, completeBlocksOnly: true)) }
        if type == .rtf {
            return pboard.setData(text.rtf(from: NSRange(location: 0, length: text.length)) ?? Data(), forType: .rtf)
        }
        return pboard.setString(text.string, forType: .string)
    }

    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] {
        allowsFormatting ? super.readablePasteboardTypes : [.string]
    }

    // MARK: Maus und Tastatur

    func rect(of chip: Chip) -> NSRect {
        guard let layoutManager, let textContainer else { return .zero }
        let glyphs = layoutManager.glyphRange(forCharacterRange: chip.range, actualCharacterRange: nil)
        var rect = layoutManager.boundingRect(forGlyphRange: glyphs, in: textContainer)
            .offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
        rect.size.height = min(rect.height, ChipCell.height + 4)
        return rect
    }

    func chip(at point: NSPoint) -> Chip? {
        guard let layoutManager, let textContainer, !chips.isEmpty else { return nil }
        let local = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let character = layoutManager.characterIndexForGlyph(at: layoutManager.glyphIndex(for: local, in: textContainer))
        guard let chip = chips.first(where: { $0.index == character }) else { return nil }
        return rect(of: chip).contains(point) ? chip : nil
    }

    private func chip(at event: NSEvent) -> Chip? { chip(at: convert(event.locationInWindow, from: nil)) }

    override func mouseDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.shift, .command, .control, .option])
        if isEditable, modifiers.isEmpty, let chip = chip(at: event) {
            window?.makeFirstResponder(self)
            pressedChip = (chip, event)
            highlightedFamily = chip.attachment.family
        } else {
            super.mouseDown(with: event)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let pressed = pressedChip else { return super.mouseDragged(with: event) }
        let start = pressed.event.locationInWindow, now = event.locationInWindow
        guard hypot(now.x - start.x, now.y - start.y) > 4 else { return }
        pressedChip = nil
        // Ein Block wandert als Ganzes.
        let block = blocks.first { $0.start === pressed.chip.attachment || $0.end === pressed.chip.attachment }
        setSelectedRange(block?.range ?? pressed.chip.range)
        _ = dragSelection(with: pressed.event, offset: .zero, slideBack: true)
    }

    override func mouseUp(with event: NSEvent) {
        guard let pressed = pressedChip else { return super.mouseUp(with: event) }
        pressedChip = nil
        open(pressed.chip)
    }

    private func open(_ chip: Chip) {
        setSelectedRange(NSRange(location: chip.index + 1, length: 0))
        highlightedFamily = chip.attachment.family
        onChipClick?(chip, rect(of: chip))
    }

    override func mouseMoved(with event: NSEvent) {
        if isEditable, let chip = chip(at: event) {
            highlightedFamily = chip.attachment.family
            NSCursor.pointingHand.set()
        } else {
            highlightedFamily = nil
            super.mouseMoved(with: event)
        }
    }

    override func mouseExited(with event: NSEvent) {
        highlightedFamily = nil
        super.mouseExited(with: event)
    }

    /// Ist genau ein Chip markiert, öffnet die Eingabetaste seinen Editor.
    override func insertNewline(_ sender: Any?) {
        if let chip = chips.first(where: { $0.range == selectedRange() }) {
            open(chip)
        } else {
            super.insertNewline(sender)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        if isEditable, let chip = chip(at: event) {
            let menu = NSMenu()
            menu.addItem(ActionMenuItem("Bearbeiten …", icon: .pencil) { [weak self] in self?.open(chip) })
            menu.addItem(ActionMenuItem("Entfernen", icon: .trash2) { [weak self] in self?.remove(chip) })
            return menu
        }
        let menu = super.menu(for: event)
        if !allowsFormatting {
            // Das Schriftmenü hätte bei reinem Text keine Wirkung.
            menu?.items.removeAll { item in
                item.submenu?.items.contains { $0.action == #selector(NSFontManager.orderFrontFontPanel(_:)) } ?? false
            }
        }
        return menu
    }

    func remove(_ chip: Chip) {
        guard let current = chips.first(where: { $0.attachment === chip.attachment }) else { return }
        apply([Edit(range: current.range, text: NSAttributedString())])
    }
}
