import Cocoa
import Testing
@testable import Jellyfish

extension JellyfishTests {
    /// Die Ereignisse gehen direkt an `track`, es wird nichts wirklich getippt.
    /// Verwendet nur Tasten, die auf deutscher und US-Tastatur gleich belegt sind.
    @MainActor struct TypingBufferTests {
        private let a: CGKeyCode = 0, s: CGKeyCode = 1, d: CGKeyCode = 2, g: CGKeyCode = 5
        private let space: CGKeyCode = 49, backspace: CGKeyCode = 51
        private let monitor = KeyboardMonitor()

        private func type(_ keys: CGKeyCode..., flags: CGEventFlags = []) throws {
            for key in keys {
                let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true))
                event.flags = flags
                _ = monitor.track(event)
            }
        }

        @Test("Kürzel ohne Unterbrechung wird erkannt")
        func plainTyping() throws {
            try type(d, a, s, g)
            #expect(monitor.buffer == "dasg")
        }

        @Test("Leerzeichen trennt: „das g“ ist nicht „sg“")
        func spaceSeparates() throws {
            try type(d, a, s, space, g)
            #expect(monitor.buffer == "g")
        }

        @Test("Tasten, die den Cursor versetzen, trennen",
              arguments: [115, 119, 116, 121, 76] as [CGKeyCode])  // Pos1, Ende, Bild auf/ab, Enter im Ziffernblock
        func navigationSeparates(key: CGKeyCode) throws {
            try type(s, key, g)
            #expect(monitor.buffer == "g")
        }

        @Test("Rückschritt nimmt ein Zeichen, mit Wahltaste das ganze Wort")
        func backspaceRemoves() throws {
            try type(s, a, backspace, g)
            #expect(monitor.buffer == "sg")
            try type(backspace, flags: .maskAlternate)
            #expect(monitor.buffer.isEmpty)
        }
    }
}
