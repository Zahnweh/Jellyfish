import Foundation
import Testing
@testable import Jellyfish

extension JellyfishTests {
    @MainActor struct QuarantineTests {
        private let quarantine = "com.apple.quarantine", other = "local.jellyfish.test"

        private func has(_ name: String, _ url: URL) -> Bool { getxattr(url.path, name, nil, 0, 0, XATTR_NOFOLLOW) >= 0 }

        @Test("Quarantäne verschwindet überall im App-Paket, andere Attribute bleiben")
        func stripsWholeBundle() throws {
            let bundle = FileManager.default.temporaryDirectory
                .appendingPathComponent("jellyfish-tests-\(UUID().uuidString)/Test App.app")
            defer { try? FileManager.default.removeItem(at: bundle.deletingLastPathComponent()) }
            let folder = bundle.appendingPathComponent("Contents/MacOS"), file = folder.appendingPathComponent("App")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data("x".utf8).write(to: file)
            for url in [bundle, folder, file] {
                for name in [quarantine, other] {
                    try #require(setxattr(url.path, name, "0081;0;Test;", 12, 0, 0) == 0)
                }
            }

            AppDelegate.stripQuarantine(from: bundle)

            for url in [bundle, folder, file] {
                #expect(!has(quarantine, url))
                #expect(has(other, url))
            }
        }
    }
}
