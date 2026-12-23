import Cocoa

// MARK: - Individual result row

private final class SearchResultCellView: SurfaceView {
    static let height: CGFloat = 50

    var onSelect: (() -> Void)?
    var onHover: (() -> Void)?

    init(snippet: Snippet) {
        super.init(radius: Theme.controlRadius)
        translatesAutoresizingMaskIntoConstraints = true

        let texts = snippet.listTexts
        let titleLabel = NSTextField.label(texts.title, size: 13, weight: .medium)
        let previewLabel = NSTextField.label(texts.preview, size: 11.5, color: Theme.muted)
        let pill = TriggerPillView()
        pill.text = snippet.trigger
        [titleLabel, previewLabel, pill].forEach(addSubview)
        NSLayoutConstraint.activate([
            texts.preview.isEmpty ? titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
                : titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: pill.leadingAnchor, constant: -8),
            pill.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            pill.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            previewLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            previewLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            previewLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
        ])
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    required init?(coder: NSCoder) { fatalError() }

    func setHighlighted(_ on: Bool) { fill = on ? Theme.accentSoft : nil }

    override func mouseEntered(with event: NSEvent) { onHover?() }
    override func mouseUp(with event: NSEvent)      { onSelect?() }
}

// MARK: - Search Panel

// NSPanel with .nonactivatingPanel: clicking the panel does NOT activate Jellyfish,
// so the previously focused app keeps keyboard focus → paste lands in the right window.
final class SearchPanel: NSPanel {
    private static let width: CGFloat = 360
    private static let pad: CGFloat = 10
    private static let searchRowHeight: CGFloat = pad + 30 + pad
    private static let maxResults = 8

    var onSelect: ((Snippet) -> Void)?

    private let searchBox = FieldBox(placeholder: "Baustein suchen", icon: .search, isClearable: true)
    private let results = NSView()
    private var cells: [SearchResultCellView] = []
    private var snippets: [Snippet] = []
    private var selectedIndex = -1
    private var clickMonitor: Any?

    // MARK: Init

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Self.width, height: Self.searchRowHeight),
            styleMask:   [.borderless, .nonactivatingPanel],
            backing:     .buffered,
            defer:       false
        )
        level               = .popUpMenu
        isOpaque            = false
        backgroundColor     = .clear
        hasShadow           = true
        isMovable           = false
        collectionBehavior  = [.transient, .ignoresCycle]
        buildContent()
    }

    override var canBecomeKey: Bool { true }

    // MARK: Content setup

    private func buildContent() {
        let root = NSVisualEffectView()
        root.material = .menu
        root.state = .active
        root.wantsLayer = true
        root.layer?.cornerRadius = 14
        root.layer?.cornerCurve = .continuous
        root.layer?.masksToBounds = true

        searchBox.onChange = { [weak self] in self?.updateResults(query: $0) }
        searchBox.onCommand = { [weak self] in self?.handle($0) ?? false }
        results.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(searchBox)
        root.addSubview(results)
        NSLayoutConstraint.activate([
            searchBox.topAnchor.constraint(equalTo: root.topAnchor, constant: Self.pad),
            searchBox.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: Self.pad),
            searchBox.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -Self.pad),
            results.topAnchor.constraint(equalTo: searchBox.bottomAnchor, constant: Self.pad),
            results.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            results.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            results.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        contentView = root
    }

    // MARK: Show / Dismiss

    func show(near button: NSButton) {
        guard let win = button.window else { return }
        let btnScreen = win.convertToScreen(button.convert(button.bounds, to: nil))

        searchBox.text = ""
        updateResults(query: "")

        let maxX = (NSScreen.main?.frame.maxX ?? 1920) - Self.width - 4
        let x = max(4, min(btnScreen.midX - Self.width / 2, maxX))
        setFrameOrigin(NSPoint(x: x, y: btnScreen.minY - Self.searchRowHeight - 6))

        makeKeyAndOrderFront(nil)
        makeFirstResponder(searchBox.field)

        clickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in self?.dismiss() }
    }

    func dismiss() {
        if let m = clickMonitor { NSEvent.removeMonitor(m); clickMonitor = nil }
        orderOut(nil)
    }

    // MARK: Results

    func updateResults(query: String) {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        snippets = q.isEmpty ? [] : Array(
            SnippetManager.shared.snippets.filter {
                $0.name.lowercased().contains(q) || $0.expansion.lowercased().contains(q)
            }.prefix(Self.maxResults)
        )
        rebuildCells()
    }

    private func rebuildCells() {
        cells.forEach { $0.removeFromSuperview() }
        let rowHeight = SearchResultCellView.height
        let resultHeight = snippets.isEmpty ? 0 : CGFloat(snippets.count) * rowHeight + 6

        // Die Oberkante bleibt am Menüleisten-Symbol, das Fenster wächst nach unten.
        var newFrame = frame
        newFrame.size.height = Self.searchRowHeight + resultHeight
        newFrame.origin.y += frame.height - newFrame.height
        setFrame(newFrame, display: true)

        cells = snippets.enumerated().map { i, snippet in
            let cell = SearchResultCellView(snippet: snippet)
            // In AppKit y=0 is at the bottom; first result at top → highest y value.
            cell.frame = NSRect(x: 6, y: 6 + CGFloat(snippets.count - 1 - i) * rowHeight,
                                width: Self.width - 12, height: rowHeight)
            cell.onHover = { [weak self] in self?.highlight(i) }
            cell.onSelect = { [weak self] in self?.choose(i) }
            results.addSubview(cell)
            return cell
        }
        // Der beste Treffer ist vorgewählt, damit die Eingabetaste sofort wirkt.
        highlight(snippets.isEmpty ? -1 : 0)
    }

    // MARK: Keyboard navigation

    private func handle(_ command: Selector) -> Bool {
        switch command {
        case #selector(NSResponder.moveDown(_:)):        move(by: 1)
        case #selector(NSResponder.moveUp(_:)):          move(by: -1)
        case #selector(NSResponder.insertNewline(_:)):   choose(selectedIndex)
        case #selector(NSResponder.cancelOperation(_:)): dismiss()
        default: return false
        }
        return true
    }

    private func move(by delta: Int) {
        guard !snippets.isEmpty else { return }
        highlight(max(0, min(snippets.count - 1, selectedIndex + delta)))
    }

    private func highlight(_ index: Int) {
        selectedIndex = index
        for (i, cell) in cells.enumerated() { cell.setHighlighted(i == index) }
    }

    private func choose(_ index: Int) {
        guard let snippet = snippets[safe: index] else { return }
        dismiss()
        onSelect?(snippet)
    }

    override func close() {
        dismiss()
        super.close()
    }
}

