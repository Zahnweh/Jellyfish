import Cocoa

// MARK: - Safe array subscript

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - Custom pasteboard type for snippet drag

private extension NSPasteboard.PasteboardType {
    static let snippetID = NSPasteboard.PasteboardType("de.extragroup.jellyfish.snippet-id")
}

// MARK: - Trigger pill view

/// Kürzel eines Bausteins als kleine Kapsel.
final class TriggerPillView: SurfaceView {
    private let label = NSTextField.label(size: 11, color: Theme.muted)

    var text: String {
        get { label.stringValue }
        set {
            label.stringValue = newValue
            isHidden = newValue.isEmpty
        }
    }

    init() {
        super.init(fill: Theme.field, radius: 6)
        label.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 20),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        setContentHuggingPriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError() }
}

// MARK: - Tree node for folder outline view

final class FolderItem {
    let folderId: UUID?
    let name: String
    let isShared: Bool
    var children: [FolderItem] = []

    init(folderId: UUID?, name: String, isShared: Bool = false) {
        self.folderId = folderId
        self.name = name
        self.isShared = isShared
    }
}

// MARK: - Folder cell

private final class FolderCellView: NSTableCellView {
    private let icon = NSImageView()
    private let nameLabel = NSTextField.label()
    private let countLabel = NSTextField.label(size: 11.5, color: .tertiaryLabelColor)

    override init(frame: NSRect) {
        super.init(frame: frame)
        icon.translatesAutoresizingMaskIntoConstraints = false
        countLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        countLabel.setContentHuggingPriority(.required, for: .horizontal)
        [icon, nameLabel, countLabel].forEach(addSubview)
        textField = nameLabel
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 16),
            icon.heightAnchor.constraint(equalToConstant: 16),
            nameLabel.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            nameLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            countLabel.leadingAnchor.constraint(greaterThanOrEqualTo: nameLabel.trailingAnchor, constant: 6),
            countLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            countLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(name: String, isAll: Bool, isShared: Bool, count: Int, isSelected: Bool) {
        nameLabel.stringValue = name
        nameLabel.font = .systemFont(ofSize: 13, weight: isSelected ? .semibold : .regular)
        icon.image = (isAll ? LucideIcon.layers : isShared ? .users : .folder)
            .image(size: 16, description: isShared ? "Mit Team geteilt" : nil)
        icon.contentTintColor = isSelected ? Theme.accent : Theme.muted
        icon.toolTip = isShared ? "Mit Team geteilt" : nil
        countLabel.stringValue = count == 0 ? "" : "\(count)"
    }
}

// MARK: - Left column: folder list

/// Rückt Pfeile und Inhalte so ein, dass sie in der abgerundeten Markierung liegen.
private final class InsetOutlineView: NSOutlineView {
    override func frameOfOutlineCell(atRow row: Int) -> NSRect {
        let frame = super.frameOfOutlineCell(atRow: row)
        return frame.isEmpty ? frame : frame.offsetBy(dx: 7, dy: 0)
    }

    override func frameOfCell(atColumn column: Int, row: Int) -> NSRect {
        var frame = super.frameOfCell(atColumn: column, row: row)
        frame.origin.x += 7
        frame.size.width -= 7
        return frame
    }
}

/// Zeigt eine Rückfrage. Tests setzen etwas ein, das ohne Fenster antwortet.
typealias AlertPresenter = (NSAlert, NSWindow, @escaping (NSApplication.ModalResponse) -> Void) -> Void
let showAlertAsSheet: AlertPresenter = { alert, window, answer in
    alert.beginSheetModal(for: window, completionHandler: answer)
}

private extension NSTableView {
    /// Zeile, auf die sich eine Aktion bezieht: im Kontextmenü die angeklickte, sonst die markierte.
    func targetRow(for sender: Any?) -> Int {
        sender is NSMenuItem ? clickedRow : selectedRow
    }
}

final class FolderViewController: NSViewController {
    var presentAlert: AlertPresenter = showAlertAsSheet
    weak var delegate: FolderViewControllerDelegate?

    private var outlineView: NSOutlineView!
    private var scrollView: NSScrollView!
    private var removeButton: NSButton!
    private var rootItems: [FolderItem] = []

    var selectedFolderId: UUID? {
        guard outlineView.selectedRow >= 0,
              let item = outlineView.item(atRow: outlineView.selectedRow) as? FolderItem
        else { return nil }
        return item.folderId
    }

    override func loadView() {
        let effectView = NSVisualEffectView()
        effectView.material = .sidebar
        effectView.blendingMode = .behindWindow
        view = effectView
        view.translatesAutoresizingMaskIntoConstraints = false
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildUI()
        reload()
    }

    private func buildUI() {
        outlineView = InsetOutlineView()
        outlineView.headerView = nil
        outlineView.rowHeight = 32
        outlineView.intercellSpacing = .zero
        outlineView.dataSource = self
        outlineView.delegate = self
        outlineView.allowsEmptySelection = false
        outlineView.focusRingType = .none
        outlineView.indentationPerLevel = 16
        outlineView.autoresizesOutlineColumn = false
        outlineView.doubleAction = #selector(renameSelected)
        outlineView.target = self
        outlineView.style = .plain
        outlineView.backgroundColor = .clear

        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("folder"))
        col.isEditable = false
        col.resizingMask = .autoresizingMask
        outlineView.addTableColumn(col)
        outlineView.outlineTableColumn = col

        scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.documentView = outlineView
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        let title = NSTextField.label("Ordner", size: 11.5, weight: .semibold, color: Theme.muted)
        let addButton = FlatButton(icon: .folderPlus, tooltip: "Ordner hinzufügen", target: self, action: #selector(addFolder))
        removeButton = FlatButton(icon: .trash2, tooltip: "Ordner löschen", target: self, action: #selector(removeFolder))
        let settingsButton = FlatButton("Einstellungen", icon: .settings, tooltip: "Einstellungen öffnen",
                                        target: SnippetEditorWindowController.shared,
                                        action: #selector(SnippetEditorWindowController.showPreferences))
        [title, addButton, removeButton, settingsButton].forEach { view.addSubview($0) }

        NSLayoutConstraint.activate([
            // Platz für die Fensterknöpfe
            title.topAnchor.constraint(equalTo: view.topAnchor, constant: 52),
            title.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            addButton.centerYAnchor.constraint(equalTo: title.centerYAnchor),
            addButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),

            scrollView.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 10),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: settingsButton.topAnchor, constant: -8),

            settingsButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            settingsButton.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -10),
            removeButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            removeButton.centerYAnchor.constraint(equalTo: settingsButton.centerYAnchor),
        ])

        let subfolderItem = NSMenuItem("Unterordner erstellen", icon: .folderPlus, action: #selector(addSubfolder))
        subfolderItem.target = self
        let renameItem = NSMenuItem("Umbenennen", icon: .pencil, action: #selector(renameSelected))
        renameItem.target = self
        let shareItem = NSMenuItem("Mit Team teilen", icon: .users, action: #selector(toggleShared))
        shareItem.target = self
        let deleteItem = NSMenuItem("Löschen", icon: .trash2, action: #selector(removeFolder))
        deleteItem.target = self

        let menu = NSMenu()
        // Sonst schaltet AppKit die in menuNeedsUpdate gesperrten Einträge wieder frei.
        menu.autoenablesItems = false
        menu.addItem(subfolderItem)
        menu.addItem(renameItem)
        menu.addItem(.separator())
        menu.addItem(shareItem)
        menu.addItem(.separator())
        menu.addItem(deleteItem)
        menu.delegate = self
        outlineView.menu = menu

        outlineView.registerForDraggedTypes([.snippetID])
    }

    func reload() {
        let previousId = selectedFolderId
        buildTree()
        outlineView?.reloadData()
        outlineView?.expandItem(nil, expandChildren: true)
        if let fid = previousId {
            restoreSelection(folderId: fid)
        } else if (outlineView?.selectedRow ?? -1) < 0 {
            outlineView?.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }
        updateButtons()
    }

    private func buildTree() {
        let folders = SnippetManager.shared.folders
        var items: [UUID: FolderItem] = [:]
        for f in folders { items[f.id] = FolderItem(folderId: f.id, name: f.name, isShared: f.isShared) }
        var topLevel: [FolderItem] = []
        for f in folders {
            guard let item = items[f.id] else { continue }
            if let pid = f.parentId, let parent = items[pid] {
                parent.children.append(item)
            } else {
                topLevel.append(item)
            }
        }
        rootItems = [FolderItem(folderId: nil, name: "Alle")] + topLevel
    }

    private func restoreSelection(folderId: UUID) {
        for row in 0..<(outlineView?.numberOfRows ?? 0) {
            if let item = outlineView.item(atRow: row) as? FolderItem, item.folderId == folderId {
                outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                return
            }
        }
        outlineView?.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
    }

    private func updateButtons() {
        let row = outlineView?.selectedRow ?? -1
        removeButton?.isEnabled = row >= 0 &&
            (outlineView.item(atRow: row) as? FolderItem)?.folderId != nil
    }

    @objc private func addFolder() {
        promptName(title: "Neuer Ordner") { [weak self] name in
            _ = SnippetManager.shared.addFolder(name: name, parentId: nil)
            self?.reload()
            self?.delegate?.folderSelectionChanged()
        }
    }

    @objc private func addSubfolder(_ sender: Any?) {
        guard let item = outlineView.item(atRow: outlineView.targetRow(for: sender)) as? FolderItem,
              let parentId = item.folderId else { return }
        promptName(title: "Neuer Unterordner") { [weak self] name in
            _ = SnippetManager.shared.addFolder(name: name, parentId: parentId)
            self?.reload()
            self?.delegate?.folderSelectionChanged()
        }
    }

    private func promptName(title: String, completion: @escaping (String) -> Void) {
        let alert = NSAlert()
        alert.messageText = title
        alert.addButton(withTitle: "Anlegen")
        alert.addButton(withTitle: "Abbrechen")
        let tf = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        tf.placeholderString = "Name"
        alert.accessoryView = tf
        guard let window = view.window else { return }
        alert.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            let name = tf.stringValue.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return }
            completion(name)
        }
        tf.becomeFirstResponder()
    }

    @objc private func removeFolder(_ sender: Any?) {
        guard let item = outlineView.item(atRow: outlineView.targetRow(for: sender)) as? FolderItem,
              let folderId = item.folderId,
              let folder = SnippetManager.shared.folders.first(where: { $0.id == folderId })
        else { return }

        // removeFolder nimmt alle Unterordner mit, also zählen sie hier auch.
        let subfolders = SnippetManager.shared.descendantFolderIds(of: folderId)
        let direct = SnippetManager.shared.snippets.filter { $0.folderId == folderId }.count
        let nested = SnippetManager.shared.snippets.filter { $0.folderId.map(subfolders.contains) ?? false }.count
        let contents = Self.describeContents(direct: direct, nested: nested, subfolders: subfolders.count)
        guard let window = view.window else { return }

        func doRemove(moveToRoot: Bool) {
            SnippetManager.shared.removeFolder(id: folderId, moveToRoot: moveToRoot)
            self.reload()
            self.outlineView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            self.delegate?.folderSelectionChanged()
        }

        if direct + nested == 0 {
            let alert = NSAlert()
            alert.messageText = "Ordner \u{201E}\(folder.name)\u{201C} löschen?"
            alert.informativeText = contents
            alert.addButton(withTitle: "Löschen")
            alert.addButton(withTitle: "Abbrechen")
            presentAlert(alert, window) { response in
                guard response == .alertFirstButtonReturn else { return }
                doRemove(moveToRoot: true)
            }
        } else {
            let alert = NSAlert()
            alert.messageText = "Ordner \u{201E}\(folder.name)\u{201C} löschen?"
            alert.informativeText = contents
            alert.addButton(withTitle: "In »Alle« verschieben")
            alert.addButton(withTitle: "Alle löschen")
            alert.addButton(withTitle: "Abbrechen")
            presentAlert(alert, window) { response in
                switch response {
                case .alertFirstButtonReturn:  doRemove(moveToRoot: true)
                case .alertSecondButtonReturn: doRemove(moveToRoot: false)
                default: break
                }
            }
        }
    }

    private static func describeContents(direct: Int, nested: Int, subfolders: Int) -> String {
        let total = direct + nested
        let snippetText = total == 1 ? "1 Textbaustein" : "\(total) Textbausteine"
        guard subfolders > 0 else {
            if total == 0 { return "Der Ordner ist leer." }
            return "\(snippetText) \(total == 1 ? "ist" : "sind") in diesem Ordner."
        }
        guard total > 0 else {
            return "Der Ordner enthält keine Textbausteine. "
                + "\(subfolders) Unterordner \(subfolders == 1 ? "wird" : "werden") mitgelöscht."
        }
        let place = "in \(subfolders) \(subfolders == 1 ? "Unterordner" : "Unterordnern")"
        let distribution = direct == 0 ? " \(place)" : ", davon \(nested) \(place)"
        return snippetText + distribution + ". "
            + (subfolders == 1 ? "Der Unterordner wird" : "Die Unterordner werden") + " in jedem Fall mitgelöscht."
    }

    @objc private func toggleShared(_ sender: Any?) {
        guard let item = outlineView.item(atRow: outlineView.targetRow(for: sender)) as? FolderItem,
              let folderId = item.folderId else { return }
        SnippetManager.shared.toggleShared(folderId: folderId)
        reload()
        delegate?.folderSelectionChanged()
    }

    @objc private func renameSelected(_ sender: Any?) {
        guard let item = outlineView.item(atRow: outlineView.targetRow(for: sender)) as? FolderItem,
              let folderId = item.folderId,
              let folder = SnippetManager.shared.folders.first(where: { $0.id == folderId })
        else { return }

        let alert = NSAlert()
        alert.messageText = "Ordner umbenennen"
        alert.addButton(withTitle: "Umbenennen")
        alert.addButton(withTitle: "Abbrechen")
        let tf = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        tf.stringValue = folder.name
        alert.accessoryView = tf
        guard let window = view.window else { return }
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            let name = tf.stringValue.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return }
            SnippetManager.shared.renameFolder(id: folderId, newName: name)
            self?.reload()
            self?.delegate?.folderSelectionChanged()
        }
        tf.becomeFirstResponder()
    }
}

