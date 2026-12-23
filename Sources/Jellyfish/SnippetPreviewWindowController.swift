import Cocoa

final class SnippetPreviewWindowController: NSObject, NSWindowDelegate {
    static let shared = SnippetPreviewWindowController()
    private override init() {}

    private var panel: NSPanel?
    private var completion: ((String, NSMutableAttributedString?) -> Void)?
    private var template: String = ""
    private var templateAttrStr: NSMutableAttributedString?
    private var popups: [any DropdownControl] = []
    private var popupGroups: [Int?] = []   // parallel to popups
    private var switches: [NSSwitch] = []
    private var optionalBlocks: [OptionalBlock] = []
    private weak var previewText: NSTextView?

    /// Zeile unter dem Mauszeiger. Ihre Stelle im Text wird hervorgehoben.
    private enum Focus: Equatable { case dropdown(Int), optional(Int) }
    private var focus: Focus? { didSet { if focus != oldValue { updatePreview() } } }

    // MARK: - Public API

    func show(expansion: String, rtfAttrStr: NSMutableAttributedString? = nil,
              completion: @escaping (String, NSMutableAttributedString?) -> Void) {
        let p = prepare(expansion: expansion, rtfAttrStr: rtfAttrStr, completion: completion)
        p.center()
        p.makeKeyAndOrderFront(nil)
        if let firstPopup = popups.first {
            if let r = firstPopup as? NSResponder { p.makeFirstResponder(r) }
            DispatchQueue.main.async { firstPopup.openMenu() }
        }
    }

    /// Baut das Fenster, ohne es zu zeigen.
    func prepare(expansion: String, rtfAttrStr: NSMutableAttributedString? = nil,
                 completion: @escaping (String, NSMutableAttributedString?) -> Void) -> NSPanel {
        panel?.close()
        self.completion = completion
        self.template = expansion
        self.templateAttrStr = rtfAttrStr
        self.popups = []
        self.popupGroups = []
        self.switches = []
        self.optionalBlocks = []
        self.focus = nil

        let p = buildPanel(placeholders: DropdownPlaceholder.parse(in: expansion))
        self.panel = p
        updatePreview()
        return p
    }

    // MARK: - Panel construction

