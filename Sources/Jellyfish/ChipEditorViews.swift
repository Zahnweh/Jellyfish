import Cocoa
import SwiftUI

// MARK: - Popover

/// Zeigt einen Chip-Editor. Beim Bearbeiten übernimmt auch ein Klick daneben die Eingaben,
/// Escape verwirft sie. Neue Bausteinteile entstehen nur über den Knopf.
final class ChipPopover: NSObject, NSPopoverDelegate {
    private let popover = NSPopover()
    private let isNew: Bool
    private let commit: () -> Void
    private let onClose: () -> Void
    private var isDone = false
    private var isClosing = false

    init(isNew: Bool, commit: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.isNew = isNew
        self.commit = commit
        self.onClose = onClose
        super.init()
        popover.behavior = .transient
        popover.delegate = self
    }

    func show(_ view: some View, at rect: NSRect, of anchor: NSView) {
        // Deckend statt durchscheinend, damit die Farben auf jedem Hintergrund lesbar bleiben.
        let host = NSHostingController(rootView: view.background(Color(nsColor: Theme.canvas).ignoresSafeArea()))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.show(relativeTo: rect, of: anchor, preferredEdge: anchor.isFlipped ? .maxY : .minY)
    }

    func finish(commit shouldCommit: Bool) {
        guard !isDone else { return }
        isDone = true
        if shouldCommit { commit() }
        if !isClosing { popover.close() }
        onClose()
    }

    func popoverWillClose(_ notification: Notification) {
        isClosing = true
        finish(commit: !isNew)
    }
}

/// Was die Editoren dem Popover melden.
struct EditorActions {
    var isNew: Bool
    /// Bei Blöcken verschwinden nur die Chips, der Inhalt bleibt stehen.
    var keepsTextOnRemove = false
    var apply: () -> Void
    var cancel: () -> Void
    var remove: () -> Void
}

/// Platzhaltertext, der auch ohne Fokus klar als Hinweis erkennbar ist.
private func hint(_ text: String) -> Text { Text(text).foregroundColor(Color(nsColor: .placeholderTextColor)) }

/// Rahmen aller Chip-Editoren: Kopf mit Symbol, Inhalt, Fußzeile.
struct EditorFrame<Content: View>: View {
    let title: String
    let icon: LucideIcon
    let tint: ChipTint
    var badge: Int?
    var canApply = true
    var showsApply = true
    let actions: EditorActions
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 9) {
                LucideView(icon, size: 15)
                    .foregroundStyle(Color(nsColor: tint.text))
                    .frame(width: 28, height: 28)
                    .background(Color(nsColor: tint.fill(0.16)), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(title).font(.system(size: 14, weight: .semibold))
                Spacer()
                if let badge {
                    Text("Gruppe \(badge)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(nsColor: tint.text))
                        .padding(.horizontal, 8)
                        .frame(height: 20)
                        .background(Color(nsColor: tint.fill(0.16)), in: Capsule())
                }
            }
            content
            HStack(spacing: 8) {
                if !actions.isNew {
                    Button(action: actions.remove) {
                        HStack(spacing: 5) { LucideView(.trash2, size: 13); Text(actions.keepsTextOnRemove ? "Auflösen" : "Entfernen") }
                    }
                    .help(actions.keepsTextOnRemove ? "Der Inhalt bleibt als normaler Text stehen." : "")
                    .buttonStyle(AppButtonStyle(look: .danger))
                    .padding(.leading, -11)
                }
                Spacer()
                Button("Abbrechen", action: actions.cancel)
                    .buttonStyle(AppButtonStyle(look: .ghost))
                    .keyboardShortcut(.cancelAction)
                if showsApply {
                    Button(actions.isNew ? "Einfügen" : "Übernehmen", action: actions.apply)
                        .buttonStyle(AppButtonStyle(look: .primary))
                        .keyboardShortcut(.defaultAction)
                        .disabled(!canApply)
                }
            }
        }
        .padding(16)
        .frame(width: 392)
    }
}

private struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
    }
}

/// Mehrzeiliges Feld, in dem die Eingabetaste eine neue Zeile beginnt.
private struct TextArea: View {
    @Binding var text: String
    let height: CGFloat

    var body: some View {
        TextEditor(text: $text)
            .scrollContentBackground(.hidden)
            .padding(.horizontal, -5)
            .frame(height: height)
            .fieldBox()
    }
}

/// Bricht Chips in mehrere Zeilen um.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (frame, view) in zip(arrange(subviews, width: bounds.width), subviews) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return frames
    }
}

/// "Sichtbar bei": Optionen einer Auswahl zum An- und Ausschalten.
private struct OptionToggles<ID: Hashable>: View {
    let options: [(id: ID, name: String)]
    @Binding var selection: Set<ID>
    let tint: ChipTint

    var body: some View {
        FlowLayout {
            ForEach(options, id: \.id) { option in
                let isOn = selection.contains(option.id)
                Button {
                    if isOn { selection.remove(option.id) } else { selection.insert(option.id) }
                } label: {
                    HStack(spacing: 4) {
                        if isOn { LucideView(.check, size: 11) }
                        Text(option.name).lineLimit(1)
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isOn ? Color(nsColor: tint.text) : .secondary)
                    .padding(.horizontal, 9)
                    .frame(height: 22)
                    .background(isOn ? Color(nsColor: tint.fill(0.18)) : Color(nsColor: Theme.field), in: Capsule())
                    .overlay(Capsule().strokeBorder(isOn ? Color(nsColor: tint.border) : .clear))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

// MARK: - Datum und Uhrzeit

final class DateEditorModel: ObservableObject {
    enum Direction: Int { case none, later, earlier }

    @Published var category: DatePlaceholder.Category {
        didSet { if format.category != category { format = Self.formats(category).first ?? format } }
    }
    @Published var format: DatePlaceholder
    @Published var direction = Direction.none
    @Published var amount = 1
    @Published var unit = DateArithmeticUnit.day

    init(category: DatePlaceholder.Category, direction: Direction = .none) {
        self.category = category
        self.direction = direction
        format = Self.formats(category).first ?? .ddmmyyyy
        if category == .time { unit = .hour }
    }

    init(_ placeholder: Placeholder) {
        switch placeholder {
        case .arithmetic(let amount, let unit, let format):
            category = format.category
            self.format = format
            direction = amount < 0 ? .earlier : .later
            self.amount = max(1, abs(amount))
            self.unit = unit
        case .date(let format):
            category = format.category
            self.format = format
            if format.category == .time { unit = .hour }
        default:
            category = .date
            format = .ddmmyyyy
        }
    }

    /// Gebräuchlichste Schreibweise zuerst, Einzelteile zuletzt.
    static func formats(_ category: DatePlaceholder.Category) -> [DatePlaceholder] {
        let preferred: [DatePlaceholder] = category == .date ? [.ddmmyyyy, .ddmmyy, .ddmmyyyyhhmm] : [.hhmm, .hhmmss]
        let rest = DatePlaceholder.allCases.filter { $0.category == category && !preferred.contains($0) }
        return preferred + rest.filter(\.isComplete) + rest.filter { !$0.isComplete }
    }

    func placeholder(for format: DatePlaceholder) -> Placeholder {
        direction == .none ? .date(format)
            : .arithmetic(amount: direction == .later ? amount : -amount, unit: unit, format: format)
    }

    var result: Placeholder { placeholder(for: format) }

    func example(_ format: DatePlaceholder) -> String { PlaceholderParser.readable(placeholder(for: format).rawValue) }
}

struct DateEditorView: View {
    @ObservedObject var model: DateEditorModel
    let actions: EditorActions

    var body: some View {
        EditorFrame(title: model.direction == .none ? "Datum & Uhrzeit" : "Datumsrechnung",
                    icon: model.direction != .none ? .calculator : model.category == .date ? .calendar : .clock,
                    tint: .date, actions: actions) {
            Picker("", selection: $model.category) {
                Text("Datum").tag(DatePlaceholder.Category.date)
                Text("Uhrzeit").tag(DatePlaceholder.Category.time)
            }
            .pickerStyle(.segmented).labelsHidden()

            VStack(alignment: .leading, spacing: 6) {
                SectionTitle("Zeitpunkt")
                HStack(spacing: 8) {
                    Picker("", selection: $model.direction) {
                        Text("Jetzt").tag(DateEditorModel.Direction.none)
                        Text("Später").tag(DateEditorModel.Direction.later)
                        Text("Früher").tag(DateEditorModel.Direction.earlier)
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                    if model.direction != .none {
                        TextField("", value: Binding(get: { model.amount }, set: { model.amount = min(max($0, 1), 9999) }),
                                  format: .number.grouping(.never))
                            .fieldBox(vertical: 5)
                            .frame(width: 54)
                            .accessibilityLabel("Anzahl")
                        SelectMenu(label: "Einheit", options: DateArithmeticUnit.allCases.map { ($0, $0.menuLabel) },
                                   selection: $model.unit)
                    }
                }
                .frame(height: 30)
            }

            VStack(alignment: .leading, spacing: 6) {
                SectionTitle("Darstellung")
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 1) {
                            ForEach(DateEditorModel.formats(model.category), id: \.self) { row($0) }
                        }
                        .padding(4)
                    }
                    .frame(height: 196)
                    .background(Color(nsColor: Theme.field), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .onAppear { proxy.scrollTo(model.format, anchor: .center) }
                }
            }
        }
    }

    private func row(_ format: DatePlaceholder) -> some View {
        let isSelected = format == model.format
        return HStack {
            Text(model.example(format)).font(.system(size: 13, weight: isSelected ? .semibold : .regular))
            Spacer()
            Text(format.friendlyName).font(.system(size: 11.5)).foregroundStyle(.secondary)
            LucideView(.check, size: 13).opacity(isSelected ? 1 : 0)
        }
        .foregroundStyle(isSelected ? Color(nsColor: ChipTint.date.text) : .primary)
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(isSelected ? Color(nsColor: ChipTint.date.fill(0.16)) : .clear,
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.format = format; actions.apply() }
        .simultaneousGesture(TapGesture().onEnded { model.format = format })
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.format = format }
    }
}

// MARK: - Auswahl

final class ChoiceEditorModel: ObservableObject {
    struct Option: Identifiable {
        let id = UUID()
        var text: String
    }

    struct Block: Identifiable {
        let id = UUID()
        var attachment: ChipAttachment?   // nil = neu
        var label: String
        var content: String
        var visible: Set<UUID>
    }

    @Published var options: [Option]
    @Published var blocks: [Block]
    private(set) var removed: [ChipAttachment] = []
    let groupId: Int?

    init(options: [String] = ["", ""], groupId: Int? = nil,
         blocks: [(attachment: ChipAttachment, header: OptionalHeader, content: String)] = [], startsWithBlock: Bool = false) {
        let options = options.map { Option(text: $0) }
        self.options = options
        self.groupId = groupId
        self.blocks = blocks.map { block in
            let indices = block.header.binding?.includedIndices ?? []
            return Block(attachment: block.attachment, label: block.header.label, content: block.content,
                         visible: Set(options.enumerated().filter { indices.contains($0.offset) }.map(\.element.id)))
        }
        if startsWithBlock { addBlock() }
    }

    func addOption(after id: UUID? = nil) -> UUID {
        let option = Option(text: "")
        let index = id.flatMap { id in options.firstIndex { $0.id == id } }.map { $0 + 1 } ?? options.count
        options.insert(option, at: index)
        return option.id
    }

    func removeOption(_ id: UUID) {
        options.removeAll { $0.id == id }
        for i in blocks.indices { blocks[i].visible.remove(id) }
    }

    func move(_ id: UUID, by offset: Int) {
        guard let from = options.firstIndex(where: { $0.id == id }), options.indices.contains(from + offset) else { return }
        options.swapAt(from, from + offset)
    }

    func addBlock() {
        blocks.append(Block(attachment: nil, label: "", content: "", visible: Set(options.prefix(1).map(\.id))))
    }

    func removeBlock(_ id: UUID) {
        guard let block = blocks.first(where: { $0.id == id }) else { return }
        if let attachment = block.attachment { removed.append(attachment) }
        blocks.removeAll { $0.id == id }
    }

    private var validOptions: [(id: UUID, text: String)] {
        options.compactMap { option in
            let text = PlaceholderParser.sanitized(option.text.trimmingCharacters(in: .whitespacesAndNewlines), isOption: true)
            return text.isEmpty ? nil : (option.id, text)
        }
    }

    var isValid: Bool { !validOptions.isEmpty }

    var optionNames: [(id: UUID, name: String)] {
        options.enumerated().map { ($1.id, $1.text.isEmpty ? "Option \($0 + 1)" : PlaceholderParser.readable($1.text)) }
    }

    /// Leere Optionen fallen weg, deshalb zählen die Positionen in der bereinigten Liste.
    var result: ChoiceEdit? {
        let valid = validOptions
        guard !valid.isEmpty else { return nil }
        var edit = ChoiceEdit(options: valid.map(\.text), removed: removed)
        for block in blocks {
            let indices = Set(valid.indices.filter { block.visible.contains(valid[$0].id) })
            let label = PlaceholderParser.sanitized(block.label.trimmingCharacters(in: .whitespacesAndNewlines))
            if let attachment = block.attachment {
                edit.blocks.append(.init(attachment: attachment,
                                         label: label.isEmpty ? ChipTextView.defaultLabel(for: block.content) : label,
                                         visibleIndices: indices))
            } else if !label.isEmpty || !block.content.isEmpty {
                edit.added.append(.init(label: label.isEmpty ? ChipTextView.defaultLabel(for: block.content) : label,
                                        content: block.content, visibleIndices: indices))
            }
        }
        return edit
    }
}

struct ChoiceEditorView: View {
    @ObservedObject var model: ChoiceEditorModel
    let actions: EditorActions
    @FocusState private var focusedOption: UUID?

    private var tint: ChipTint {
        model.groupId.map(ChipTint.group) ?? .choice
    }

    var body: some View {
        EditorFrame(title: "Auswahl", icon: .squareChevronDown, tint: tint, badge: model.groupId,
                    canApply: model.isValid, actions: actions) {
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle("Optionen")
                scrolling(model.options.count > 6, height: 220) {
                    VStack(spacing: 5) {
                        ForEach(Array(model.options.enumerated()), id: \.element.id) { index, option in
                            optionRow(option, index: index)
                        }
                    }
                }
                addButton("Option hinzufügen") { focusedOption = model.addOption() }
            }

            VStack(alignment: .leading, spacing: 6) {
                SectionTitle("Texte, die nur bei bestimmten Optionen erscheinen")
                if !model.blocks.isEmpty {
                    scrolling(model.blocks.count > 1, height: 230) {
                        VStack(spacing: 8) {
                            ForEach($model.blocks) { blockRow($0) }
                        }
                    }
                    ReplacesOptionHint()
                }
                addButton("Bedingten Text hinzufügen") { model.addBlock() }
            }
        }
        .onAppear { DispatchQueue.main.async { focusedOption = model.options.first?.id } }
    }

    @ViewBuilder
    private func scrolling<V: View>(_ isScrolling: Bool, height: CGFloat, @ViewBuilder content: () -> V) -> some View {
        if isScrolling { ScrollView { content() }.frame(height: height) } else { content() }
    }

    private func addButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) { LucideView(.plus, size: 13); Text(title) }
                .foregroundStyle(Color(nsColor: Theme.accent))
        }
        .buttonStyle(AppButtonStyle(look: .ghost))
        .padding(.leading, -8)
    }

    private func optionRow(_ option: ChoiceEditorModel.Option, index: Int) -> some View {
        HStack(spacing: 2) {
            // Über die ID binden: Beim Löschen kann der Index schon ungültig sein.
            TextField("Option \(index + 1)", text: Binding(
                get: { model.options.first { $0.id == option.id }?.text ?? "" },
                set: { text in
                    if let i = model.options.firstIndex(where: { $0.id == option.id }) { model.options[i].text = text }
                }), prompt: hint("Option \(index + 1)"))
                .fieldBox()
                .focused($focusedOption, equals: option.id)
                .padding(.trailing, 4)
            IconButton(icon: .arrowUp, help: "Nach oben") { model.move(option.id, by: -1) }.disabled(index == 0)
            IconButton(icon: .arrowDown, help: "Nach unten") { model.move(option.id, by: 1) }
                .disabled(index == model.options.count - 1)
            IconButton(icon: .x, help: "Option entfernen") { model.removeOption(option.id) }
                .disabled(model.options.count == 1)
        }
    }

    private func blockRow(_ block: Binding<ChoiceEditorModel.Block>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                TextField("Bezeichnung", text: block.label, prompt: hint("Bezeichnung")).fieldBox()
                IconButton(icon: .trash2, help: "Block samt Text entfernen") { model.removeBlock(block.wrappedValue.id) }
            }
            if block.wrappedValue.attachment == nil {
                SectionTitle("Text, der eingefügt wird")
                TextArea(text: block.content, height: 56)
            } else if !block.wrappedValue.content.isEmpty {
                Text(block.wrappedValue.content)
                    .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2)
                    .help("Den Inhalt bearbeitest du direkt im Text.")
            }
            SectionTitle("Sichtbar bei")
            OptionToggles(options: model.optionNames, selection: block.visible, tint: tint)
        }
        .padding(10)
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color(nsColor: Theme.border)))
    }
}

