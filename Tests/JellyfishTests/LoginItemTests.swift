import Foundation
import ServiceManagement
import Testing
@testable import Jellyfish

/// Das echte Anmeldeobjekt wird nie angefasst: Status, Frage und Einschalten sind ersetzt.
extension JellyfishTests {
    @MainActor struct LoginItemTests {
        private let defaults = InMemoryDefaults()

        /// Ein Programmstart. Meldet, ob gefragt und ob eingeschaltet wurde.
        private func launch(status: SMAppService.Status, answer: Bool = true) -> (asked: Bool, enabled: Bool) {
            var asked = false, enabled = false
            LoginItemManager.askOnce(defaults: defaults, status: status,
                                     ask: { asked = true; return answer },
                                     enable: { enabled = true })
            return (asked, enabled)
        }

        @Test("Ausgeschalteter Autostart bleibt nach dem nächsten Start aus",
              arguments: [SMAppService.Status.notRegistered, .notFound, .requiresApproval])
        func staysOff(status: SMAppService.Status) {
            _ = launch(status: .enabled)
            let second = launch(status: status)
            #expect(!second.asked)
            #expect(!second.enabled)
        }

        @Test("Erster Start fragt, Ja schaltet ein", arguments: [SMAppService.Status.notRegistered, .notFound])
        func firstLaunchYes(status: SMAppService.Status) {
            let first = launch(status: status, answer: true)
            #expect(first.asked)
            #expect(first.enabled)
        }

        @Test("Nein schaltet nicht ein und wird nicht erneut gefragt")
        func firstLaunchNo() {
            let first = launch(status: .notRegistered, answer: false)
            #expect(first.asked)
            #expect(!first.enabled)
            let second = launch(status: .notRegistered)
            #expect(!second.asked)
            #expect(!second.enabled)
        }

        @Test("Wer schon entschieden hat, wird nach dem Update nicht gefragt",
              arguments: [SMAppService.Status.enabled, .requiresApproval])
        func existingChoice(status: SMAppService.Status) {
            let first = launch(status: status)
            #expect(!first.asked)
            #expect(!first.enabled)
        }
    }
}
