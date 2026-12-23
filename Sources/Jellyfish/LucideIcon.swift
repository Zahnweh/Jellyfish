import Cocoa
import SwiftUI

/// Alle Symbole der App stammen aus Lucide 1.96.0 (https://lucide.dev, ISC-Lizenz,
/// siehe Resources/Lucide-LICENSE.txt).
///
/// Die Zeichnungen stehen bewusst im Code statt als SVG-Dateien im Bundle:
/// So können sie beim Zusammenstellen des Releases nicht vergessen werden.
/// Neues Symbol: SVG auf lucide.dev kopieren und den Inhalt des <svg>-Tags hier eintragen.
enum LucideIcon: String, CaseIterable {
    case folder = #"<path d="M20 20a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.69-.9L9.6 3.9A2 2 0 0 0 7.93 3H4a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2Z"/>"#
    case folderPlus = #"<path d="M12 10v6"/><path d="M9 13h6"/><path d="M20 20a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.69-.9L9.6 3.9A2 2 0 0 0 7.93 3H4a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2Z"/>"#
    case users = #"<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><path d="M16 3.128a4 4 0 0 1 0 7.744"/><path d="M22 21v-2a4 4 0 0 0-3-3.87"/><circle cx="9" cy="7" r="4"/>"#
    case layers = #"<path d="M12.83 2.18a2 2 0 0 0-1.66 0L2.6 6.08a1 1 0 0 0 0 1.83l8.58 3.91a2 2 0 0 0 1.66 0l8.58-3.9a1 1 0 0 0 0-1.83z"/><path d="M2 12a1 1 0 0 0 .58.91l8.6 3.91a2 2 0 0 0 1.65 0l8.58-3.9A1 1 0 0 0 22 12"/><path d="M2 17a1 1 0 0 0 .58.91l8.6 3.91a2 2 0 0 0 1.65 0l8.58-3.9A1 1 0 0 0 22 17"/>"#
    case plus = #"<path d="M5 12h14"/><path d="M12 5v14"/>"#
    case minus = #"<path d="M5 12h14"/>"#
    case trash2 = #"<path d="M10 11v6"/><path d="M14 11v6"/><path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6"/><path d="M3 6h18"/><path d="M8 6V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"/>"#
    case search = #"<path d="m21 21-4.34-4.34"/><circle cx="11" cy="11" r="8"/>"#
    case x = #"<path d="M18 6 6 18"/><path d="m6 6 12 12"/>"#
    case chevronRight = #"<path d="m9 18 6-6-6-6"/>"#
    case chevronDown = #"<path d="m6 9 6 6 6-6"/>"#
    case chevronsUpDown = #"<path d="m7 15 5 5 5-5"/><path d="m7 9 5-5 5 5"/>"#
    case copy = #"<rect width="14" height="14" x="8" y="8" rx="2" ry="2"/><path d="M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2"/>"#
    case pencil = #"<path d="M21.174 6.812a1 1 0 0 0-3.986-3.987L3.842 16.174a2 2 0 0 0-.5.83l-1.321 4.352a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497z"/><path d="m15 5 4 4"/>"#
    case settings = #"<path d="M9.671 4.136a2.34 2.34 0 0 1 4.659 0 2.34 2.34 0 0 0 3.319 1.915 2.34 2.34 0 0 1 2.33 4.033 2.34 2.34 0 0 0 0 3.831 2.34 2.34 0 0 1-2.33 4.033 2.34 2.34 0 0 0-3.319 1.915 2.34 2.34 0 0 1-4.659 0 2.34 2.34 0 0 0-3.32-1.915 2.34 2.34 0 0 1-2.33-4.033 2.34 2.34 0 0 0 0-3.831A2.34 2.34 0 0 1 6.35 6.051a2.34 2.34 0 0 0 3.319-1.915"/><circle cx="12" cy="12" r="3"/>"#
    case calendar = #"<path d="M8 2v3"/><path d="M16 2v3"/><rect x="3" y="3" width="18" height="18" rx="2"/><path d="M3 9h18"/>"#
    case clock = #"<circle cx="12" cy="12" r="10"/><path d="M12 6v6l4 2"/>"#
    case calculator = #"<rect width="16" height="20" x="4" y="2" rx="2"/><line x1="8" x2="16" y1="6" y2="6"/><line x1="16" x2="16" y1="14" y2="18"/><path d="M16 10h.01"/><path d="M12 10h.01"/><path d="M8 10h.01"/><path d="M12 14h.01"/><path d="M8 14h.01"/><path d="M12 18h.01"/><path d="M8 18h.01"/>"#
    case clipboardPaste = #"<path d="M12 14h8"/><path d="M16 4h2a2 2 0 0 1 2 2v2.37"/><path d="m17 17 3-3-3-3"/><path d="M8 4H6a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-.37"/><rect x="8" y="2" width="8" height="4" rx="1"/>"#
    case squareChevronDown = #"<rect width="18" height="18" x="3" y="3" rx="2"/><path d="m16 10-4 4-4-4"/>"#
    case split = #"<path d="M16 3h5v5"/><path d="M8 3H3v5"/><path d="M12 22v-8.3a4 4 0 0 0-1.172-2.872L3 3"/><path d="m15 9 6-6"/>"#
    case toggleRight = #"<circle cx="15" cy="12" r="3"/><rect width="20" height="14" x="2" y="5" rx="7"/>"#
    case toggleLeft = #"<circle cx="9" cy="12" r="3"/><rect width="20" height="14" x="2" y="5" rx="7"/>"#
    case bold = #"<path d="M6 12h9a4 4 0 0 1 0 8H7a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1h7a4 4 0 0 1 0 8"/>"#
    case italic = #"<line x1="19" x2="10" y1="4" y2="4"/><line x1="14" x2="5" y1="20" y2="20"/><line x1="15" x2="9" y1="4" y2="20"/>"#
    case underline = #"<path d="M6 4v6a6 6 0 0 0 12 0V4"/><line x1="4" x2="20" y1="20" y2="20"/>"#
    case link = #"<path d="m11 6 1.5-1.5a5 5 0 0 1 8.415 3.51A5 5 0 0 1 19.5 11.5L18 13"/><path d="m13 18-1.5 1.5a5 5 0 0 1-8.415-3.51A5 5 0 0 1 4.5 12.5L6 11"/><path d="m9 15 6-6"/>"#
    case power = #"<path d="M12 2v10"/><path d="M18.4 6.6a9 9 0 1 1-12.77.04"/>"#
    case refreshCw = #"<path d="M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8"/><path d="M21 3v5h-5"/><path d="M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16"/><path d="M8 16H3v5"/>"#
    case info = #"<circle cx="12" cy="12" r="10"/><path d="M12 16v-4"/><path d="M12 8h.01"/>"#
    case squarePen = #"<path d="M12 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-7"/><path d="M18.375 2.625a1 1 0 0 1 3 3l-9.013 9.014a2 2 0 0 1-.853.505l-2.873.84a.5.5 0 0 1-.62-.62l.84-2.873a2 2 0 0 1 .506-.852z"/>"#
    case appWindow = #"<rect x="2" y="4" width="20" height="16" rx="2"/><path d="M14 4v4"/><path d="M18 4v4"/><path d="M2 8h20"/>"#
    case zap = #"<path d="M15.914 4a1.5 1.5 0 0 0-2.474-1.561l-9 9A1.5 1.5 0 0 0 5.5 14h4.002a.5.5 0 0 1 .471.666L8.086 20a1.5 1.5 0 0 0 2.475 1.56l9-9A1.5 1.5 0 0 0 18.5 10h-3.997a.5.5 0 0 1-.472-.667z"/>"#
    case type = #"<path d="M12 4v16"/><path d="M4 7V5a1 1 0 0 1 1-1h14a1 1 0 0 1 1 1v2"/><path d="M9 20h6"/>"#
    case check = #"<path d="M20 6 9 17l-5-5"/>"#
    case cloud = #"<path d="M17.5 19H9a7 7 0 1 1 6.71-9h1.79a4.5 4.5 0 1 1 0 9"/>"#
    case arrowUp = #"<path d="m5 12 7-7 7 7"/><path d="M12 19V5"/>"#
    case arrowDown = #"<path d="M12 5v14"/><path d="m19 12-7 7-7-7"/>"#
    case cornerDownLeft = #"<path d="M20 4v7a4 4 0 0 1-4 4H4"/><path d="m9 10-5 5 5 5"/>"#
    case download = #"<path d="M12 15V3"/><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><path d="m7 10 5 5 5-5"/>"#
    case upload = #"<path d="M12 3v12"/><path d="m17 8-5-5-5 5"/><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/>"#
    case triangleAlert = #"<path d="m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3"/><path d="M12 9v4"/><path d="M12 17h.01"/>"#