private struct ReplacesOptionHint: View {
    var body: some View {
        Text("Bei diesen Optionen wird nur der bedingte Text eingefügt, nicht die Option selbst.")
            .font(.system(size: 12)).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Optionaler Block

final class OptionalEditorModel: ObservableObject {
    static let checkbox = -1
    static let missing = -2

    @Published var label: String
    @Published var content = ""
    /// `checkbox`, `missing` oder die ID einer Auswahl.
    @Published var dependency: Int { didSet { if dependency != oldValue { visible = [0] } } }
    @Published var defaultOn: Bool
    @Published var visible: Set<Int>

    let choices: [ChoiceRef]
    /// Beschriftung ist zugleich der eingefügte Text.
    let isInline: Bool
    let usesSelection: Bool
    let isNew: Bool

    /// Neuer Block. `selection` ist gesetzt, wenn markierter Text zum Block wird.
    init(choices: [ChoiceRef], selection: String?) {
        self.choices = choices
        label = selection.map(ChipTextView.defaultLabel) ?? ""
        dependency = Self.checkbox
        defaultOn = true
        visible = [0]
        isInline = false
        usesSelection = selection != nil
        isNew = true
    }

    init(_ placeholder: Placeholder, choices: [ChoiceRef]) {
        let header = placeholder.optionalHeader ?? OptionalHeader(label: "")
        self.choices = choices
        label = header.label
        defaultOn = header.defaultEnabled
        visible = header.binding?.includedIndices ?? [0]
        dependency = header.binding.map { binding in
            choices.first { $0.groupId == binding.groupId }?.id ?? Self.missing
        } ?? Self.checkbox
        if case .optionalInline = placeholder { isInline = true } else { isInline = false }
        usesSelection = false
        isNew = false
    }

    var choice: ChoiceRef? { choices.first { $0.id == dependency } }

    var tint: ChipTint { choice?.groupId.map(ChipTint.group) ?? (choice == nil ? .optional : .choice) }

    private var needsContent: Bool { isNew && !usesSelection }

    var isValid: Bool {
        let hasLabel = !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return needsContent ? !content.isEmpty : hasLabel
    }

    var result: OptionalEdit? {
        guard isValid else { return nil }
        var text = PlaceholderParser.sanitized(label.trimmingCharacters(in: .whitespacesAndNewlines))
        if text.isEmpty { text = ChipTextView.defaultLabel(for: content) }
        let rule: OptionalEdit.Rule = choice.map { .choice($0, visibleIndices: visible) }
            ?? (dependency == Self.missing ? .unchanged : .checkbox(defaultOn: defaultOn))
        return OptionalEdit(label: text, rule: rule, content: needsContent ? content : nil)
    }
}

struct OptionalEditorView: View {
    @ObservedObject var model: OptionalEditorModel
    let actions: EditorActions
    @FocusState private var isFocused: Bool

    var body: some View {
        let missing = model.dependency == OptionalEditorModel.missing
            ? [(value: OptionalEditorModel.missing, title: "Zugehörige Auswahl fehlt")] : []
        let dependencies = [(value: OptionalEditorModel.checkbox, title: "Per Schalter beim Einfügen")] + missing
            + model.choices.map { (value: $0.id, title: "Je nach Auswahl: \(ChipAppearance.summary($0.options))") }
        EditorFrame(title: model.choice == nil ? "Optionaler Text" : "Bedingter Text",
                    icon: model.choice != nil ? .split : model.defaultOn ? .toggleRight : .toggleLeft,
                    tint: model.tint, badge: model.choice?.groupId, canApply: model.isValid, actions: actions) {
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle(model.isInline ? "Text" : "Bezeichnung")
                if model.isInline {
                    TextArea(text: $model.label, height: 84).focused($isFocused)
                } else {
                    TextField("Bezeichnung", text: $model.label, prompt: hint("z. B. Hinweis zur Anreise")).fieldBox().focused($isFocused)
                }
            }
            if model.isNew && !model.usesSelection {
                VStack(alignment: .leading, spacing: 6) {
                    SectionTitle("Text, der eingefügt wird")
                    TextArea(text: $model.content, height: 84)
                }
            } else if !model.isInline {
                Text(model.usesSelection ? "Der markierte Text wird optional."
                     : "Den Inhalt bearbeitest du direkt im Text, zwischen den beiden Chips.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle("Wann erscheint der Text?")
                SelectMenu(label: "Wann erscheint der Text?", options: dependencies, selection: $model.dependency)
                if let choice = model.choice {
                    OptionToggles(options: choice.options.enumerated().map { ($0.offset, PlaceholderParser.readable($0.element)) },
                                  selection: $model.visible, tint: model.tint)
                    ReplacesOptionHint()
                } else if model.dependency == OptionalEditorModel.checkbox {
                    Toggle("Anfangs eingeschaltet", isOn: $model.defaultOn)
                        .toggleStyle(.switch).controlSize(.small)
                        .font(.system(size: 13))
                        .tint(Color(nsColor: Theme.accent))
                }
            }
        }
        .onAppear { DispatchQueue.main.async { isFocused = true } }
    }
}

// MARK: - Zwischenablage

struct ClipboardInfoView: View {
    let actions: EditorActions

    var body: some View {
        EditorFrame(title: "Zwischenablage", icon: .clipboardPaste, tint: .clipboard, showsApply: false, actions: actions) {
            Text("Hier erscheint beim Einfügen der Text, den du zuletzt kopiert hast.")
                .font(.system(size: 13)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
