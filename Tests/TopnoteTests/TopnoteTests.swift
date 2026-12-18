import Foundation
import Testing
@testable import TopnoteCore

@Suite("TrackInfo & Display Formatting")
struct TrackInfoTests {
    @Test("Formats song and artist across all display formats")
    func displayFormats() {
        let track = TrackInfo(
            id: "spotify:track:123",
            title: "Blinding Lights",
            artist: "The Weeknd",
            album: "After Hours",
            artworkURL: nil,
            durationSeconds: 200,
            positionSeconds: 45,
            state: .playing
        )

        #expect(track.formattedMenuBarText(format: .songArtist) == "Blinding Lights – The Weeknd")
        #expect(track.formattedMenuBarText(format: .artistSong) == "The Weeknd – Blinding Lights")
        #expect(track.formattedMenuBarText(format: .songOnly) == "Blinding Lights")
    }

    @Test("Falls back to title when artist is empty")
    func missingArtistFallback() {
        let track = TrackInfo(
            id: "1",
            title: "Podcast Episode",
            artist: "   ",
            album: "",
            artworkURL: nil,
            durationSeconds: 0,
            positionSeconds: 0,
            state: .playing
        )

        #expect(track.formattedMenuBarText(format: .songArtist) == "Podcast Episode")
        #expect(track.formattedMenuBarText(format: .artistSong) == "Podcast Episode")
    }

    @Test("Menu bar visibility hides when paused or stopped")
    func menuBarVisibility() {
        let playing = TrackInfo(
            id: "1",
            title: "Starboy",
            artist: "The Weeknd",
            album: "Starboy",
            artworkURL: nil,
            durationSeconds: 230,
            positionSeconds: 10,
            state: .playing
        )
        var paused = playing
        paused.state = .paused

        var stopped = playing
        stopped.state = .stopped

        var emptyTitle = playing
        emptyTitle.title = "   "

        #expect(playing.shouldShowInMenuBar == true)
        #expect(paused.shouldShowInMenuBar == false)
        #expect(paused.shouldShowInMenuBar(showWhenPaused: true) == true)
        #expect(stopped.shouldShowInMenuBar == false)
        #expect(stopped.shouldShowInMenuBar(showWhenPaused: true) == false)
        #expect(emptyTitle.shouldShowInMenuBar == false)
        #expect(emptyTitle.shouldShowInMenuBar(showWhenPaused: true) == false)
    }

    @Test("Formats elapsed and duration timestamps")
    func timeFormatting() {
        #expect(TrackInfo.formatTime(0) == "0:00")
        #expect(TrackInfo.formatTime(5) == "0:05")
        #expect(TrackInfo.formatTime(65) == "1:05")
        #expect(TrackInfo.formatTime(200.9) == "3:20")
        #expect(TrackInfo.formatTime(-10) == "0:00")
    }
}

@Suite("SpotifyParser")
struct SpotifyParserTests {
    @Test("Parses delimited AppleScript output with special characters and ms duration")
    func parseAppleScriptPlaying() {
        let sep = SpotifyParser.fieldSeparator
        let raw = [
            "playing",
            "spotify:track:abc",
            "Time (2011 Remaster) – Live",
            "Pink Floyd",
            "The Dark Side of the Moon",
            "https://i.scdn.co/image/ab67616d0000b273",
            "413947",
            "125.5"
        ].joined(separator: sep)

        let parsed = SpotifyParser.parseAppleScriptOutput(raw)
        #expect(parsed != nil)
        #expect(parsed?.state == .playing)
        #expect(parsed?.id == "spotify:track:abc")
        #expect(parsed?.title == "Time (2011 Remaster) – Live")
        #expect(parsed?.artist == "Pink Floyd")
        #expect(parsed?.album == "The Dark Side of the Moon")
        #expect(parsed?.artworkURL?.absoluteString == "https://i.scdn.co/image/ab67616d0000b273")
        #expect(parsed?.durationSeconds == 413.947)
        #expect(parsed?.positionSeconds == 125.5)
    }

