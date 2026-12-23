import AppKit
import Testing
@testable import Jellyfish

extension JellyfishTests {
    /// Arbeitet auf einer eigenen Zwischenablage, die echte bleibt unberührt.
    @MainActor struct PasteboardSnapshotTests {
        private func afterSnippet(_ copy: (NSPasteboard) -> Void, check: (NSPasteboard) throws -> Void) throws {
            let pb = NSPasteboard.withUniqueName()
            defer { pb.releaseGlobally() }
            pb.clearContents()
            copy(pb)
            let snapshot = PasteboardSnapshot(of: pb)
            pb.clearContents()
            pb.setString("Mit freundlichen Grüßen", forType: .string)
            snapshot.restore(to: pb)
            try check(pb)
        }

        @Test("Ein kopiertes Bild ist danach noch da")
        func image() throws {
            let png = Data([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]), tiff = Data([0x4D, 0x4D, 0, 42, 9])
            try afterSnippet {
                $0.setData(png, forType: .png)
                $0.setData(tiff, forType: .tiff)
            } check: {
                #expect($0.data(forType: .png) == png)
                #expect($0.data(forType: .tiff) == tiff)
                #expect($0.string(forType: .string) == nil)
            }
        }

        @Test("Mehrere kopierte Dateien sind danach noch da")
        func files() throws {
            let urls = ["/tmp/a.pdf", "/tmp/b.pdf"].map { NSURL(fileURLWithPath: $0) }
            try afterSnippet { $0.writeObjects(urls) } check: {
                let restored = try #require($0.readObjects(forClasses: [NSURL.self]) as? [NSURL])
                #expect(restored.map(\.path) == urls.map(\.path))
            }
        }

        @Test("Formatierter Text behält Format und Reihenfolge")
        func richText() throws {
            let rtf = Data("{\\rtf1 fett}".utf8)
            try afterSnippet {
                $0.setData(rtf, forType: .rtf)
                $0.setString("fett", forType: .string)
            } check: {
                #expect($0.data(forType: .rtf) == rtf)
                #expect($0.string(forType: .string) == "fett")
                #expect($0.pasteboardItems?.first?.types.first == .rtf)
            }
        }

        @Test("Eine leere Zwischenablage ist danach wieder leer")
        func empty() throws {
            try afterSnippet { _ in } check: { #expect($0.pasteboardItems?.isEmpty ?? true) }
        }
    }
}