extension FolderViewController: NSOutlineViewDataSource, NSOutlineViewDelegate {
    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        item == nil ? rootItems.count : (item as! FolderItem).children.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        item == nil ? rootItems[index] : (item as! FolderItem).children[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        !(item as! FolderItem).children.isEmpty
    }

    func outlineView(_ outlineView: NSOutlineView,
                     viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        let fi = item as! FolderItem
        let id = NSUserInterfaceItemIdentifier("FolderCell")
        let cell: FolderCellView
        if let existing = outlineView.makeView(withIdentifier: id, owner: self) as? FolderCellView {
            cell = existing
        } else {
            cell = FolderCellView()
            cell.identifier = id
        }
        configure(cell, for: fi)
        return cell
    }

    private func configure(_ cell: FolderCellView, for item: FolderItem) {
        let count: Int
        if let folderId = item.folderId {
            let ids = SnippetManager.shared.descendantFolderIds(of: folderId).union([folderId])
            count = SnippetManager.shared.snippets.filter { $0.folderId.map(ids.contains) ?? false }.count
        } else {
            count = SnippetManager.shared.snippets.count
        }
        cell.configure(name: item.folderId == nil ? "Alle" : item.name, isAll: item.folderId == nil,
                       isShared: item.isShared, count: count,
                       isSelected: outlineView.row(forItem: item) == outlineView.selectedRow)
    }

