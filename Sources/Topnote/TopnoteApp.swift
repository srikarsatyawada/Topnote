import AppKit
import TopnoteCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let preferences = PreferencesStore()
    private let spotify = SpotifyController()
    private var statusBarController: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        statusBarController = StatusBarController(spotify: spotify, preferences: preferences)
        spotify.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        spotify.stop()
        statusBarController?.shutdown()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusBarController?.revealPopoverTemporarily()
        return true
    }
}

@main
struct TopnoteMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