// MARK: - StatusBarController

class StatusBarController: NSObject {
    private var statusItem:  NSStatusItem!
    private var menu:        NSMenu!
    private var searchPanel: SearchPanel!

    func setup() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image  = menuBarIcon()
            button.target = self
            button.action = #selector(statusBarButtonClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        buildMenu()
        searchPanel = SearchPanel()
        searchPanel.onSelect = { [weak self] snippet in
            self?.expandSnippet(snippet)
        }
    }

    private func buildMenu() {
        menu = NSMenu()

        menu.addItem(NSMenuItem("Jellyfish öffnen", icon: .appWindow, action: #selector(manageSnippets), target: self, key: "o"))
        menu.addItem(NSMenuItem("Neuer Baustein …", icon: .plus, action: #selector(addSnippet), target: self, key: "n"))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem("Einstellungen …", icon: .settings, action: #selector(openPreferences), target: self, key: ","))
        menu.addItem(NSMenuItem("Nach Updates suchen …", icon: .refreshCw, action: #selector(checkForUpdates), target: self))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem("Jellyfish beenden", icon: .power, action: #selector(NSApplication.terminate(_:)), key: "q"))
    }

    @objc private func statusBarButtonClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { return }
        if event.type == .rightMouseUp {
            // Temporarily attach the menu so macOS shows it with native status-bar styling.
            // When statusItem.menu is set, performClick shows the menu (not the action).
            statusItem.menu = menu
            sender.performClick(nil)   // blocks until menu is dismissed
            statusItem.menu = nil      // clear so left-click still opens the panel
        } else {
            if searchPanel.isVisible {
                searchPanel.dismiss()
            } else {
                searchPanel.show(near: sender)
            }
        }
    }

    private func expandSnippet(_ snippet: Snippet) {
        // .nonactivatingPanel means the previously focused app never lost focus.
        // A brief delay lets the panel fully close before Cmd+V fires.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            AppDelegate.shared?.keyboardMonitor.pasteSnippet(snippet)
        }
    }

    func rebuild() {
        searchPanel?.dismiss()
        buildMenu()
    }

    // MARK: - Menu bar icon

    private func menuBarIcon() -> NSImage {
        let targetSize = NSSize(width: 19, height: 19)
        let fallback = LucideIcon.zap.image(size: 18, description: "Jellyfish")

        guard let url = Bundle.main.url(forResource: "StatusBarTemplate@2x", withExtension: "png"),
              let source = NSImage(contentsOf: url) else { return fallback }

        let srcW  = source.size.width
        let srcH  = source.size.height
        let scale = targetSize.height / srcH
        let drawW = srcW * scale
        let drawRect = NSRect(
            x: (targetSize.width - drawW) / 2,
            y: 0, width: drawW, height: targetSize.height
        )

        let icon = NSImage(size: targetSize)
        icon.lockFocus()
        source.draw(in: drawRect, from: NSRect(origin: .zero, size: source.size),
                    operation: .sourceOver, fraction: 1.0)
        icon.unlockFocus()
        icon.isTemplate = true
        return icon
    }

    // MARK: - Actions

    @objc private func addSnippet()      { SnippetEditorWindowController.shared.showAddMode() }
    @objc private func manageSnippets()  { SnippetEditorWindowController.shared.showManageMode() }
    @objc private func openPreferences() { PreferencesWindowController.shared.show() }
    @objc private func checkForUpdates() { Updater.checkManually() }
}