    /// Zähler und Hervorhebung auffrischen, ohne Auswahl und Aufklappzustand anzufassen.
    func refreshCells() {
        outlineView?.enumerateAvailableRowViews { _, row in
            guard let item = self.outlineView.item(atRow: row) as? FolderItem,
                  let cell = self.outlineView.view(atColumn: 0, row: row, makeIfNecessary: false) as? FolderCellView
            else { return }
            self.configure(cell, for: item)
        }
    }

    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? { SoftRowView() }

    func outlineView(_ outlineView: NSOutlineView, didAdd rowView: NSTableRowView, forRow row: Int) {
        // Aufklapp-Pfeil durch die Lucide-Variante ersetzen
        for case let button as NSButton in rowView.subviews {
            button.image = LucideIcon.chevronRight.image(size: 12, strokeWidth: 2.25)
            button.alternateImage = LucideIcon.chevronDown.image(size: 12, strokeWidth: 2.25)
        }
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        updateButtons()
        refreshCells()
        delegate?.folderSelectionChanged()
    }

    // MARK: Drag-to-folder drop

    func outlineView(_ outlineView: NSOutlineView,
                     validateDrop info: NSDraggingInfo,
                     proposedItem item: Any?,
                     proposedChildIndex index: Int) -> NSDragOperation {
        guard item is FolderItem else { return [] }
        outlineView.setDropItem(item, dropChildIndex: -1)
        return .move
    }

    func outlineView(_ outlineView: NSOutlineView,
                     acceptDrop info: NSDraggingInfo,
                     item: Any?, childIndex index: Int) -> Bool {
        guard let fi = item as? FolderItem,
              let idStr = info.draggingPasteboard.string(forType: .snippetID),
              let snippetID = UUID(uuidString: idStr),
              var snippet = SnippetManager.shared.snippets.first(where: { $0.id == snippetID })
        else { return false }
        snippet.folderId = fi.folderId
        SnippetManager.shared.update(snippet)
        delegate?.folderSelectionChanged()
        return true
    }
}

extension FolderViewController: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        let row = outlineView.clickedRow
        guard let fi = outlineView.item(atRow: row) as? FolderItem,
              let _ = fi.folderId else {
            menu.items.forEach { $0.isEnabled = false }
            return
        }
        let hasTeamFolder = SnippetManager.shared.teamFolderURL != nil
        for item in menu.items {
            if item.action == #selector(toggleShared) {
                item.isEnabled = hasTeamFolder
                item.title = fi.isShared ? "Nicht mehr mit Team teilen" : "Mit Team teilen"
            } else if item.isSeparatorItem {
                // keep separators as-is
            } else {
                item.isEnabled = true
            }
        }
    }
}

protocol FolderViewControllerDelegate: AnyObject {
    func folderSelectionChanged()
}

// MARK: - Middle column: snippet list

final class SnippetListViewController: NSViewController {
    var presentAlert: AlertPresenter = showAlertAsSheet
    weak var delegate: SnippetListViewControllerDelegate?

    private var tableView: NSTableView!
    private var scrollView: NSScrollView!
    private var searchBox: FieldBox!
    private var titleLabel: NSTextField!
    private var countLabel: NSTextField!
    private var emptyLabel: NSTextField!
    private var filteredSnippets: [Snippet] = []
    /// Beim Neuladen verliert die Tabelle kurz ihre Auswahl. Das soll den Editor nicht zurücksetzen.
    private var isReloading = false
    var currentFolderId: UUID? = nil  // nil = "Alle"

    var selectedSnippet: Snippet? {
        filteredSnippets[safe: tableView.selectedRow]
    }

    override func loadView() {
        view = SurfaceView(fill: Theme.column)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildUI()
        reload()
    }

