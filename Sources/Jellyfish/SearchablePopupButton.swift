import AppKit

// MARK: - Protocol

/// Gemeinsames Interface für NSPopUpButton und SearchablePopupButton
protocol DropdownControl: AnyObject {
    var selectedTitle: String { get }
    func selectOption(_ title: String)
    func openMenu()
}

extension NSPopUpButton: DropdownControl {
    var selectedTitle: String { selectedItem?.title ?? "" }
    func selectOption(_ title: String) { selectItem(withTitle: title) }
    func openMenu() { performClick(nil) }
}

// MARK: - SearchablePopupButton

/// Ersatz für NSPopUpButton bei Dropdowns mit vielen Einträgen.
/// Zeigt einen Button mit der aktuellen Auswahl – ein Klick öffnet
/// ein schwebendes NSPanel mit Suchfeld + gefilterter Liste.
/// NSPanel mit isFloatingPanel=true empfängt Keyboard-Input auch wenn
/// die App nicht aktiv ist (anders als NSPopover / _NSPopoverWindow).
final class SearchablePopupButton: NSButton, DropdownControl {

    // Wird von SnippetPreviewWindowController beim Panel-Schließen aufgerufen.
    static weak var activePickerPanel: NSPanel?

    private var allOptions: [String] = []
    private(set) var selectedTitle: String = ""

    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        font = .systemFont(ofSize: 13)
        alignment = .left
        lineBreakMode = .byTruncatingTail
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        SelectChrome.draw(in: bounds, isHighlighted: isHighlighted)
        // Platz für Rand und Pfeil lassen
        cell?.drawInterior(withFrame: NSRect(x: 9, y: 0, width: bounds.width - 36, height: bounds.height), in: self)
    }

    func configure(options: [String]) {
        allOptions = options
        selectedTitle = options.first ?? ""
        refreshLabel()
    }

    func selectOption(_ title: String) {
        guard allOptions.contains(title) else { return }
        selectedTitle = title
        refreshLabel()
    }

    private func refreshLabel() {
        title = selectedTitle.isEmpty ? "Auswählen" : selectedTitle
    }

    override func mouseDown(with event: NSEvent) {
        openPicker()
    }

    func openMenu() { openPicker() }

    private func openPicker() {
        SearchablePopupButton.activePickerPanel?.close()
        SearchablePopupButton.activePickerPanel = nil

        guard let buttonWindow = window else { return }

        // Bündig unter dem Button, aber breit genug für längere Einträge
        let pickerW: CGFloat = max(bounds.width, 340)
        let pickerH: CGFloat = 260
        let buttonInWindow = convert(bounds, to: nil)
        let buttonOnScreen = buttonWindow.convertToScreen(buttonInWindow)
        let pickerOrigin = NSPoint(
            x: buttonOnScreen.minX,
            y: buttonOnScreen.minY - pickerH - 4
        )

        let picker = NSPanel(
            contentRect: NSRect(origin: pickerOrigin, size: CGSize(width: pickerW, height: pickerH)),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        picker.isFloatingPanel          = true
        picker.level                    = .floating
        picker.hasShadow                = true
        picker.isOpaque                 = true
        picker.backgroundColor          = .windowBackgroundColor
        picker.isReleasedWhenClosed     = false
        // Titelleiste verstecken, aber .titled behalten damit das Panel Key-Window werden kann
        picker.titleVisibility          = .hidden
        picker.titlebarAppearsTransparent = true
        picker.title                    = ""

        let vc = SearchPickerViewController(
            options: allOptions,
            selected: selectedTitle,
            width: pickerW
        ) { [weak self, weak picker] chosen in
            guard let self else { return }
            self.selectedTitle = chosen
            self.refreshLabel()
            SearchablePopupButton.activePickerPanel = nil
            picker?.close()
            if let t = self.target, let a = self.action {
                _ = t.perform(a, with: self)
            }
        }
        picker.contentViewController = vc
        SearchablePopupButton.activePickerPanel = picker
        picker.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [weak picker, weak vc] in
            picker?.makeFirstResponder(vc?.searchField)
        }
    }
}

// MARK: - SearchPickerViewController

