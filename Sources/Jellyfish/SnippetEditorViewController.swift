import Cocoa
import SwiftUI

// MARK: - Right column: snippet editor

final class SnippetEditorViewController: NSViewController {
    private var currentSnippet: Snippet?
    weak var listVC: SnippetListViewController?

    // Flag to suppress saving while we're programmatically populating fields
    private var isPopulating = false

    private let form = NSView()
    private let emptyView = NSStackView()
    private let nameField = NSTextField()
    private let triggerBox = FieldBox(placeholder: "z. B. mfg#", isClearable: false,
                                      font: .monospacedSystemFont(ofSize: 13, weight: .medium))
    private let typeControl = NSSegmentedControl(labels: ["Reiner Text", "Formatiert"], trackingMode: .selectOne,
                                                 target: nil, action: nil)
    private let editorCard = SurfaceView(fill: Theme.canvas, border: Theme.border, radius: Theme.cardRadius)
    private(set) var textView = ChipTextView.make()
    private let legend = NSTextField.label(size: 11.5, color: Theme.muted)

    private var insertButtons: [FlatButton] = []
    private var formatButtons: [FlatButton] = []
    private var formattingBar: NSStackView!
    private var popover: ChipPopover?
    private var legendText = NSAttributedString()

    override func loadView() {
        view = SurfaceView(fill: Theme.canvas)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildUI()
        showEmpty()
    }

    // MARK: - UI