    private func buildUI() {
        titleLabel = .label("Alle", size: 17, weight: .semibold)
        countLabel = .label(size: 12, color: Theme.muted)
        let newButton = FlatButton("Neu", icon: .plus, look: .primary, tooltip: "Neuer Textbaustein", iconSize: 14,
                                   target: self, action: #selector(addSnippet))

        searchBox = FieldBox(placeholder: "Suchen", icon: .search, isClearable: true)
        searchBox.onChange = { [weak self] _ in self?.reload() }

        tableView = NSTableView()
        tableView.headerView = nil
        tableView.rowHeight = 58
        tableView.intercellSpacing = .zero
        tableView.style = .plain
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.allowsEmptySelection = true
        tableView.focusRingType = .none
        tableView.registerForDraggedTypes([.snippetID])
        tableView.setDraggingSourceOperationMask(.move, forLocal: true)

        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("snippet"))
        col.isEditable = false
        tableView.addTableColumn(col)

        // Context menu
        let ctxMenu = NSMenu()
        let duplicateItem = NSMenuItem("Duplizieren", icon: .copy, action: #selector(duplicateSelected))
        duplicateItem.target = self
        ctxMenu.addItem(duplicateItem)
        ctxMenu.addItem(.separator())
        let deleteItem = NSMenuItem("Löschen", icon: .trash2, action: #selector(deleteSelected))
        deleteItem.target = self
        ctxMenu.addItem(deleteItem)
        tableView.menu = ctxMenu

        scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.documentView = tableView
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        emptyLabel = .label(color: Theme.muted)
        emptyLabel.isHidden = true

        [titleLabel, countLabel, newButton, searchBox, scrollView, emptyLabel].forEach { view.addSubview($0) }
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.topAnchor, constant: 34),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: newButton.leadingAnchor, constant: -8),
            countLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 1),
            countLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            countLabel.trailingAnchor.constraint(lessThanOrEqualTo: newButton.leadingAnchor, constant: -8),
            newButton.topAnchor.constraint(equalTo: titleLabel.topAnchor, constant: 4),
            newButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),

            searchBox.topAnchor.constraint(equalTo: countLabel.bottomAnchor, constant: 14),
            searchBox.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            searchBox.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),

            scrollView.topAnchor.constraint(equalTo: searchBox.bottomAnchor, constant: 10),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyLabel.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 40),
        ])
    }

    /// Die Auswahl hängt am Baustein, nicht an der Zeile: Beim Filtern verrutschen die Zeilen.
    func reload() {
        let selectedId = selectedSnippet?.id
        let all = SnippetManager.shared.snippets
        let term = searchBox?.text.lowercased() ?? ""
        if !term.isEmpty {
            filteredSnippets = all.filter {
                $0.trigger.lowercased().contains(term) ||
                $0.name.lowercased().contains(term) ||
                $0.expansion.lowercased().contains(term)
            }
        } else if let fid = currentFolderId {
            let descendants = SnippetManager.shared.descendantFolderIds(of: fid)
            filteredSnippets = all.filter { $0.folderId == fid || descendants.contains($0.folderId ?? UUID()) }
        } else {
            filteredSnippets = all
        }
        isReloading = true
        tableView?.reloadData()
        if let selectedId { selectSnippet(id: selectedId) }
        isReloading = false
        if selectedId != nil { reportSelection() }
        updateHeader()
    }

    private func updateHeader() {
        guard isViewLoaded else { return }
        let isSearching = !searchBox.text.isEmpty
        let folder = SnippetManager.shared.folders.first { $0.id == currentFolderId }
        titleLabel.stringValue = isSearching ? "Suche" : folder?.name ?? "Alle"
        let count = filteredSnippets.count
        countLabel.stringValue = isSearching ? "\(count) Treffer" : "\(count) \(count == 1 ? "Baustein" : "Bausteine")"
        emptyLabel.stringValue = isSearching ? "Nichts gefunden" : "Noch keine Bausteine"
        emptyLabel.isHidden = count > 0
    }

    func reloadCurrentSelection() {
        let row = tableView?.selectedRow ?? -1
        guard row >= 0, row < filteredSnippets.count else { return }
        // Sync filteredSnippets[row] with the saved version so the cell
        // reflects the latest name/expansion without a full reload.
        if let updated = SnippetManager.shared.snippets.first(where: { $0.id == filteredSnippets[row].id }) {
            filteredSnippets[row] = updated
        }
        tableView?.reloadData(forRowIndexes: IndexSet(integer: row),
                              columnIndexes: IndexSet(integer: 0))
    }

    @objc func deleteSelected(_ sender: Any?) {
        guard let snippet = filteredSnippets[safe: tableView.targetRow(for: sender)],
              let window = view.window else { return }
        let title = [snippet.name, snippet.trigger].first { !$0.isEmpty } ?? "Neuer Textbaustein"
        let alert = NSAlert()
        alert.messageText = "Textbaustein \u{201E}\(title)\u{201C} löschen?"
        alert.informativeText = "Das lässt sich nicht rückgängig machen."
        alert.addButton(withTitle: "Löschen")
        alert.addButton(withTitle: "Abbrechen")
        presentAlert(alert, window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            self?.delete(id: snippet.id)
        }
    }

    private func delete(id: UUID) {
        let selectedId = selectedSnippet?.id
        SnippetManager.shared.remove(id: id)
        reload()
        // Die Zeilen sind verrutscht, deshalb die Auswahl über die ID wiederherstellen.
        selectSnippet(id: selectedId == id ? nil : selectedId)
        if selectedId == id { delegate?.snippetDeselected() }
        delegate?.snippetCountChanged()
        AppDelegate.shared?.statusBar.rebuild()
    }

    func selectSnippet(id: UUID?) {
        guard let id = id else {
            tableView.deselectAll(nil)
            return
        }
        if let idx = filteredSnippets.firstIndex(where: { $0.id == id }) {
            guard tableView.selectedRow != idx else { return }
            tableView.selectRowIndexes(IndexSet(integer: idx), byExtendingSelection: false)
            tableView.scrollRowToVisible(idx)
        } else {
            tableView.deselectAll(nil)
        }
    }

    func selectFirst() {
        guard !filteredSnippets.isEmpty else { return }
        tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
    }

    @objc private func addSnippet() {
        addNewSnippet()
    }

    func addNewSnippet() {
        if !searchBox.text.isEmpty {
            searchBox.text = ""
            reload()
        }
        let snippet = Snippet(trigger: "", expansion: "", name: "", folderId: currentFolderId)
        SnippetManager.shared.add(snippet)
        let idx = filteredSnippets.count
        filteredSnippets.append(snippet)
        tableView.insertRows(at: IndexSet(integer: idx), withAnimation: .slideDown)
        updateHeader()
        delegate?.snippetCountChanged()
        tableView.selectRowIndexes(IndexSet(integer: idx), byExtendingSelection: false)
        tableView.scrollRowToVisible(idx)
        // tableViewSelectionDidChange fires here → delegate?.snippetSelected(snippet)
    }

    @objc func duplicateSelected(_ sender: Any?) {
        guard let snippet = filteredSnippets[safe: tableView.targetRow(for: sender)] else { return }
        let copy = SnippetManager.shared.duplicate(snippet)
        let idx = filteredSnippets.count
        filteredSnippets.append(copy)
        tableView.insertRows(at: IndexSet(integer: idx), withAnimation: .slideDown)
        updateHeader()
        delegate?.snippetCountChanged()
        tableView.selectRowIndexes(IndexSet(integer: idx), byExtendingSelection: false)
        tableView.scrollRowToVisible(idx)
        AppDelegate.shared?.statusBar.rebuild()
        // tableViewSelectionDidChange fires here → delegate?.snippetSelected(copy)
    }
}

