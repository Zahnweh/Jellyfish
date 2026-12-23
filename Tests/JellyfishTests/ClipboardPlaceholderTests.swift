import Foundation
import Testing
@testable import Jellyfish

extension JellyfishTests {
    @MainActor struct ClipboardPlaceholderTests {
        /// Läuft auf einem eigenen Thread, damit eine Endlosschleife den Test scheitern lässt
        /// statt ihn aufzuhängen. `nil` heißt: nicht rechtzeitig fertig.
        private func resolve(_ template: String, clipboard: String) -> String? {
            let text = NSMutableAttributedString(string: template)
            let done = DispatchSemaphore(value: 0)
            Thread.detachNewThread {
                KeyboardMonitor().resolveStaticPlaceholders(in: text, clipboardText: clipboard)
                done.signal()
            }
            return done.wait(timeout: .now() + 2) == .success ? text.string : nil
        }

        @Test("Platzhalter in der Zwischenablage friert Jellyfish nicht ein")
        func clipboardContainsPlaceholder() {
            #expect(resolve("Text: {ZWISCHENABLAGE}!", clipboard: "{ZWISCHENABLAGE}") == "Text: {ZWISCHENABLAGE}!")
            #expect(resolve("{ZWISCHENABLAGE}", clipboard: "a {ZWISCHENABLAGE} b") == "a {ZWISCHENABLAGE} b")
        }

        @Test("Jeder Platzhalter im Baustein wird ersetzt")
        func replacesEveryOccurrence() {
            #expect(resolve("{ZWISCHENABLAGE}{ZWISCHENABLAGE} und {ZWISCHENABLAGE}", clipboard: "Grüße 👋")
                    == "Grüße 👋Grüße 👋 und Grüße 👋")
            #expect(resolve("[{ZWISCHENABLAGE}]", clipboard: "") == "[]")
        }
    }
}