    @Test("Parses stopped AppleScript output as empty track")
    func parseAppleScriptStopped() {
        let sep = SpotifyParser.fieldSeparator
        let raw = ["stopped", "", "", "", "", "", "0", "0"].joined(separator: sep)
        let parsed = SpotifyParser.parseAppleScriptOutput(raw)
        #expect(parsed == .empty)
    }

    @Test("Parses extended AppleScript snapshot with volume, shuffle, and repeat")
    func parseAppleScriptSnapshot() {
        let sep = SpotifyParser.fieldSeparator
        let raw = [
            "playing",
            "spotify:track:xyz",
            "Midnight City",
            "M83",
            "Hurry Up, We're Dreaming",
            "https://i.scdn.co/image/test",
            "243000",
            "60.0",
            "72",
            "true",
            "true"
        ].joined(separator: sep)

        let snapshot = SpotifyParser.parseAppleScriptSnapshot(raw)
        #expect(snapshot != nil)
        #expect(snapshot?.track.title == "Midnight City")
        #expect(snapshot?.volume == 72)
        #expect(snapshot?.isShuffling == true)
        #expect(snapshot?.repeatMode == .all)
    }

    @Test("Parses DistributedNotificationCenter payload and preserves artwork for same track")
    func parseNotificationPayload() {
        let existing = TrackInfo(
            id: "spotify:track:1",
            title: "Song A",
            artist: "Artist A",
            album: "Album A",
            artworkURL: URL(string: "https://example.com/art.jpg"),
            durationSeconds: 180,
            positionSeconds: 30,
            state: .playing
        )

        let pausedInfo: [AnyHashable: Any] = [
            "Player State": "Paused",
            "Track ID": "spotify:track:1",
            "Name": "Song A",
            "Artist": "Artist A",
            "Album": "Album A",
            "Duration": NSNumber(value: 180_000),
            "Playback Position": NSNumber(value: 42.0)
        ]

        let paused = SpotifyParser.parseNotificationUserInfo(pausedInfo, existingTrack: existing)
        #expect(paused.state == .paused)
        #expect(paused.shouldShowInMenuBar == false)
        #expect(paused.artworkURL == existing.artworkURL)
        #expect(paused.positionSeconds == 42.0)

        let nextTrackInfo: [AnyHashable: Any] = [
            "Player State": "Playing",
            "Track ID": "spotify:track:2",
            "Name": "Song B",
            "Artist": "Artist B",
            "Album": "Album B",
            "Duration": NSNumber(value: 240_000)
        ]

        let next = SpotifyParser.parseNotificationUserInfo(nextTrackInfo, existingTrack: paused)
        #expect(next.state == .playing)
        #expect(next.shouldShowInMenuBar == true)
        #expect(next.artworkURL == nil)
        #expect(next.title == "Song B")
    }
}

@Suite("PreferencesStore")
@MainActor
struct PreferencesStoreTests {
    @Test("Persists and clamps preferences")
    func persistenceAndClamping() {
        let suiteName = "com.srikar.Topnote.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = PreferencesStore(defaults: defaults)
        #expect(store.maxWidth == PreferencesStore.defaultMaxWidth)
        #expect(store.displayFormat == .songArtist)
        #expect(store.enableMarquee == true)
        #expect(store.showWhenPaused == false)
        #expect(store.showEqualizer == false)

        store.maxWidth = 999
        #expect(store.maxWidth == PreferencesStore.maxWidthLimit)

        store.maxWidth = 20
        #expect(store.maxWidth == PreferencesStore.minWidth)

        store.maxWidth = 210
        store.displayFormat = .artistSong
        store.enableMarquee = false
        store.showWhenPaused = true
        store.showEqualizer = true

        let reloaded = PreferencesStore(defaults: defaults)
        #expect(reloaded.maxWidth == 210)
        #expect(reloaded.displayFormat == .artistSong)
        #expect(reloaded.enableMarquee == false)
        #expect(reloaded.showWhenPaused == true)
        #expect(reloaded.showEqualizer == true)
    }
}