    private func buildPanel(placeholders: [DropdownPlaceholder]) -> NSPanel {
        optionalBlocks = OptionalPlaceholder.parse(in: template)

        let title = NSTextField.label("Baustein ausfüllen", size: 17, weight: .semibold)

        // Links die Eingaben, scrollbar: Bei vielen Platzhaltern bleiben die Knöpfe erreichbar.
        let rows = FlippedStackView()
        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = 14
        rows.edgeInsets = NSEdgeInsets(top: 2, left: 0, bottom: 12, right: 12)
        rows.translatesAutoresizingMaskIntoConstraints = false
        for (i, placeholder) in placeholders.enumerated() {
            add(dropdownRow(placeholder, index: i), to: rows)
        }
        for (i, block) in optionalBlocks.enumerated() {
            add(optionalRow(block, index: i), to: rows)
        }
        let rowsScroll = NSScrollView()
        rowsScroll.hasVerticalScroller = true
        rowsScroll.autohidesScrollers = true
        rowsScroll.drawsBackground = false
        rowsScroll.documentView = rows
        rowsScroll.translatesAutoresizingMaskIntoConstraints = false

        // Rechts die Vorschau
        let tv = NSTextView()
        tv.isEditable = false
        tv.isSelectable = false
        tv.drawsBackground = false
        tv.textContainerInset = NSSize(width: 14, height: 14)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.textContainer?.widthTracksTextView = true
        previewText = tv
        let previewScroll = NSScrollView()
        previewScroll.hasVerticalScroller = true
        previewScroll.autohidesScrollers = true
        previewScroll.drawsBackground = false
        previewScroll.documentView = tv
        previewScroll.translatesAutoresizingMaskIntoConstraints = false
        let card = SurfaceView(fill: Theme.column, border: Theme.border, radius: Theme.cardRadius)
        card.addSubview(previewScroll)

        let cancelButton = FlatButton("Abbrechen", tooltip: "Abbrechen (Esc)", target: self, action: #selector(cancel))
        cancelButton.keyEquivalent = "\u{1B}"
        let insertButton = FlatButton("Einfügen", icon: .cornerDownLeft, look: .primary, tooltip: "Einfügen (Eingabetaste)",
                                      iconSize: 14, target: self, action: #selector(insert))
        insertButton.keyEquivalent = "\r"

        let content = SurfaceView(fill: Theme.canvas)
        content.translatesAutoresizingMaskIntoConstraints = true
        [title, rowsScroll, card, cancelButton, insertButton].forEach(content.addSubview)

        let pad: CGFloat = 20
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: content.topAnchor, constant: 38),
            title.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: pad),

            rowsScroll.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 16),
            rowsScroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: pad),
            rowsScroll.widthAnchor.constraint(equalTo: content.widthAnchor, multiplier: 0.38),
            rowsScroll.bottomAnchor.constraint(equalTo: insertButton.topAnchor, constant: -16),
            rows.topAnchor.constraint(equalTo: rowsScroll.contentView.topAnchor),
            rows.leadingAnchor.constraint(equalTo: rowsScroll.contentView.leadingAnchor),
            rows.widthAnchor.constraint(equalTo: rowsScroll.contentView.widthAnchor),

            card.topAnchor.constraint(equalTo: rowsScroll.topAnchor),
            card.leadingAnchor.constraint(equalTo: rowsScroll.trailingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -pad),
            card.bottomAnchor.constraint(equalTo: rowsScroll.bottomAnchor),
            previewScroll.topAnchor.constraint(equalTo: card.topAnchor, constant: 1),
            previewScroll.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 1),
            previewScroll.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -1),
            previewScroll.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -1),

            insertButton.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -pad),
            insertButton.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16),
            cancelButton.centerYAnchor.constraint(equalTo: insertButton.centerYAnchor),
            cancelButton.trailingAnchor.constraint(equalTo: insertButton.leadingAnchor, constant: -8),
        ])

        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = NSSize(width: min(max(screen.width * 0.5, 720), 980), height: min(max(screen.height * 0.6, 420), 680))
        let p = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.title = "Textbaustein"
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.minSize = NSSize(width: 620, height: 360)
        p.isFloatingPanel = true
        p.level = NSWindow.Level.floating
        p.contentView = content
        p.delegate = self
        p.isReleasedWhenClosed = false
        return p
    }

    private func add(_ row: NSView, to stack: NSStackView) {
        stack.addArrangedSubview(row)
        row.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -12).isActive = true
    }

    private func tint(of placeholder: DropdownPlaceholder) -> ChipTint {
        placeholder.groupId.map(ChipTint.group) ?? .choice
    }

    private func tint(of block: OptionalBlock) -> ChipTint {
        block.groupBinding.map { ChipTint.group($0.groupId) } ?? .optional
    }

    private func dropdownRow(_ ph: DropdownPlaceholder, index i: Int) -> NSView {
        let label = NSTextField.label(ph.groupId.map { "● Gruppe \($0)" } ?? "● Auswahl \(i + 1)", size: 11.5,
                                      weight: .semibold, color: tint(of: ph).text)

        // Ab 10 Optionen: Suchfeld-Dropdown, darunter: klassisches Menü
        let searchThreshold = 10
        let control: NSControl & DropdownControl
        if ph.options.count > searchThreshold {
            let button = SearchablePopupButton(frame: .zero)
            button.configure(options: ph.options)
            control = button
        } else {
            let popup = SelectButton()
            let menu = NSMenu()
            for option in ph.options {
                menu.addItem(NSMenuItem(title: option, action: nil, keyEquivalent: ""))
            }
            popup.menu = menu
            control = popup
        }
        control.target = self
        control.action = #selector(popupChanged(_:))
        control.translatesAutoresizingMaskIntoConstraints = false
        control.setAccessibilityLabel(label.stringValue)
        popups.append(control)
        popupGroups.append(ph.groupId)

        let row = HoverRow { [weak self] in self?.focus = $0 ? .dropdown(i) : nil }
        row.addSubview(label)
        row.addSubview(control)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: row.topAnchor),
            label.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            control.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 5),
            control.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            control.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            control.heightAnchor.constraint(equalToConstant: 30),
            control.bottomAnchor.constraint(equalTo: row.bottomAnchor),
        ])
        return row
    }

    private func optionalRow(_ block: OptionalBlock, index i: Int) -> NSView {
        let toggle = NSSwitch()
        toggle.controlSize = .small
        toggle.target = self
        toggle.action = #selector(switchChanged)
        toggle.translatesAutoresizingMaskIntoConstraints = false
        toggle.setAccessibilityLabel(block.label)
        // Group-bound blocks: initial state = index 0 in group; others use defaultEnabled
        toggle.state = (block.groupBinding.map { $0.includedIndices.contains(0) } ?? block.defaultEnabled) ? .on : .off
        switches.append(toggle)

        let label = NSTextField.label(block.label, size: 13, weight: .medium, color: tint(of: block).text)
        label.maximumNumberOfLines = 3
        label.lineBreakMode = .byWordWrapping
        label.cell?.truncatesLastVisibleLine = true

        let row = HoverRow { [weak self] in self?.focus = $0 ? .optional(i) : nil }
        row.onClick = { [weak self, weak toggle] in
            toggle?.state = toggle?.state == .on ? .off : .on
            self?.updatePreview()
        }
        row.addSubview(label)
        row.addSubview(toggle)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: row.topAnchor, constant: 1),
            label.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: toggle.leadingAnchor, constant: -10),
            label.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -1),
            toggle.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            toggle.centerYAnchor.constraint(equalTo: row.centerYAnchor),
        ])
        return row
    }

    // MARK: - Actions

    @objc private func popupChanged(_ sender: AnyObject) {
        guard let senderIdx = popups.firstIndex(where: { $0 === sender }) else {
            updatePreview(); return
        }
        let chosenTitle = popups[senderIdx].selectedTitle
        // Sync: nur bei Gruppen-Dropdowns
        if let groupId = senderIdx < popupGroups.count ? popupGroups[senderIdx] : nil {
            for (i, popup) in popups.enumerated() {
                guard i != senderIdx else { continue }
                let iGroup: Int? = i < popupGroups.count ? popupGroups[i] : nil
                guard iGroup == groupId else { continue }
                popup.selectOption(chosenTitle)
            }
            // Gruppen-gebundene Schalter synchronisieren
            // Wir brauchen den Index der gewählten Option in der Original-Liste
            if let ph = DropdownPlaceholder.parse(in: template)[safe: senderIdx],
               let selIdx = ph.options.firstIndex(of: chosenTitle) {
                for (i, block) in optionalBlocks.enumerated() {
                    guard let binding = block.groupBinding, binding.groupId == groupId else { continue }
                    switches[safe: i]?.state = binding.includedIndices.contains(selIdx) ? .on : .off
                }
            }
        }
        updatePreview()
    }
    @objc private func switchChanged() { updatePreview() }

    @objc private func insert() {
        let dropSelections = popups.map { $0.selectedTitle }
        let included = Set(switches.indices.filter { switches[$0].state == .on })
        var resolved = DropdownPlaceholder.resolve(text: template, selections: dropSelections)
        resolved = OptionalPlaceholder.resolve(text: resolved, included: included)

        if let attrStr = templateAttrStr {
            DropdownPlaceholder.resolve(in: attrStr, selections: dropSelections)
            OptionalPlaceholder.resolve(in: attrStr, included: included)
        }

        let cb = completion
        let resolvedAttrStr = templateAttrStr
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            cb?(resolved, resolvedAttrStr)
        }
    }

    @objc private func cancel() { dismiss() }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        completion = nil
        popups = []
        popupGroups = []
        switches = []
        optionalBlocks = []
        AppDelegate.shared?.keyboardMonitor.ensureEnabled()
        SearchablePopupButton.activePickerPanel?.close()
        SearchablePopupButton.activePickerPanel = nil
    }

    // MARK: - Preview

    private func updatePreview() {
        guard let storage = previewText?.textStorage else { return }
        storage.setAttributedString(buildHighlightedPreview())
    }

    /// Gewählter Text in den Farben der zugehörigen Zeilen. Abgeschaltetes ist durchgestrichen.
    private func buildHighlightedPreview() -> NSAttributedString {
        let font = NSFont.systemFont(ofSize: 13)
        let base: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.labelColor]
        func attributes(_ tint: ChipTint, isOn: Bool, isFocused: Bool) -> [NSAttributedString.Key: Any] {
            guard isOn else {
                let faded = tint.text.withAlphaComponent(isFocused ? 0.85 : 0.5)
                return [.font: font, .foregroundColor: faded, .strikethroughColor: faded,
                        .strikethroughStyle: NSUnderlineStyle.single.rawValue]
            }
            return [.font: font, .foregroundColor: tint.text, .backgroundColor: tint.fill(isFocused ? 0.34 : 0.14)]
        }

        let ns = template as NSString
        let bound = OptionalPlaceholder.boundOptions(in: template)
        let result = NSMutableAttributedString()
        var position = 0, dropdown = 0, block = 0
        var current = base            // innerhalb eines Blocks dessen Farbe
        var currentIsOn = true
        for token in PlaceholderParser.tokens(in: template) {
            result.append(NSAttributedString(
                string: ns.substring(with: NSRange(location: position, length: token.range.location - position)),
                attributes: current))
            position = NSMaxRange(token.range)
            switch token.placeholder {
            case .dropdown(let options, let group):
                let chosen = popups[safe: dropdown]?.selectedTitle ?? options.first ?? ""
                if DropdownPlaceholder.isReplaced(chosen, of: options, groupId: group, by: bound) {
                    dropdown += 1
                    // Wie beim Einfügen: keine leere Zeile, wo nur die Auswahl stand.
                    if result.length == 0 || result.string.hasSuffix("\n"), position < ns.length,
                       ns.substring(from: position).first?.isNewline == true {
                        position = NSMaxRange(ns.rangeOfComposedCharacterSequence(at: position))
                    }
                    continue
                }
                result.append(NSAttributedString(string: chosen, attributes: attributes(
                    group.map(ChipTint.group) ?? .choice, isOn: currentIsOn, isFocused: focus == .dropdown(dropdown))))
                dropdown += 1
            case .optionalStart(let header), .optionalInline(let header):
                let isOn = switches[safe: block]?.state == .on
                let look = attributes(header.binding.map { ChipTint.group($0.groupId) } ?? .optional,
                                      isOn: isOn, isFocused: focus == .optional(block))
                block += 1
                if case .optionalInline = token.placeholder {
                    result.append(NSAttributedString(string: header.label, attributes: look))
                } else {
                    current = look
                    currentIsOn = isOn
                }
            case .optionalEnd:
                current = base
                currentIsOn = true
            case .date, .arithmetic, .clipboard:
                result.append(NSAttributedString(string: PlaceholderParser.readable(ns.substring(with: token.range)),
                                                 attributes: current))
            }
        }
        result.append(NSAttributedString(string: ns.substring(from: position), attributes: current))
        return result
    }

    // MARK: - Helpers

    private func dismiss() {
        let p = panel
        panel = nil
        completion = nil
        popups = []
        popupGroups = []
        switches = []
        optionalBlocks = []
        p?.close()
    }
}

/// Meldet, ob der Mauszeiger darüber steht, und nimmt Klicks auf die ganze Zeile an.
private final class HoverRow: NSView {
    var onClick: (() -> Void)?
    private let onHover: (Bool) -> Void

    init(onHover: @escaping (Bool) -> Void) {
        self.onHover = onHover
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func mouseEntered(with event: NSEvent) { onHover(true) }
    override func mouseExited(with event: NSEvent) { onHover(false) }
    override func mouseUp(with event: NSEvent) { onClick?() }
}

private final class FlippedStackView: NSStackView {
    override var isFlipped: Bool { true }
}
