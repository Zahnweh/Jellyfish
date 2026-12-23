import Cocoa
import SwiftUI

// MARK: - AppKit

/// Fläche mit runden Ecken, die Hell und Dunkel mitmacht.
class SurfaceView: NSView {
    var fill: NSColor? { didSet { needsDisplay = true } }
    var border: NSColor? { didSet { needsDisplay = true } }
    var radius: CGFloat { didSet { needsDisplay = true } }

    init(fill: NSColor? = nil, border: NSColor? = nil, radius: CGFloat = 0) {
        self.fill = fill
        self.border = border
        self.radius = radius
        super.init(frame: .zero)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
    }

    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.cornerRadius = radius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = radius > 0
        layer?.backgroundColor = fill?.cgColor
        layer?.borderColor = border?.cgColor
        layer?.borderWidth = border == nil ? 0 : 1
    }
}

/// Flacher Knopf mit Lucide-Symbol, Beschriftung oder beidem.
final class FlatButton: NSButton {
    enum Look { case ghost, soft, primary }

    private let look: Look
    private let label: String
    private let tint: NSColor
    private var isHovered = false { didSet { needsDisplay = true } }

    /// Blendet die Beschriftung aus, wenn der Platz nicht reicht.
    var showsLabel: Bool {
        didSet { if showsLabel != oldValue { refresh() } }
    }

    /// Hinterlegt den Knopf dauerhaft, z. B. bei aktiver Formatierung.
    var isOn = false { didSet { needsDisplay = true } }

    init(_ label: String = "", icon: LucideIcon? = nil, look: Look = .ghost, tint: NSColor = Theme.muted,
         tooltip: String? = nil, iconSize: CGFloat = 16, target: AnyObject?, action: Selector?) {
        self.look = look
        self.label = label
        self.tint = look == .primary ? Theme.onAccent : tint
        showsLabel = !label.isEmpty
        super.init(frame: .zero)
        self.target = target
        self.action = action
        isBordered = false
        toolTip = tooltip
        image = icon?.image(size: iconSize)
        contentTintColor = self.tint
        imageHugsTitle = true
        setAccessibilityLabel(tooltip ?? label)
        translatesAutoresizingMaskIntoConstraints = false
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func refresh() {
        imagePosition = !showsLabel ? .imageOnly : image == nil ? .noImage : .imageLeading
        attributedTitle = NSAttributedString(string: showsLabel ? (image == nil ? label : " \(label)") : "", attributes: [
            .font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
            .foregroundColor: look == .ghost ? NSColor.labelColor : tint,
        ])
        invalidateIntrinsicContentSize()
    }

    override var intrinsicContentSize: NSSize {
        guard showsLabel else { return NSSize(width: 28, height: 28) }
        return NSSize(width: ceil(super.intrinsicContentSize.width) + 16, height: 28)
    }

    override var isEnabled: Bool { didSet { alphaValue = isEnabled ? 1 : 0.4 } }

    override func draw(_ dirtyRect: NSRect) {
        let background: NSColor?
        switch look {
        case .primary: background = Theme.accent
        case .soft: background = isHovered ? Theme.hover : Theme.field
        case .ghost: background = isOn ? Theme.accentSoft : isHovered && isEnabled ? Theme.hover : nil
        }
        if let background {
            background.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: Theme.controlRadius, yRadius: Theme.controlRadius).fill()
        }
        if isHighlighted || (look == .primary && isHovered) {
            NSColor.black.withAlphaComponent(isHighlighted ? 0.14 : 0.07).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: Theme.controlRadius, yRadius: Theme.controlRadius).fill()
        }
        super.draw(dirtyRect)
    }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: Theme.controlRadius, yRadius: Theme.controlRadius).fill()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }
}

/// Eingabefeld in einer weichen Fläche, wahlweise mit Symbol davor.
class FieldBox: SurfaceView, NSTextFieldDelegate {
    let field = NSTextField()
    var onChange: ((String) -> Void)?
    /// Rückgabe `true`: Taste ist verarbeitet.
    var onCommand: ((Selector) -> Bool)?