@Suite("MenuBarLabelConfig")
struct MenuBarLabelConfigTests {
    @Test("Determines continuous marquee scrolling and cycle metrics")
    func marqueeMetrics() {
        let shortConfig = MenuBarLabelConfig(
            text: "Short",
            measuredTextWidth: 40,
            maxWidth: 160,
            enableMarquee: true
        )
        #expect(shortConfig.needsScroll == false)

        let longConfig = MenuBarLabelConfig(
            text: "A Very Long Track Title – Some Artist Name",
            measuredTextWidth: 260,
            maxWidth: 160,
            enableMarquee: true
        )
        #expect(longConfig.needsScroll == true)
        #expect(longConfig.cycleDistance == 260 + MenuBarTextMetrics.marqueeGap)
        #expect(longConfig.scrollDuration == Double(longConfig.cycleDistance / MenuBarTextMetrics.marqueeSpeed))

        let disabledConfig = MenuBarLabelConfig(
            text: "A Very Long Track Title – Some Artist Name",
            measuredTextWidth: 260,
            maxWidth: 160,
            enableMarquee: false
        )
        #expect(disabledConfig.needsScroll == false)

        let pausedConfig = MenuBarLabelConfig(
            text: "A Very Long Track Title – Some Artist Name",
            measuredTextWidth: 260,
            maxWidth: 160,
            enableMarquee: true,
            showEqualizer: true,
            isPlaying: false,
            isDimmed: true
        )
        #expect(pausedConfig.needsScroll == false)
        #expect(pausedConfig.leadingAccessoryWidth == MenuBarTextMetrics.equalizerSlotWidth)
        #expect(pausedConfig.contentWidth == 160 - MenuBarTextMetrics.horizontalPadding - MenuBarTextMetrics.equalizerSlotWidth)
    }
}

@Suite("SpotifyController Seeking")
struct SpotifySeekTests {
    @Test("Clamps seek positions safely within track duration")
    func clampSeekPosition() {
        #expect(SpotifyController.clampSeekPosition(-15, duration: 200) == 0)
        #expect(SpotifyController.clampSeekPosition(0, duration: 200) == 0)
        #expect(SpotifyController.clampSeekPosition(85.5, duration: 200) == 85.5)
        #expect(SpotifyController.clampSeekPosition(250, duration: 200) == 200)
        #expect(SpotifyController.clampSeekPosition(.nan, duration: 200) == 0)
        #expect(SpotifyController.clampSeekPosition(.infinity, duration: 200) == 0)
        #expect(SpotifyController.clampSeekPosition(30, duration: 0) == 0)
    }

    @Test("Formats locale-safe Spotify seek AppleScript command")
    func seekAppleScriptFormatting() {
        #expect(
            SpotifyController.makeSeekAppleScript(seconds: 100.25)
                == "tell application \"Spotify\" to set player position to 100.25"
        )
        #expect(
            SpotifyController.makeSeekAppleScript(seconds: -5)
                == "tell application \"Spotify\" to set player position to 0.00"
        )
    }

    @Test("Clamps volume and formats volume, shuffle, and repeat AppleScripts")
    func playbackControlScripts() {
        #expect(SpotifyController.clampVolume(-10) == 0)
        #expect(SpotifyController.clampVolume(54.6) == 55)
        #expect(SpotifyController.clampVolume(150) == 100)
        #expect(SpotifyController.clampVolume(.nan) == 0)

        #expect(
            SpotifyController.makeVolumeAppleScript(volume: 64.4)
                == "tell application \"Spotify\" to set sound volume to 64"
        )
        #expect(
            SpotifyController.makeShuffleAppleScript(enabled: true)
                == "tell application \"Spotify\" to set shuffling to true"
        )
        #expect(
            SpotifyController.makeRepeatAppleScript(enabled: false)
                == "tell application \"Spotify\" to set repeating to false"
        )
    }
}