    private static var cache: [String: NSImage] = [:]

    /// Einfarbiges Template-Bild: AppKit färbt es passend zum Kontext ein.
    func image(size: CGFloat = 16, strokeWidth: CGFloat = 1.75, description: String? = nil) -> NSImage {
        let key = "\(self)|\(size)|\(strokeWidth)|\(description ?? "")"
        if let cached = Self.cache[key] { return cached }
        let svg = """
            <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" \
            stroke="#000" stroke-width="\(strokeWidth)" stroke-linecap="round" stroke-linejoin="round">\(rawValue)</svg>
            """
        let source = NSImage(data: Data(svg.utf8)) ?? NSImage()
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            source.draw(in: rect)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = description
        Self.cache[key] = image
        return image
    }

    /// Fest eingefärbtes Bild zum direkten Zeichnen, etwa in Chips.
    func tinted(_ color: NSColor, size: CGFloat, strokeWidth: CGFloat = 2) -> NSImage {
        let template = image(size: size, strokeWidth: strokeWidth)
        return NSImage(size: template.size, flipped: false) { rect in
            template.draw(in: rect)
            color.setFill()
            rect.fill(using: .sourceIn)
            return true
        }
    }
}

/// Lucide-Symbol in SwiftUI, übernimmt die Vordergrundfarbe.
struct LucideView: View {
    let icon: LucideIcon
    var size: CGFloat = 16

    init(_ icon: LucideIcon, size: CGFloat = 16) {
        self.icon = icon
        self.size = size
    }

    var body: some View {
        Image(nsImage: icon.image(size: size))
            .renderingMode(.template)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