    private let clearButton = FlatButton(icon: .x, tooltip: "Eingabe löschen", iconSize: 12, target: nil, action: nil)
    private let isClearable: Bool

    init(placeholder: String, icon: LucideIcon? = nil, isClearable: Bool = false, font: NSFont = .systemFont(ofSize: 13)) {
        self.isClearable = isClearable
        super.init(fill: Theme.field, radius: Theme.controlRadius)
        field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
            .font: font, .foregroundColor: NSColor.placeholderTextColor,
        ])
        field.font = font
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.lineBreakMode = .byTruncatingTail
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.delegate = self
        field.translatesAutoresizingMaskIntoConstraints = false
        addSubview(field)

        var leading = leadingAnchor
        if let icon {
            let image = NSImageView(image: icon.image(size: 14))
            image.contentTintColor = Theme.muted
            image.translatesAutoresizingMaskIntoConstraints = false
            addSubview(image)
            NSLayoutConstraint.activate([
                image.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
                image.centerYAnchor.constraint(equalTo: centerYAnchor),
                image.widthAnchor.constraint(equalToConstant: 14),
                image.heightAnchor.constraint(equalToConstant: 14),
            ])
            leading = image.trailingAnchor
        }
        clearButton.target = self
        clearButton.action = #selector(clear)
        clearButton.isHidden = true
        addSubview(clearButton)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 30),
            field.leadingAnchor.constraint(equalTo: leading, constant: 7),
            field.trailingAnchor.constraint(equalTo: trailingAnchor, constant: isClearable ? -28 : -8),
            field.centerYAnchor.constraint(equalTo: centerYAnchor),
            clearButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            clearButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            clearButton.widthAnchor.constraint(equalToConstant: 22),
            clearButton.heightAnchor.constraint(equalToConstant: 22),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    var text: String {
        get { field.stringValue }
        set {
            field.stringValue = newValue
            clearButton.isHidden = !isClearable || newValue.isEmpty
        }
    }

    @objc private func clear() {
        text = ""
        onChange?("")
        window?.makeFirstResponder(field)
    }

    func controlTextDidBeginEditing(_ obj: Notification) { border = Theme.accent }
    func controlTextDidEndEditing(_ obj: Notification) { border = nil }

    func controlTextDidChange(_ obj: Notification) {
        clearButton.isHidden = !isClearable || text.isEmpty
        onChange?(text)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if onCommand?(selector) == true { return true }
        if selector == #selector(NSResponder.cancelOperation(_:)), isClearable, !text.isEmpty {
            clear()
            return true
        }
        return false
    }
}

/// Auswahlfeld mit Lucide-Pfeil statt des Systemsymbols.
final class SelectButton: NSPopUpButton {
    /// Rückt den Text ein und hält den Platz für den Pfeil frei.
    private final class Cell: NSPopUpButtonCell {
        override func drawTitle(_ title: NSAttributedString, withFrame frame: NSRect, in controlView: NSView) -> NSRect {
            let height = title.size().height
            let rect = NSRect(x: 9, y: controlView.bounds.midY - height / 2, width: controlView.bounds.width - 36, height: height)
            title.draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
            return rect
        }
    }

    override class var cellClass: AnyClass? {
        get { Cell.self }
        set {}
    }

    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsets() }

    init() {
        super.init(frame: .zero, pullsDown: false)
        isBordered = false
        font = .systemFont(ofSize: 13)
        (cell as? NSPopUpButtonCell)?.arrowPosition = .noArrow
        translatesAutoresizingMaskIntoConstraints = false
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize {
        NSSize(width: super.intrinsicContentSize.width + 26, height: 30)
    }

    override func draw(_ dirtyRect: NSRect) {
        SelectChrome.draw(in: bounds, isHighlighted: isHighlighted)
        super.draw(dirtyRect)
    }
}