extension SnippetListViewController: NSMenuItemValidation {
    /// Rechtsklick neben die Einträge: nichts zum Duplizieren oder Löschen.
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool { tableView.clickedRow >= 0 }
}

extension SnippetListViewController: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int { filteredSnippets.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("SnippetCell")
        let cell: SnippetCellView
        if let existing = tableView.makeView(withIdentifier: id, owner: self) as? SnippetCellView {
            cell = existing
        } else {
            cell = SnippetCellView()
            cell.identifier = id
        }
        let snippet = filteredSnippets[row]
        let texts = snippet.listTexts
        cell.configure(name: texts.title, preview: texts.preview, trigger: snippet.trigger)
        return cell
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { SoftRowView() }

    func tableViewSelectionDidChange(_ notification: Notification) {
        if !isReloading { reportSelection() }
    }

    private func reportSelection() {
        if let snippet = selectedSnippet {
            delegate?.snippetSelected(snippet)
        } else {
            delegate?.snippetDeselected()
        }
    }

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        guard let snippet = filteredSnippets[safe: row] else { return nil }
        let item = NSPasteboardItem()
        item.setString(snippet.id.uuidString, forType: .snippetID)
        return item
    }
}

protocol SnippetListViewControllerDelegate: AnyObject {
    func snippetSelected(_ snippet: Snippet)
    func snippetDeselected()
    func snippetCountChanged()
}

// MARK: - Snippet cell

final class SnippetCellView: NSTableCellView {
    private let nameLabel = NSTextField.label(size: 13.5, weight: .medium)
    private let previewLabel = NSTextField.label(size: 12, color: Theme.muted)
    private let pill = TriggerPillView()

    override init(frame: NSRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setup() {
        // Ein Stack schließt die Lücke, wenn es keine Vorschau gibt.
        let texts = NSStackView(views: [nameLabel, previewLabel])
        texts.orientation = .vertical
        texts.alignment = .leading
        texts.spacing = 3
        texts.translatesAutoresizingMaskIntoConstraints = false
        addSubview(texts)
        addSubview(pill)
        NSLayoutConstraint.activate([
            texts.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            texts.centerYAnchor.constraint(equalTo: centerYAnchor),
            texts.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: pill.leadingAnchor, constant: -8),
            pill.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            pill.centerYAnchor.constraint(equalTo: nameLabel.centerYAnchor),
            pill.widthAnchor.constraint(lessThanOrEqualToConstant: 110),
        ])
    }

    func configure(name: String, preview: String, trigger: String) {
        nameLabel.stringValue = name
        previewLabel.stringValue = preview
        previewLabel.isHidden = preview.isEmpty
        pill.text = trigger
    }
}

// MARK: - Window controller

class SnippetEditorWindowController: NSObject, NSWindowDelegate {
    static let shared = SnippetEditorWindowController()

    private(set) var window: NSWindow?
    private var folderVC: FolderViewController!
    private var listVC: SnippetListViewController!
    private(set) var editorVC: SnippetEditorViewController!

