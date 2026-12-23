import Cocoa
import SwiftUI

final class AboutWindowController: NSObject {
    static let shared = AboutWindowController()

    private var window: NSWindow?

    func show() {
        if window == nil { buildWindow() }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func buildWindow() {
        let host = NSHostingController(rootView: AboutView())
        let w = NSWindow(contentViewController: host)
        w.styleMask = [.titled, .closable, .fullSizeContentView]
        w.title = "Über Jellyfish"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.backgroundColor = Theme.canvas
        w.isReleasedWhenClosed = false
        w.center()
        window = w
    }
}

struct AboutView: View {
    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 88, height: 88)
                .padding(.bottom, 8)
            Text("Jellyfish").font(.system(size: 20, weight: .semibold))
            Text("Version \(Updater.version)").font(.system(size: 12.5)).foregroundStyle(.secondary)
            Button {
                Updater.checkManually()
            } label: {
                HStack(spacing: 6) { LucideView(.refreshCw, size: 13); Text("Nach Updates suchen") }
            }
            .buttonStyle(AppButtonStyle(look: .soft))
            .padding(.top, 16)
            Link("Symbole: Lucide (ISC-Lizenz)", destination: URL(string: "https://lucide.dev/license")!)
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .padding(.top, 12)
        }
        .padding(.horizontal, 32)
        .padding(.top, 40)
        .padding(.bottom, 22)
        .frame(width: 290)
    }
}