/// Gemeinsames Aussehen von `SelectButton` und `SearchablePopupButton`.
enum SelectChrome {
    static func draw(in bounds: NSRect, isHighlighted: Bool) {
        (isHighlighted ? Theme.hover : Theme.field).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: Theme.controlRadius, yRadius: Theme.controlRadius).fill()
        let size: CGFloat = 13
        LucideIcon.chevronsUpDown.tinted(Theme.muted, size: size)
            .draw(in: NSRect(x: bounds.maxX - size - 8, y: bounds.midY - size / 2, width: size, height: size),
                  from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

/// Zeile mit weicher, abgerundeter Markierung.
final class SoftRowView: NSTableRowView {
    override func drawSelection(in dirtyRect: NSRect) {
        guard selectionHighlightStyle != .none else { return }
        Theme.accentSoft.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 8, dy: 1), xRadius: Theme.controlRadius,
                     yRadius: Theme.controlRadius).fill()
    }

    // Die Markierung ist hell, also bleibt der Text dunkel.
    override var interiorBackgroundStyle: NSView.BackgroundStyle { .normal }
}

/// Menüeintrag mit Lucide-Symbol und Aktion als Closure.
final class ActionMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, icon: LucideIcon? = nil, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
        image = icon?.image(size: 14)
    }

    required init(coder: NSCoder) { fatalError() }

    @objc private func run() { handler() }
}

extension NSMenuItem {
    convenience init(_ title: String, icon: LucideIcon, action: Selector, target: AnyObject? = nil, key: String = "") {
        self.init(title: title, action: action, keyEquivalent: key)
        self.target = target
        image = icon.image(size: 14)
    }
}

extension NSTextField {
    static func label(_ text: String = "", size: CGFloat = 13, weight: NSFont.Weight = .regular,
                      color: NSColor = .labelColor) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }
}

// MARK: - SwiftUI

struct AppButtonStyle: ButtonStyle {
    enum Look { case primary, soft, ghost, danger }
    var look: Look = .soft
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(background, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
            .contentShape(Rectangle())
    }

    private var foreground: Color {
        switch look {
        case .primary: return Color(nsColor: Theme.onAccent)
        case .danger: return Color(nsColor: Theme.danger)
        case .soft, .ghost: return .primary
        }
    }

    private var background: Color {
        switch look {
        case .primary: return Color(nsColor: Theme.accent)
        case .soft: return Color(nsColor: Theme.field)
        case .ghost, .danger: return .clear
        }
    }
}

/// Auswahlfeld im Aussehen von `SelectButton`.
struct SelectMenu<Value: Hashable>: View {
    let label: String
    let options: [(value: Value, title: String)]
    @Binding var selection: Value

    var body: some View {
        Menu {
            Picker(label, selection: $selection) {
                ForEach(options, id: \.value) { Text($0.title).tag($0.value) }
            }
            .pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing: 6) {
                Text(options.first { $0.value == selection }?.title ?? "").lineLimit(1)
                Spacer(minLength: 0)
                LucideView(.chevronsUpDown, size: 13).foregroundStyle(.secondary)
            }
            .font(.system(size: 13))
            .padding(.horizontal, 9)
            .frame(height: 30)
            .background(Color(nsColor: Theme.field), in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
            .contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .accessibilityLabel(label)
    }
}

struct IconButton: View {
    let icon: LucideIcon
    let help: String
    let action: () -> Void
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            LucideView(icon, size: 13)
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .background(isHovered && isEnabled ? Color(nsColor: Theme.hover) : .clear,
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .opacity(isEnabled ? 1 : 0.3)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

extension View {
    /// Weiche Fläche für Eingabefelder.
    func fieldBox(vertical: CGFloat = 7) -> some View {
        textFieldStyle(.plain)
            .font(.system(size: 13))
            .padding(.horizontal, 9)
            .padding(.vertical, vertical)
            .background(Color(nsColor: Theme.field), in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
    }

    func card() -> some View {
        background(Color(nsColor: Theme.canvas), in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(Color(nsColor: Theme.border)))
    }
}
