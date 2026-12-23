import Foundation
import Testing
@testable import Jellyfish

extension JellyfishTests {
    @MainActor struct WordStartTests {
        /// Das Kürzel, das nach diesem Text auslöst.
        private func trigger(after typed: String, from triggers: [String]) throws -> String? {
            let env = try TestEnvironment()
            defer { env.cleanUp() }
            let manager = env.makeManager()
            manager.snippets = triggers.map { Snippet(trigger: $0, expansion: "Text") }
            return manager.match(buffer: typed)?.trigger
        }

        @Test("Mitten im Wort löst nichts aus",
              arguments: [("losg", "sg"), ("Dankemfg#", "mfg#"), ("grüsg", "sg"), ("2sg", "sg")])
        func insideWord(typed: String, short: String) throws {
            #expect(try trigger(after: typed, from: [short]) == nil)
        }

        @Test("Am Wortanfang und nach Satzzeichen löst das Kürzel aus",
              arguments: [("sg", "sg"), ("mfg#", "mfg#"), ("(sg", "sg"), ("Hallo,mfg#", "mfg#"), ("und/sg", "sg")])
        func atWordStart(typed: String, short: String) throws {
            #expect(try trigger(after: typed, from: [short]) == short)
        }

        @Test("Das längere Kürzel gewinnt weiterhin")
        func longestWins() throws {
            #expect(try trigger(after: "msg", from: ["sg", "msg"]) == "msg")
        }
    }
}