    override init() {
        super.init()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(reloadFromExternalChange),
            name: .snippetsDidReloadExternally,
            object: nil
        )
    }

    @objc private func reloadFromExternalChange() {
        guard window != nil else { return }
        folderVC?.reload()
        listVC?.reload()
    }

    func showAddMode() {
        present()
        listVC.reload()
        listVC.addNewSnippet()
    }

    func showManageMode() {
        present()
        if listVC.selectedSnippet == nil { listVC.selectFirst() }
    }

    private func present() {
        if window == nil { buildWindow() }
        installMainMenu()
        window?.makeKeyAndOrderFront(nil)
        applyFirstLaunchSizeIfNeeded()
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func applyFirstLaunchSizeIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: "JellyfishMainWindowSized"),
              let w = window,
              let screen = NSScreen.main else { return }
        let sf = screen.visibleFrame
        let width  = (sf.width  * 0.7).rounded()
        let height = (sf.height * 0.7).rounded()
        let x = (sf.minX + (sf.width  - width)  / 2).rounded()
        let y = (sf.minY + (sf.height - height) / 2).rounded()
        w.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
        UserDefaults.standard.set(true, forKey: "JellyfishMainWindowSized")
    }

    func installMainMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem(); mainMenu.addItem(appItem)
        let appMenu = NSMenu()

        let aboutItem = NSMenuItem(title: "Über Jellyfish",
                                   action: #selector(showAbout),
                                   keyEquivalent: "")
        aboutItem.target = self
        aboutItem.image = LucideIcon.info.image(size: 14)
        appMenu.addItem(aboutItem)

        appMenu.addItem(.separator())

        let prefsItem = NSMenuItem(title: "Einstellungen…",
                                   action: #selector(showPreferences),
                                   keyEquivalent: ",")
        prefsItem.target = self
        prefsItem.image = LucideIcon.settings.image(size: 14)
        appMenu.addItem(prefsItem)

        appMenu.addItem(.separator())

        appMenu.addItem(NSMenuItem(title: "Jellyfish ausblenden",
                                   action: #selector(NSApplication.hide(_:)),
                                   keyEquivalent: "h"))

        let hideOthersItem = NSMenuItem(title: "Andere ausblenden",
                                        action: #selector(NSApplication.hideOtherApplications(_:)),
                                        keyEquivalent: "h")
        hideOthersItem.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthersItem)

        appMenu.addItem(NSMenuItem(title: "Alle einblenden",
                                   action: #selector(NSApplication.unhideAllApplications(_:)),
                                   keyEquivalent: ""))

        appMenu.addItem(.separator())

        appMenu.addItem(NSMenuItem(title: "Jellyfish beenden",
                                   action: #selector(NSApplication.terminate(_:)),
                                   keyEquivalent: "q"))
        appItem.submenu = appMenu

        let fileItem = NSMenuItem(); mainMenu.addItem(fileItem)
        let fileMenu = NSMenu(title: "Ablage")
        fileMenu.addItem(NSMenuItem(title: "Schließen",
                                    action: #selector(NSWindow.performClose(_:)),
                                    keyEquivalent: "w"))
        fileMenu.addItem(.separator())
        let importItem = NSMenuItem(title: "Importieren…",
                                    action: #selector(importCSVAction),
                                    keyEquivalent: "")
        importItem.target = self
        importItem.image = LucideIcon.download.image(size: 14)
        fileMenu.addItem(importItem)
        let importTEItem = NSMenuItem(title: "TextExpander importieren…",
                                      action: #selector(importTextExpanderAction),
                                      keyEquivalent: "")
        importTEItem.target = self
        importTEItem.image = LucideIcon.download.image(size: 14)
        fileMenu.addItem(importTEItem)
        fileMenu.addItem(.separator())
        let exportItem = NSMenuItem(title: "Exportieren…",
                                    action: #selector(exportCSVAction),
                                    keyEquivalent: "")
        exportItem.target = self
        exportItem.image = LucideIcon.upload.image(size: 14)
        fileMenu.addItem(exportItem)
        fileItem.submenu = fileMenu

        let editItem = NSMenuItem(); mainMenu.addItem(editItem)
        let editMenu = NSMenu(title: "Bearbeiten")
        editMenu.addItem(NSMenuItem(title: "Rückgängig", action: Selector(("undo:")), keyEquivalent: "z"))
        editMenu.addItem(NSMenuItem(title: "Wiederholen", action: Selector(("redo:")), keyEquivalent: "Z"))
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "Ausschneiden", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "Kopieren", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "Einsetzen", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "Alles auswählen", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = editMenu

        NSApp.mainMenu = mainMenu
    }

    @objc func showAbout() {
        AboutWindowController.shared.show()
    }

    @objc func showPreferences() {
        PreferencesWindowController.shared.show()
    }

    // MARK: - Import / Export

    @objc private func importCSVAction() {
        showManageMode()
        guard let w = window else { return }
        ImportExportController.runImport(convertTextExpander: false, window: w) { [weak self] folderId in
            self?.reloadAfterImport(selectFolderId: folderId)
        }
    }

    @objc private func importTextExpanderAction() {
        showManageMode()
        guard let w = window else { return }
        ImportExportController.runImport(convertTextExpander: true, window: w) { [weak self] folderId in
            self?.reloadAfterImport(selectFolderId: folderId)
        }
    }

    @objc private func exportCSVAction() {
        showManageMode()
        guard let w = window else { return }

        // Aktuell sichtbare Bausteine (abhängig von Ordnerauswahl)
        let currentFolderId = listVC.currentFolderId
        let allSnippets = SnippetManager.shared.snippets
        let toExport: [Snippet]
        let suggestedName: String

        if let fid = currentFolderId {
            let descendants = SnippetManager.shared.descendantFolderIds(of: fid)
            toExport = allSnippets.filter { $0.folderId == fid || descendants.contains($0.folderId ?? UUID()) }
            suggestedName = SnippetManager.shared.folders.first(where: { $0.id == fid })?.name ?? "Bausteine"
        } else {
            toExport = allSnippets
            suggestedName = "Alle-Bausteine"
        }

        ImportExportController.runExport(snippets: toExport, suggestedName: suggestedName, window: w)
    }

    private func reloadAfterImport(selectFolderId: UUID?) {
        folderVC.reload()
        listVC.currentFolderId = selectFolderId
        listVC.reload()
        AppDelegate.shared?.statusBar.rebuild()
    }

    func buildWindow() {
        folderVC = FolderViewController()
        listVC = SnippetListViewController()
        editorVC = SnippetEditorViewController()
        editorVC.listVC = listVC

        // Use NSSplitView directly (frame-based) instead of NSSplitViewController
        // (Auto Layout). NSSplitViewController creates internal width constraints
        // that fight user drags and cause snap-back on release.
        let sv = NSSplitView()
        sv.isVertical = true
        sv.dividerStyle = .thin
        sv.delegate = self

        // addChild before accessing .view so the lifecycle is wired up first.
        // Accessing .view triggers loadView → viewDidLoad on each VC.
        let containerVC = NSViewController()
        containerVC.addChild(folderVC)
        containerVC.addChild(listVC)
        containerVC.addChild(editorVC)

        // Set explicit initial frames so NSSplitView has a valid starting layout.
        // The split view uses these widths on the first run; autosave overrides on
        // subsequent runs. Heights are corrected automatically when the window shows.
        let h = CGFloat(700)
        let d = CGFloat(1)  // thin divider
        folderVC.view.frame = NSRect(x: 0,               y: 0, width: 210, height: h)
        listVC.view.frame   = NSRect(x: 210 + d,         y: 0, width: 290, height: h)
        editorVC.view.frame = NSRect(x: 210 + d + 290 + d, y: 0, width: 638, height: h)
        sv.addSubview(folderVC.view)
        sv.addSubview(listVC.view)
        sv.addSubview(editorVC.view)

        // New autosave name — older entries hold corrupted zero positions or
        // widths that are too narrow for the current layout.
        sv.autosaveName = NSSplitView.AutosaveName("JellyfishSplitViewColumns3")
        containerVC.view = sv

        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1140, height: 700),
            styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        w.title = "Jellyfish"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.backgroundColor = Theme.canvas
        w.delegate = self
        w.isReleasedWhenClosed = false
        w.minSize = NSSize(width: 820, height: 480)
        w.contentViewController = containerVC

        w.setFrameAutosaveName("JellyfishMainWindow")

        window = w

        // Delegates wired after views are loaded so viewDidLoad callbacks
        // don't fire into uninitialised outlets.
        folderVC.delegate = self
        listVC.delegate = self
    }

    func windowWillClose(_ notification: Notification) {
        // Auto-save is already continuous; just ensure everything is flushed
        SnippetManager.shared.save()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            NSApp.setActivationPolicy(.accessory)
            AppDelegate.shared?.keyboardMonitor.ensureEnabled()
        }
    }
}

