import ServiceManagement
import SwiftUI

struct LidlessApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    private var menuBarImageName: String {
        delegate.controller.preferences.isEnabled ? "LidOnTemplate" : "LidOffTemplate"
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView(controller: delegate.controller)
        } label: {
            Image(nsImage: NSImage(named: menuBarImageName)!)
                .accessibilityLabel("Lidless")
        }
        .menuBarExtraStyle(.window)
        Settings {
            SettingsView(controller: delegate.controller)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let hasOfferedLoginItemKey = "hasOfferedLoginItem"

    let controller = LidController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller.start()
        offerLoginItemOnFirstLaunch()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.stop()
    }

    private func offerLoginItemOnFirstLaunch() {
        guard !UserDefaults.standard.bool(forKey: Self.hasOfferedLoginItemKey) else { return }
        UserDefaults.standard.set(true, forKey: Self.hasOfferedLoginItemKey)

        let alert = NSAlert()
        alert.messageText = "Start Lidless when you log in?"
        alert.informativeText = "Lidless only works while it is running. You can change this later in Settings."
        alert.addButton(withTitle: "Start at Login")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try SMAppService.mainApp.register()
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