private final class SearchPickerViewController: NSViewController,
    NSTableViewDataSource, NSTableViewDelegate
{
    private let allOptions: [String]
    private var filtered: [String]
    private let onSelect: (String) -> Void
    private let panelWidth: CGFloat

    private var searchBox: FieldBox!
    fileprivate var searchField: NSTextField { searchBox.field }
    private var tableView: NSTableView!

    init(options: [String], selected: String, width: CGFloat = 400, onSelect: @escaping (String) -> Void) {
        self.allOptions  = options
        self.filtered    = options
        self.onSelect    = onSelect
        self.panelWidth  = width
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    // Escape: Picker schließen ohne Auswahl zu ändern
    override func cancelOperation(_ sender: Any?) {
        view.window?.close()
        SearchablePopupButton.activePickerPanel = nil
    }

    override func loadView() {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: panelWidth, height: 260))
        container.translatesAutoresizingMaskIntoConstraints = false

        // Suchfeld
        searchBox = FieldBox(placeholder: "Suchen", icon: .search, isClearable: true)
        searchBox.onChange = { [weak self] in self?.filter($0) }
        searchBox.onCommand = { [weak self] in self?.handle($0) ?? false }
        container.addSubview(searchBox)

        // Trennlinie
        let sep = NSBox()
        sep.boxType = .separator
        sep.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(sep)

        // Tabelle
        tableView = NSTableView()
        tableView.headerView = nil
        tableView.rowHeight = 28
        tableView.intercellSpacing = .zero
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate   = self
        tableView.action = #selector(rowClicked)
        tableView.target = self
        tableView.style = .plain
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.focusRingType = .none

        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("option"))
        col.isEditable = false
        tableView.addTableColumn(col)

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers  = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.documentView = tableView
        scroll.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(scroll)

        NSLayoutConstraint.activate([
            searchBox.topAnchor.constraint(equalTo: container.topAnchor, constant: 8),
            searchBox.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 8),
            searchBox.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -8),

            sep.topAnchor.constraint(equalTo: searchBox.bottomAnchor, constant: 6),
            sep.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            sep.trailingAnchor.constraint(equalTo: container.trailingAnchor),

            scroll.topAnchor.constraint(equalTo: sep.bottomAnchor, constant: 2),
            scroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor),

            container.widthAnchor.constraint(equalToConstant: panelWidth),
            container.heightAnchor.constraint(equalToConstant: 260),
        ])

        self.view = container
        self.preferredContentSize = NSSize(width: panelWidth, height: 260)
    }

    // MARK: - Suche

    private func filter(_ text: String) {
        let query = text.lowercased()
        filtered = query.isEmpty
            ? allOptions
            : allOptions.filter { $0.lowercased().contains(query) }
        tableView.reloadData()
        if !filtered.isEmpty { tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false) }
    }

    // Enter im Suchfeld → erste Zeile übernehmen
    private func handle(_ commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)), searchBox.text.isEmpty {
            cancelOperation(nil)
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            confirmSelection()
            return true
        }
        if commandSelector == #selector(NSResponder.moveDown(_:)) {
            guard !filtered.isEmpty else { return true }
            let next = min(tableView.selectedRow + 1, filtered.count - 1)
            tableView.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
            tableView.scrollRowToVisible(next)
            return true
        }
        if commandSelector == #selector(NSResponder.moveUp(_:)) {
            guard !filtered.isEmpty else { return true }
            let prev = max(tableView.selectedRow - 1, 0)
            tableView.selectRowIndexes(IndexSet(integer: prev), byExtendingSelection: false)
            tableView.scrollRowToVisible(prev)
            return true
        }
        return false
    }

    @objc private func rowClicked() { confirmSelection() }

    private func confirmSelection() {
        let row = tableView.selectedRow
        guard row >= 0, row < filtered.count else { return }
        onSelect(filtered[row])
    }

    // MARK: - NSTableViewDataSource / Delegate

    func numberOfRows(in tableView: NSTableView) -> Int { filtered.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("cell")
        let cell = tableView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView
                ?? {
                    let v = NSTableCellView()
                    let tf = NSTextField(labelWithString: "")
                    tf.translatesAutoresizingMaskIntoConstraints = false
                    tf.lineBreakMode = .byTruncatingTail
                    v.addSubview(tf)
                    v.textField = tf
                    NSLayoutConstraint.activate([
                        tf.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 16),
                        tf.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -16),
                        tf.centerYAnchor.constraint(equalTo: v.centerYAnchor),
                    ])
                    v.identifier = id
                    return v
                }()
        cell.textField?.stringValue = filtered[row]
        cell.textField?.font = .systemFont(ofSize: 13)
        return cell
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { SoftRowView() }

    func tableViewSelectionDidChange(_ notification: Notification) {
        // Nur visuelles Highlighting – Auswahl erst bei Enter/Klick bestätigen.
        // Hier KEIN onSelect(), sonst schließt sich der Picker beim programmatischen
        // selectRowIndexes(0) in filter(_:).
    }
}
