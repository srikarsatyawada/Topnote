import Foundation
import Observation
import ServiceManagement

@MainActor
@Observable
public final class PreferencesStore {
    public static let minWidth: Double = 100
    public static let maxWidthLimit: Double = 280
    public static let defaultMaxWidth: Double = 180

    private enum Keys {
        static let maxWidth = "topnote.maxWidth"
        static let displayFormat = "topnote.displayFormat"
        static let enableMarquee = "topnote.enableMarquee"
        static let showWhenPaused = "topnote.showWhenPaused"
        static let showEqualizer = "topnote.showEqualizer"
        static let playerSource = "topnote.playerSource"
    }

    private let defaults: UserDefaults

    public var maxWidth: Double {
        didSet {
            let clamped = min(max(maxWidth, Self.minWidth), Self.maxWidthLimit)
            if clamped != maxWidth {
                maxWidth = clamped
                return
            }
            defaults.set(maxWidth, forKey: Keys.maxWidth)
        }
    }

    public var displayFormat: DisplayFormat {
        didSet {
            defaults.set(displayFormat.rawValue, forKey: Keys.displayFormat)
        }
    }

    public var enableMarquee: Bool {
        didSet {
            defaults.set(enableMarquee, forKey: Keys.enableMarquee)
        }
    }

    public var showWhenPaused: Bool {
        didSet {
            defaults.set(showWhenPaused, forKey: Keys.showWhenPaused)
        }
    }

    public var showEqualizer: Bool {
        didSet {
            defaults.set(showEqualizer, forKey: Keys.showEqualizer)
        }
    }

    public var playerSource: PlayerSourcePreference {
        didSet {
            defaults.set(playerSource.rawValue, forKey: Keys.playerSource)
        }
    }

    public var launchAtLogin: Bool = false
    public var launchAtLoginError: String?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let storedWidth = defaults.object(forKey: Keys.maxWidth) as? Double ?? Self.defaultMaxWidth
        self.maxWidth = min(max(storedWidth, Self.minWidth), Self.maxWidthLimit)

        if let rawFormat = defaults.string(forKey: Keys.displayFormat),
           let parsedFormat = DisplayFormat(rawValue: rawFormat) {
            self.displayFormat = parsedFormat
        } else {
            self.displayFormat = .songArtist
        }

        if defaults.object(forKey: Keys.enableMarquee) != nil {
            self.enableMarquee = defaults.bool(forKey: Keys.enableMarquee)
        } else {
            self.enableMarquee = true
        }

        if defaults.object(forKey: Keys.showWhenPaused) != nil {
            self.showWhenPaused = defaults.bool(forKey: Keys.showWhenPaused)
        } else {
            self.showWhenPaused = false
        }

        if defaults.object(forKey: Keys.showEqualizer) != nil {
            self.showEqualizer = defaults.bool(forKey: Keys.showEqualizer)
        } else {
            self.showEqualizer = false
        }

        if let rawSource = defaults.string(forKey: Keys.playerSource),
           let parsedSource = PlayerSourcePreference(rawValue: rawSource) {
            self.playerSource = parsedSource
        } else {
            self.playerSource = .auto
        }

        if Bundle.main.bundleURL.pathExtension == "app" {
            self.launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            launchAtLogin = false
            launchAtLoginError = "Move Topnote.app to /Applications to enable Launch at Login."
            return
        }

        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = SMAppService.mainApp.status == .enabled
            launchAtLoginError = nil
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            launchAtLoginError = error.localizedDescription
        }
    }
}