extension SnippetEditorWindowController: NSSplitViewDelegate {
    func splitView(_ splitView: NSSplitView,
                   constrainMinCoordinate proposedMin: CGFloat,
                   ofSubviewAt dividerIndex: Int) -> CGFloat {
        let d = splitView.dividerThickness
        switch dividerIndex {
        case 0: return 180
        case 1: return splitView.subviews[0].frame.maxX + d + 220
        default: return proposedMin
        }
    }

    func splitView(_ splitView: NSSplitView,
                   constrainMaxCoordinate proposedMax: CGFloat,
                   ofSubviewAt dividerIndex: Int) -> CGFloat {
        switch dividerIndex {
        case 0: return 280
        case 1: return splitView.frame.width - 400
        default: return proposedMax
        }
    }

    // Only the editor (rightmost) column absorbs window-resize changes.
    func splitView(_ splitView: NSSplitView,
                   shouldAdjustSizeOfSubview view: NSView) -> Bool {
        return view === editorVC?.view
    }
}

extension SnippetEditorWindowController: FolderViewControllerDelegate {
    func folderSelectionChanged() {
        listVC.currentFolderId = folderVC.selectedFolderId
        listVC.reload()
        // Ohne Auswahl bliebe der Editor leer, obwohl der Ordner Bausteine enthält.
        if listVC.selectedSnippet == nil { listVC.selectFirst() }
        if listVC.selectedSnippet == nil { editorVC.showEmpty() }
        folderVC.refreshCells()
    }
}

extension SnippetEditorWindowController: SnippetListViewControllerDelegate {
    func snippetSelected(_ snippet: Snippet) {
        editorVC.show(snippet)
    }

    func snippetDeselected() {
        editorVC.showEmpty()
    }

    func snippetCountChanged() {
        folderVC.refreshCells()
    }
}