    private func buildUI() {
        // Kopf: Name und Aktionen
        nameField.placeholderString = "Name des Bausteins"
        nameField.font = .systemFont(ofSize: 22, weight: .semibold)
        nameField.isBordered = false
        nameField.drawsBackground = false
        nameField.focusRingType = .none
        nameField.usesSingleLineMode = true
        nameField.cell?.isScrollable = true
        nameField.delegate = self
        let duplicateButton = FlatButton(icon: .copy, tooltip: "Baustein duplizieren", target: self,
                                         action: #selector(duplicateSnippet))
        let deleteButton = FlatButton(icon: .trash2, tooltip: "Baustein löschen", target: self,
                                      action: #selector(deleteSnippet))

        // Kürzel und Textart
        let triggerLabel = NSTextField.label("Kürzel", size: 12.5, color: Theme.muted)
        triggerBox.onChange = { [weak self] _ in self?.saveCurrentSnippet() }
        triggerBox.field.setAccessibilityLabel("Kürzel")
        typeControl.setContentCompressionResistancePriority(.required, for: .horizontal)
        typeControl.target = self
        typeControl.action = #selector(contentTypeChanged)

        // Einfügeleiste in den Farben der Chips
        func insertButton(_ title: String, _ icon: LucideIcon, _ tint: ChipTint, _ tooltip: String, _ action: Selector) -> FlatButton {
            FlatButton(title, icon: icon, tint: tint.text, tooltip: tooltip, iconSize: 15, target: self, action: action)
        }
        insertButtons = [
            insertButton("Datum", .calendar, .date, "Aktuelles Datum einfügen", #selector(insertDate(_:))),
            insertButton("Uhrzeit", .clock, .date, "Aktuelle Uhrzeit einfügen", #selector(insertTime(_:))),
            insertButton("Rechnen", .calculator, .date, "Datumsrechnung einfügen, z. B. heute in 14 Tagen",
                         #selector(insertArithmetic(_:))),
            insertButton("Ablage", .clipboardPaste, .clipboard, "Inhalt der Zwischenablage einfügen",
                         #selector(insertClipboard)),
            insertButton("Auswahl", .squareChevronDown, .choice, "Auswahl aus mehreren Optionen einfügen",
                         #selector(insertChoice(_:))),
            insertButton("Bedingung", .split, .choice, "Auswahl mit Texten, die nur bei bestimmten Optionen erscheinen",
                         #selector(insertCondition(_:))),
            insertButton("Optional", .toggleRight, .optional, "Text zum An- und Ausschalten einfügen",
                         #selector(insertOptional(_:))),
        ]
        let insertBar = NSStackView(views: insertButtons)
        insertBar.spacing = 2
        insertBar.setCustomSpacing(12, after: insertButtons[3])

        formatButtons = [
            FlatButton(icon: .bold, tooltip: "Fett", iconSize: 15, target: self, action: #selector(boldAction)),
            FlatButton(icon: .italic, tooltip: "Kursiv", iconSize: 15, target: self, action: #selector(italicAction)),
            FlatButton(icon: .underline, tooltip: "Unterstrichen", iconSize: 15, target: self, action: #selector(underlineAction)),
            FlatButton(icon: .link, tooltip: "Markierten Text verlinken", iconSize: 15, target: self, action: #selector(linkAction)),
        ]
        formattingBar = NSStackView(views: formatButtons)
        formattingBar.spacing = 2

        textView.delegate = self
        textView.onChipClick = { [weak self] chip, rect in self?.edit(chip, at: rect) }
        textView.onChipsChange = { [weak self] in self?.updateLegend() }
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.documentView = textView
        let divider = SurfaceView(fill: Theme.border)

        // Eine NSStackView nimmt ausgeblendete Zeilen von selbst aus dem Layout.
        let bars = NSStackView(views: [insertBar, formattingBar])
        bars.orientation = .vertical
        bars.alignment = .leading
        bars.spacing = 2

        for child in [bars, divider, scrollView] {
            child.translatesAutoresizingMaskIntoConstraints = false
            editorCard.addSubview(child)
        }

        // Leerzustand
        let emptyIcon = NSImageView(image: LucideIcon.squarePen.image(size: 28, strokeWidth: 1.5))
        emptyIcon.contentTintColor = .tertiaryLabelColor
        emptyView.setViews([emptyIcon, NSTextField.label("Kein Textbaustein ausgewählt", color: Theme.muted)], in: .center)
        emptyView.orientation = .vertical
        emptyView.spacing = 10

        for child in [form, emptyView] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        for child in [nameField, duplicateButton, deleteButton, triggerLabel, triggerBox, typeControl, editorCard, legend] {
            child.translatesAutoresizingMaskIntoConstraints = false
            form.addSubview(child)
        }

        triggerLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        let triggerWidth = triggerBox.widthAnchor.constraint(equalToConstant: 150)
        triggerWidth.priority = .defaultHigh
        triggerBox.field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        legend.maximumNumberOfLines = 1
        legend.cell?.truncatesLastVisibleLine = true

        NSLayoutConstraint.activate([
            form.topAnchor.constraint(equalTo: view.topAnchor, constant: 34),
            form.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            form.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            form.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -16),
            emptyView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyView.centerYAnchor.constraint(equalTo: view.centerYAnchor),

            nameField.topAnchor.constraint(equalTo: form.topAnchor),
            nameField.leadingAnchor.constraint(equalTo: form.leadingAnchor, constant: -2),
            nameField.trailingAnchor.constraint(equalTo: duplicateButton.leadingAnchor, constant: -12),
            deleteButton.trailingAnchor.constraint(equalTo: form.trailingAnchor),
            deleteButton.centerYAnchor.constraint(equalTo: nameField.centerYAnchor),
            duplicateButton.trailingAnchor.constraint(equalTo: deleteButton.leadingAnchor, constant: -2),
            duplicateButton.centerYAnchor.constraint(equalTo: nameField.centerYAnchor),

            triggerLabel.leadingAnchor.constraint(equalTo: form.leadingAnchor),
            triggerLabel.centerYAnchor.constraint(equalTo: triggerBox.centerYAnchor),
            triggerBox.topAnchor.constraint(equalTo: nameField.bottomAnchor, constant: 12),
            triggerBox.leadingAnchor.constraint(equalTo: triggerLabel.trailingAnchor, constant: 10),
            triggerWidth,
            triggerBox.trailingAnchor.constraint(lessThanOrEqualTo: typeControl.leadingAnchor, constant: -12),
            typeControl.trailingAnchor.constraint(equalTo: form.trailingAnchor),
            typeControl.centerYAnchor.constraint(equalTo: triggerBox.centerYAnchor),

            editorCard.topAnchor.constraint(equalTo: triggerBox.bottomAnchor, constant: 16),
            editorCard.leadingAnchor.constraint(equalTo: form.leadingAnchor),
            editorCard.trailingAnchor.constraint(equalTo: form.trailingAnchor),
            editorCard.bottomAnchor.constraint(equalTo: legend.topAnchor, constant: -10),

            bars.topAnchor.constraint(equalTo: editorCard.topAnchor, constant: 7),
            bars.leadingAnchor.constraint(equalTo: editorCard.leadingAnchor, constant: 7),
            divider.topAnchor.constraint(equalTo: bars.bottomAnchor, constant: 7),
            divider.leadingAnchor.constraint(equalTo: editorCard.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: editorCard.trailingAnchor),
            divider.heightAnchor.constraint(equalToConstant: 1),
            scrollView.topAnchor.constraint(equalTo: divider.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: editorCard.leadingAnchor, constant: 1),
            scrollView.trailingAnchor.constraint(equalTo: editorCard.trailingAnchor, constant: -1),
            scrollView.bottomAnchor.constraint(equalTo: editorCard.bottomAnchor, constant: -1),

            legend.leadingAnchor.constraint(equalTo: form.leadingAnchor),
            legend.trailingAnchor.constraint(equalTo: form.trailingAnchor),
            legend.bottomAnchor.constraint(equalTo: form.bottomAnchor),
        ])
    }

    /// Breite der Einfügeleiste mit allen Beschriftungen.
    private lazy var labelledBarWidth: CGFloat = {
        insertButtons.forEach { $0.showsLabel = true }
        return insertButtons.reduce(24) { $0 + $1.intrinsicContentSize.width + 2 }
    }()

    override func viewDidLayout() {
        super.viewDidLayout()
        // Beschriftungen nur zeigen, wenn alle Knöpfe nebeneinander passen.
        let fits = view.bounds.width - 48 - 14 >= labelledBarWidth
        insertButtons.forEach { $0.showsLabel = fits }
        fitLegend()
    }

    /// Sagt, was die Farben bedeuten, sobald es Verknüpfungen gibt.
    private func updateLegend() {
        let result = NSMutableAttributedString()
        func add(_ text: String, _ color: NSColor, _ weight: NSFont.Weight = .regular) {
            result.append(NSAttributedString(string: text, attributes: [
                .font: NSFont.systemFont(ofSize: 11.5, weight: weight), .foregroundColor: color,
            ]))
        }
        if textView.chips.isEmpty {
            add("Platzhalter aus der Leiste erscheinen im Text als farbige Chips.", Theme.muted)
        } else {
            for (group, options) in textView.groupOptions.sorted(by: { $0.key < $1.key }) {
                let dependents = textView.dependentBlocks(of: group).count
                add("● Gruppe \(group)", ChipTint.group(group).text, .semibold)
                add("  \(ChipAppearance.summary(options))"
                    + (dependents == 0 ? "" : " steuert \(dependents) \(dependents == 1 ? "Text" : "Texte")") + "     ", Theme.muted)
            }
            if result.length == 0 { add("Chip anklicken, um ihn zu bearbeiten. Ziehen verschiebt ihn.", Theme.muted) }
        }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        result.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: result.length))
        legendText = result
        legend.toolTip = result.string
        fitLegend()
    }

    /// Lässt im schmalen Fenster die Beschreibungen weg, damit alle Gruppen sichtbar bleiben.
    private func fitLegend() {
        let text = NSMutableAttributedString(attributedString: legendText)
        if !textView.groupOptions.isEmpty, form.bounds.width > 0, text.size().width > form.bounds.width {
            text.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: text.length), options: .reverse) { color, range, _ in
                if color as? NSColor == Theme.muted { text.replaceCharacters(in: range, with: "     ") }
            }
        }
        if legend.attributedStringValue != text { legend.attributedStringValue = text }
    }

    // MARK: - Anzeigen und Speichern

    func showEmpty() {
        closeEditor()
        currentSnippet = nil
        form.isHidden = true
        emptyView.isHidden = false
        textView.setText("")
    }

    func show(_ snippet: Snippet) {
        // Nur neu geladen, nichts geändert: Cursor und offene Eingaben bleiben, wie sie sind.
        guard snippet != currentSnippet else { return }
        // Jemand anderes hat den offenen Baustein geändert: an derselben Stelle weiterschreiben.
        let cursor = snippet.id == currentSnippet?.id ? textView.selectedRange().location : 0
        // Offene Eingaben gehören noch zum bisherigen Baustein.
        closeEditor()
        currentSnippet = snippet
        form.isHidden = false
        emptyView.isHidden = true
        populate(snippet)
        textView.setSelectedRange(NSRange(location: min(cursor, textView.textStorage?.length ?? 0), length: 0))
    }

    private func closeEditor() {
        popover?.popoverWillClose(Notification(name: NSPopover.willCloseNotification))
        popover = nil
    }

    private func populate(_ snippet: Snippet) {
        isPopulating = true
        if let rtf = snippet.expansionRTF,
           let text = NSAttributedString(rtf: rtf, documentAttributes: nil) {
            textView.allowsFormatting = true
            textView.setText(text)
        } else {
            textView.allowsFormatting = false
            textView.setText(snippet.expansion)
        }
        typeControl.selectedSegment = textView.allowsFormatting ? 1 : 0
        formattingBar.isHidden = !textView.allowsFormatting
        nameField.stringValue = snippet.name
        triggerBox.text = snippet.trigger
        // Die Formatleiste ändert die Höhe des Textfelds, danach wieder ganz nach oben.
        view.layoutSubtreeIfNeeded()
        textView.scroll(.zero)
        isPopulating = false
    }

    private func saveCurrentSnippet() {
        guard !isPopulating, !textView.isNormalizing, var snippet = currentSnippet else { return }
        let text = textView.rawAttributedText
        snippet.expansion = text.string
        snippet.expansionRTF = textView.allowsFormatting
            ? text.rtf(from: NSRange(location: 0, length: text.length), documentAttributes: [:])
            : nil
        snippet.name = nameField.stringValue
        snippet.trigger = triggerBox.text.trimmingCharacters(in: .whitespaces)
        currentSnippet = snippet
        SnippetManager.shared.update(snippet)
        listVC?.reloadCurrentSelection()
        AppDelegate.shared?.statusBar.rebuild()
    }

    @objc private func duplicateSnippet() { listVC?.duplicateSelected(nil) }
    @objc private func deleteSnippet() { listVC?.deleteSelected(nil) }

    // MARK: - Textart und Formatierung

    @objc private func contentTypeChanged() {
        guard !isPopulating else { return }
        let wantsRich = typeControl.selectedSegment == 1
        guard wantsRich != textView.allowsFormatting else { return }
        guard !wantsRich, !textView.string.isEmpty, let window = view.window else {
            return setFormatted(wantsRich)
        }
        let alert = NSAlert()
        alert.messageText = "Formatierung verwerfen?"
        alert.informativeText = "Beim Wechsel zu reinem Text gehen alle Formatierungen verloren."
        alert.addButton(withTitle: "Wechseln")
        alert.addButton(withTitle: "Abbrechen")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self else { return }
            if response == .alertFirstButtonReturn {
                self.setFormatted(false)
            } else {
                self.typeControl.selectedSegment = 1
            }
        }
    }

    private func setFormatted(_ isFormatted: Bool) {
        let raw = textView.rawText
        textView.allowsFormatting = isFormatted
        textView.setText(raw)
        formattingBar.isHidden = !isFormatted
        saveCurrentSnippet()
    }

    @objc private func boldAction() { toggleFontTrait(.boldFontMask) }
    @objc private func italicAction() { toggleFontTrait(.italicFontMask) }

    private func toggleFontTrait(_ trait: NSFontTraitMask) {
        let range = textView.selectedRange()
        guard range.length > 0, let storage = textView.textStorage else { return }
        var hasTrait = false
        storage.enumerateAttribute(.font, in: range) { value, _, _ in
            if let font = value as? NSFont, NSFontManager.shared.traits(of: font).contains(trait) { hasTrait = true }
        }
        changeAttributes(in: range) { storage in
            storage.enumerateAttribute(.font, in: range) { value, subRange, _ in
                let font = (value as? NSFont) ?? .systemFont(ofSize: 13)
                storage.addAttribute(.font, value: hasTrait
                    ? NSFontManager.shared.convert(font, toNotHaveTrait: trait)
                    : NSFontManager.shared.convert(font, toHaveTrait: trait), range: subRange)
            }
        }
    }

    @objc private func underlineAction() {
        let range = textView.selectedRange()
        guard range.length > 0, let storage = textView.textStorage else { return }
        let isUnderlined = storage.attribute(.underlineStyle, at: range.location, effectiveRange: nil) != nil
        changeAttributes(in: range) { storage in
            if isUnderlined {
                storage.removeAttribute(.underlineStyle, range: range)
            } else {
                storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)
            }
        }
    }

    /// Widerrufbar und mit anschließendem Speichern (über `textDidChange`).
    private func changeAttributes(in range: NSRange, _ change: (NSTextStorage) -> Void) {
        guard let storage = textView.textStorage,
              textView.shouldChangeText(in: range, replacementString: nil) else { return }
        storage.beginEditing()
        change(storage)
        storage.endEditing()
        textView.didChangeText()
    }

    @objc private func linkAction() {
        let range = textView.selectedRange()
        guard range.length > 0, let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = "Link einfügen"
        alert.addButton(withTitle: "Einfügen")
        alert.addButton(withTitle: "Abbrechen")
        let urlField = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        urlField.placeholderString = "https://..."
        alert.accessoryView = urlField
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn,
                  let self,
                  let url = URL(string: urlField.stringValue.trimmingCharacters(in: .whitespaces))
            else { return }
            self.changeAttributes(in: range) { storage in
                storage.addAttributes([
                    .link: url,
                    .foregroundColor: NSColor.linkColor,
                    .underlineStyle: NSUnderlineStyle.single.rawValue,
                ], range: range)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { urlField.becomeFirstResponder() }
    }

    // MARK: - Platzhalter einfügen

    @objc private func insertDate(_ sender: NSView) {
        present(DateEditorModel(category: .date), from: sender)
    }

    @objc private func insertTime(_ sender: NSView) {
        present(DateEditorModel(category: .time), from: sender)
    }

    @objc private func insertArithmetic(_ sender: NSView) {
        present(DateEditorModel(category: .date, direction: .later), from: sender)
    }

    private func present(_ model: DateEditorModel, from sender: NSView) {
        openEditor(at: sender.bounds, of: sender, chip: nil, commit: { [textView] in
            textView.insert(raw: model.result.rawValue)
        }, view: { DateEditorView(model: model, actions: $0) })
    }

    @objc private func insertClipboard() {
        textView.insert(raw: Placeholder.clipboardTag)
        view.window?.makeFirstResponder(textView)
    }

    @objc private func insertChoice(_ sender: NSView) { presentNewChoice(startsWithBlock: false, from: sender) }
    @objc private func insertCondition(_ sender: NSView) { presentNewChoice(startsWithBlock: true, from: sender) }

    private func presentNewChoice(startsWithBlock: Bool, from sender: NSView) {
        let model = ChoiceEditorModel(startsWithBlock: startsWithBlock)
        openEditor(at: sender.bounds, of: sender, chip: nil, commit: { [textView] in
            if let edit = model.result { textView.apply(edit, to: nil) }
        }, view: { ChoiceEditorView(model: model, actions: $0) })
    }

    @objc private func insertOptional(_ sender: NSView) {
        let selection = textView.canWrapSelection ? textView.rawText(in: textView.selectedRange()).string : nil
        let model = OptionalEditorModel(choices: textView.choices, selection: selection)
        openEditor(at: sender.bounds, of: sender, chip: nil, commit: { [textView] in
            if let edit = model.result { textView.apply(edit, to: nil) }
        }, view: { OptionalEditorView(model: model, actions: $0) })
    }

    // MARK: - Chips bearbeiten

    private func edit(_ chip: ChipTextView.Chip, at rect: NSRect) {
        let attachment = chip.attachment
        switch attachment.placeholder {
        case .date, .arithmetic:
            let model = DateEditorModel(attachment.placeholder)
            openEditor(at: rect, of: textView, chip: chip, commit: { [textView] in
                textView.replace(attachment, with: model.result)
            }, view: { DateEditorView(model: model, actions: $0) })
        case .clipboard:
            openEditor(at: rect, of: textView, chip: chip, commit: {}, view: { ClipboardInfoView(actions: $0) })
        case .dropdown(let options, let group):
            let blocks = textView.dependentBlocks(of: group).compactMap { block in
                block.placeholder.optionalHeader.map { (block, $0, textView.content(of: block)) }
            }
            let model = ChoiceEditorModel(options: options, groupId: group, blocks: blocks)
            openEditor(at: rect, of: textView, chip: chip, commit: { [textView] in
                if let edit = model.result { textView.apply(edit, to: attachment) }
            }, view: { ChoiceEditorView(model: model, actions: $0) })
        case .optionalStart, .optionalEnd, .optionalInline:
            let model = OptionalEditorModel(attachment.placeholder, choices: textView.choices)
            openEditor(at: rect, of: textView, chip: chip, keepsTextOnRemove: attachment.pairID != nil, commit: { [textView] in
                if let edit = model.result { textView.apply(edit, to: attachment) }
            }, view: { OptionalEditorView(model: model, actions: $0) })
        }
    }

    private func openEditor(at rect: NSRect, of anchor: NSView, chip: ChipTextView.Chip?, keepsTextOnRemove: Bool = false,
                            commit: @escaping () -> Void, view makeView: (EditorActions) -> some View) {
        closeEditor()
        let popover = ChipPopover(isNew: chip == nil, commit: commit) { [weak self] in
            guard let self else { return }
            self.textView.highlightedFamily = nil
            self.popover = nil
            self.view.window?.makeFirstResponder(self.textView)
        }
        self.popover = popover
        let actions = EditorActions(
            isNew: chip == nil,
            keepsTextOnRemove: keepsTextOnRemove,
            apply: { [weak popover] in popover?.finish(commit: true) },
            cancel: { [weak popover] in popover?.finish(commit: false) },
            remove: { [weak self, weak popover] in
                popover?.finish(commit: false)
                if let chip { self?.textView.remove(chip) }
            })
        popover.show(makeView(actions), at: rect, of: anchor)
    }
}

extension SnippetEditorViewController: NSTextViewDelegate {
    func textDidChange(_ notification: Notification) { saveCurrentSnippet() }
}

extension SnippetEditorViewController: NSTextFieldDelegate {
    func controlTextDidChange(_ obj: Notification) { saveCurrentSnippet() }
}
