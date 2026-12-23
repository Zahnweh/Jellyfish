import Cocoa
import SwiftUI

final class PreferencesWindowController: NSObject {
    static let shared = PreferencesWindowController()

    private var window: NSWindow?
    private let model = PreferencesModel()

    func show() {
        if window == nil { buildWindow() }
        updateSyncUI()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func updateSyncUI() {
        model.startsAtLogin = LoginItemManager.isEnabled
        model.syncPath = SnippetManager.shared.syncFolderURL?.path
        model.teamPath = SnippetManager.shared.teamFolderURL?.path
    }

    private func buildWindow() {
        let view = PreferencesView(
            model: model,
            toggleLogin: { [weak self] in
                LoginItemManager.isEnabled ? LoginItemManager.disable() : LoginItemManager.enable()
                self?.updateSyncUI()
            },
            chooseSync: { [weak self] in self?.chooseSyncFolder() },
            resetSync: { [weak self] in self?.resetSyncFolder() },
            chooseTeam: { [weak self] in self?.chooseTeamFolder() },
            resetTeam: { [weak self] in self?.resetTeamFolder() })
        let host = NSHostingController(rootView: view)
        host.sizingOptions = .preferredContentSize
        let w = NSWindow(contentViewController: host)
        w.styleMask = [.titled, .closable, .fullSizeContentView]
        w.title = "Einstellungen"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.backgroundColor = Theme.column
        w.isReleasedWhenClosed = false
        w.center()
        window = w
    }

    // MARK: - Personal sync actions

    private func chooseSyncFolder() {
        openFolderPanel(
            message: "Wähle den Ordner, in dem Jellyfish deine eigenen Snippets synchronisiert."
        ) { [weak self] url in
            if url.standardizedFileURL == SnippetManager.shared.teamFolderURL?.standardizedFileURL {
                self?.showConflictAlert(
                    "Persönlicher Sync-Ordner kann nicht der Team-Ordner sein",
                    info: "Wähle einen anderen Ordner für deinen persönlichen Sync, " +
                          "sonst überschreiben sich persönliche und geteilte Snippets gegenseitig.")
                return
            }
            SnippetManager.shared.setSyncFolder(url)
            self?.updateSyncUI()
        }
    }

    private func resetSyncFolder() {
        confirmReset(
            title: "Persönlichen Sync-Ordner entfernen?",
            info: "Jellyfish speichert deine Snippets wieder lokal. Die Daten im Sync-Ordner bleiben erhalten."
        ) { [weak self] in
            SnippetManager.shared.setSyncFolder(nil)
            self?.updateSyncUI()
        }
    }

    // MARK: - Team sync actions

    private func chooseTeamFolder() {
        openFolderPanel(
            message: "Wähle den gemeinsamen Ordner für Team-Snippets (z. B. ein geteilter Dropbox-Ordner)."
        ) { [weak self] url in
            if url.standardizedFileURL == SnippetManager.shared.syncFolderURL?.standardizedFileURL {
                self?.showConflictAlert(
                    "Team-Ordner kann nicht der persönliche Sync-Ordner sein",
                    info: "Wähle einen anderen Ordner für den Team-Sync, " +
                          "sonst überschreiben sich persönliche und geteilte Snippets gegenseitig.")
                return
            }
            SnippetManager.shared.setTeamFolder(url)
            self?.updateSyncUI()
            NotificationCenter.default.post(name: .snippetsDidReloadExternally, object: nil)
        }
    }

    private func resetTeamFolder() {
        confirmReset(
            title: "Team-Sync entfernen?",
            info: "Team-Ordner werden wieder zu persönlichen Ordnern. Die Daten im Team-Ordner bleiben erhalten."
        ) { [weak self] in
            SnippetManager.shared.setTeamFolder(nil)
            self?.updateSyncUI()
            NotificationCenter.default.post(name: .snippetsDidReloadExternally, object: nil)
        }
    }

    // MARK: - Helpers

    private func showConflictAlert(_ title: String, info: String) {
        guard let w = window else { return }
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = info
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        alert.beginSheetModal(for: w) { _ in }
    }

    private func openFolderPanel(message: String, completion: @escaping (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Ordner wählen"
        panel.message = message
        guard let w = window else { return }
        panel.beginSheetModal(for: w) { response in
            guard response == .OK, let url = panel.url else { return }
            completion(url)
        }
    }

    private func confirmReset(title: String, info: String, completion: @escaping () -> Void) {
        guard let w = window else { return }
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = info
        alert.addButton(withTitle: "Entfernen")
        alert.addButton(withTitle: "Abbrechen")
        alert.beginSheetModal(for: w) { response in
            guard response == .alertFirstButtonReturn else { return }
            completion()
        }
    }
}

// MARK: - Ansicht

final class PreferencesModel: ObservableObject {
    @Published var startsAtLogin = false
    @Published var syncPath: String?
    @Published var teamPath: String?
}

struct PreferencesView: View {
    @ObservedObject var model: PreferencesModel
    let toggleLogin: () -> Void
    let chooseSync: () -> Void
    let resetSync: () -> Void
    let chooseTeam: () -> Void
    let resetTeam: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Einstellungen").font(.system(size: 20, weight: .semibold)).padding(.bottom, 2)

            section(.power, "Beim Login starten", "Jellyfish läuft dann immer im Hintergrund mit.") {
                Toggle("Beim Login starten", isOn: Binding(get: { model.startsAtLogin }, set: { _ in toggleLogin() }))
                    .toggleStyle(.switch).labelsHidden().tint(Color(nsColor: Theme.accent))
            }
            section(.cloud, "Persönlicher Sync",
                    "Ein Ordner in iCloud Drive, Dropbox o. ä. hält deine Bausteine auf all deinen Geräten gleich.") {
                EmptyView()
            } footer: {
                folder(model.syncPath, empty: "Lokal, kein Sync", reset: "Lokal zurücksetzen",
                       choose: chooseSync, onReset: resetSync)
            }
            section(.users, "Team-Sync",
                    "Über einen gemeinsamen Ordner teilst du einzelne Baustein-Ordner mit deinem Team. "
                        + "Zum Teilen: Rechtsklick auf den Ordner, dann „Mit Team teilen“.") {
                EmptyView()
            } footer: {
                folder(model.teamPath, empty: "Nicht eingerichtet", reset: "Team-Sync entfernen",
                       choose: chooseTeam, onReset: resetTeam)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 40)
        .padding(.bottom, 24)
        .frame(width: 480)
    }

    private func section(_ icon: LucideIcon, _ title: String, _ hint: String,
                         @ViewBuilder accessory: () -> some View,
                         @ViewBuilder footer: () -> some View = { EmptyView() }) -> some View {
        HStack(alignment: .top, spacing: 12) {
            LucideView(icon, size: 16)
                .foregroundStyle(Color(nsColor: Theme.accent))
                .frame(width: 32, height: 32)
                .background(Color(nsColor: Theme.accentSoft), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13.5, weight: .semibold))
                Text(hint).font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                footer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            accessory()
        }
        .padding(14)
        .card()
    }

    private func folder(_ path: String?, empty: String, reset: String,
                        choose: @escaping () -> Void, onReset: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                LucideView(.folder, size: 13)
                Text(path ?? empty)
                    .font(path == nil ? .system(size: 12) : .system(size: 11.5, design: .monospaced))
                    .lineLimit(1).truncationMode(.middle)
                    .help(path ?? "")
                Spacer(minLength: 0)
            }
            .foregroundStyle(path == nil ? .secondary : .primary)
            .fieldBox()
            HStack(spacing: 6) {
                Button("Ordner wählen …", action: choose).buttonStyle(AppButtonStyle(look: .soft))
                if path != nil { Button(reset, action: onReset).buttonStyle(AppButtonStyle(look: .danger)) }
            }
        }
        .padding(.top, 8)
    }
}
