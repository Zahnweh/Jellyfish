import Cocoa
import SwiftUI

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }

    static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }
    }

    static func dynamic(_ light: UInt32, _ dark: UInt32) -> NSColor {
        dynamic(light: NSColor(hex: light), dark: NSColor(hex: dark))
    }
}

/// Farben und Maße der App. Der Akzent greift das Türkis des App-Icons auf.
enum Theme {
    static let accent = NSColor.dynamic(0x0F766E, 0x2DD4BF)
    static let onAccent = NSColor.dynamic(0xFFFFFF, 0x042F2E)
    static let accentSoft = NSColor.dynamic(light: NSColor(hex: 0x14B8A6, alpha: 0.14),
                                            dark: NSColor(hex: 0x2DD4BF, alpha: 0.18))

    static let canvas = NSColor.dynamic(0xFFFFFF, 0x1C1D20)
    static let column = NSColor.dynamic(0xF8FAFA, 0x18191C)
    static let field = NSColor.dynamic(light: NSColor(hex: 0x0F172A, alpha: 0.045),
                                       dark: NSColor(hex: 0xFFFFFF, alpha: 0.07))
    static let hover = NSColor.dynamic(light: NSColor(hex: 0x0F172A, alpha: 0.06),
                                       dark: NSColor(hex: 0xFFFFFF, alpha: 0.09))
    static let border = NSColor.dynamic(light: NSColor(hex: 0x0F172A, alpha: 0.10),
                                        dark: NSColor(hex: 0xFFFFFF, alpha: 0.11))

    static let text = NSColor.labelColor
    static let muted = NSColor.secondaryLabelColor
    static let danger = NSColor.dynamic(0xBE123C, 0xFDA4AF)

    static let cardRadius: CGFloat = 12
    static let controlRadius: CGFloat = 8
}

/// Farbfamilie eines Chips: kräftige Schrift auf zartem Grund, in Hell und Dunkel lesbar.
struct ChipTint: Equatable {
    let text: NSColor
    private let hue: UInt32

    init(light: UInt32, dark: UInt32, hue: UInt32) {
        text = .dynamic(light, dark)
        self.hue = hue
    }

    func fill(_ alpha: CGFloat = 0.14) -> NSColor {
        .dynamic(light: NSColor(hex: hue, alpha: alpha), dark: NSColor(hex: hue, alpha: min(alpha * 1.6, 1)))
    }

    var border: NSColor { fill(0.32) }

    static func == (a: ChipTint, b: ChipTint) -> Bool { a.hue == b.hue }

    // Feste Farbe je Art. Gilt für alles, was für sich allein steht.
    static let date      = ChipTint(light: 0x1D4ED8, dark: 0x93C5FD, hue: 0x3B82F6)
    static let clipboard = ChipTint(light: 0x475569, dark: 0xCBD5E1, hue: 0x64748B)
    static let choice    = ChipTint(light: 0x6D28D9, dark: 0xC4B5FD, hue: 0x8B5CF6)
    static let optional  = ChipTint(light: 0xB45309, dark: 0xFCD34D, hue: 0xF59E0B)

    /// Eine Auswahl und alle Texte, die von ihr abhängen, teilen sich eine dieser Farben.
    private static let groups = [
        ChipTint(light: 0xBE123C, dark: 0xFDA4AF, hue: 0xF43F5E),
        ChipTint(light: 0x047857, dark: 0x6EE7B7, hue: 0x10B981),
        ChipTint(light: 0x0E7490, dark: 0x67E8F9, hue: 0x06B6D4),
        ChipTint(light: 0xA21CAF, dark: 0xF0ABFC, hue: 0xD946EF),
        ChipTint(light: 0x4D7C0F, dark: 0xBEF264, hue: 0x84CC16),
        ChipTint(light: 0xC2410C, dark: 0xFDBA74, hue: 0xF97316),
    ]

    static func group(_ id: Int) -> ChipTint {
        groups[((id - 1) % groups.count + groups.count) % groups.count]
    }
}
