import Foundation

public enum PlaybackState: String, Sendable, Equatable {
    case playing
    case paused
    case stopped

    public init(spotifyState: String) {
        switch spotifyState.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "playing":
            self = .playing
        case "paused":
            self = .paused
        default:
            self = .stopped
        }
    }
}

public enum MusicSource: String, CaseIterable, Identifiable, Sendable {
    case spotify
    case appleMusic = "apple_music"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .spotify:
            return "Spotify"
        case .appleMusic:
            return "Music"
        }
    }

    public var bundleID: String {
        switch self {
        case .spotify:
            return "com.spotify.client"
        case .appleMusic:
            return "com.apple.Music"
        }
    }

    public var appleScriptAppName: String {
        switch self {
        case .spotify:
            return "Spotify"
        case .appleMusic:
            return "Music"
        }
    }
}

public enum PlayerSourcePreference: String, CaseIterable, Identifiable, Sendable {
    case auto
    case spotifyOnly = "spotify_only"
    case appleMusicOnly = "apple_music_only"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .auto:
            return "Auto"
        case .spotifyOnly:
            return "Spotify only"
        case .appleMusicOnly:
            return "Apple Music only"
        }
    }

    public func allows(_ source: MusicSource) -> Bool {
        switch self {
        case .auto:
            return true
        case .spotifyOnly:
            return source == .spotify
        case .appleMusicOnly:
            return source == .appleMusic
        }
    }
}

public enum RepeatMode: String, Sendable, Equatable {
    case off
    case all
    case one

    public var isActive: Bool {
        self != .off
    }

    public var symbolName: String {
        switch self {
        case .one:
            return "repeat.1"
        case .off, .all:
            return "repeat"
        }
    }

    public var helpText: String {
        switch self {
        case .off:
            return "Repeat: Off"
        case .all:
            return "Repeat: All"
        case .one:
            return "Repeat: One"
        }
    }
}

public enum DisplayFormat: String, CaseIterable, Identifiable, Sendable {
    case songArtist = "song_artist"
    case artistSong = "artist_song"
    case songOnly = "song_only"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .songArtist:
            return "Song – Artist"
        case .artistSong:
            return "Artist – Song"
        case .songOnly:
            return "Song only"
        }
    }
}

public struct TrackInfo: Equatable, Sendable {
    public var id: String
    public var title: String
    public var artist: String
    public var album: String
    public var artworkURL: URL?
    public var durationSeconds: Double
    public var positionSeconds: Double
    public var state: PlaybackState

    public static let empty = TrackInfo(
        id: "",
        title: "",
        artist: "",
        album: "",
        artworkURL: nil,
        durationSeconds: 0,
        positionSeconds: 0,
        state: .stopped
    )

    public init(
        id: String,
        title: String,
        artist: String,
        album: String,
        artworkURL: URL?,
        durationSeconds: Double,
        positionSeconds: Double,
        state: PlaybackState
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.artworkURL = artworkURL
        self.durationSeconds = durationSeconds
        self.positionSeconds = positionSeconds
        self.state = state
    }

    public var shouldShowInMenuBar: Bool {
        shouldShowInMenuBar(showWhenPaused: false)
    }

    public func shouldShowInMenuBar(showWhenPaused: Bool) -> Bool {
        let hasTitle = !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard hasTitle else { return false }
        switch state {
        case .playing:
            return true
        case .paused:
            return showWhenPaused
        case .stopped:
            return false
        }
    }

    public func formattedMenuBarText(format: DisplayFormat) -> String {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleanTitle.isEmpty else { return "" }

        switch format {
        case .songArtist:
            return cleanArtist.isEmpty ? cleanTitle : "\(cleanTitle) – \(cleanArtist)"
        case .artistSong:
            return cleanArtist.isEmpty ? cleanTitle : "\(cleanArtist) – \(cleanTitle)"
        case .songOnly:
            return cleanTitle
        }
    }

    public var progress: Double {
        guard durationSeconds > 0 else { return 0 }
        return min(max(positionSeconds / durationSeconds, 0), 1)
    }

    public static func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds > 0 else { return "0:00" }
        let totalSeconds = Int(seconds.rounded(.down))
        let minutes = totalSeconds / 60
        let remainingSeconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, remainingSeconds)
    }
}

public struct SpotifyNotificationPayload: Sendable {
    public let playerState: String?
    public let trackID: String?
    public let name: String?
    public let artist: String?
    public let album: String?
    public let durationMs: Double?
    public let playbackPosition: Double?

    public init(userInfo: [AnyHashable: Any]) {
        self.playerState = userInfo["Player State"] as? String
        self.trackID = userInfo["Track ID"] as? String
        self.name = userInfo["Name"] as? String
        self.artist = userInfo["Artist"] as? String
        self.album = userInfo["Album"] as? String
        self.durationMs = (userInfo["Duration"] as? NSNumber)?.doubleValue
        self.playbackPosition = (userInfo["Playback Position"] as? NSNumber)?.doubleValue
    }
}

public struct SpotifyPlaybackSnapshot: Equatable, Sendable {
    public let track: TrackInfo
    public let volume: Double?
    public let isShuffling: Bool?
    public let repeatMode: RepeatMode?

    public init(track: TrackInfo, volume: Double?, isShuffling: Bool?, repeatMode: RepeatMode?) {
        self.track = track
        self.volume = volume
        self.isShuffling = isShuffling
        self.repeatMode = repeatMode
    }
}

public enum SpotifyParser {
    public static let fieldSeparator = "\u{001F}"

    /// Parses the delimited output returned by our Spotify AppleScript query:
    /// `state␟id␟title␟artist␟album␟artworkURL␟durationMs␟positionSec`
    public static func parseAppleScriptOutput(_ output: String) -> TrackInfo? {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let parts = trimmed.components(separatedBy: fieldSeparator)
        guard parts.count >= 8 else { return nil }

        let state = PlaybackState(spotifyState: parts[0])
        if state == .stopped {
            return .empty
        }

        let id = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        let title = parts[2].trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = parts[3].trimmingCharacters(in: .whitespacesAndNewlines)
        let album = parts[4].trimmingCharacters(in: .whitespacesAndNewlines)
        let artworkString = parts[5].trimmingCharacters(in: .whitespacesAndNewlines)
        let artworkURL = artworkString.isEmpty ? nil : URL(string: artworkString)

        // Spotify AppleScript returns duration in milliseconds and player position in seconds.
        let rawDuration = Double(parts[6].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let durationSeconds = rawDuration > 10_000 ? rawDuration / 1000.0 : rawDuration
        let positionSeconds = Double(parts[7].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0

        return TrackInfo(
            id: id,
            title: title,
            artist: artist,
            album: album,
            artworkURL: artworkURL,
            durationSeconds: max(durationSeconds, 0),
            positionSeconds: max(positionSeconds, 0),
            state: state
        )
    }

    /// Parses the extended delimited output returned by Spotify AppleScript:
    /// `state␟id␟title␟artist␟album␟artworkURL␟durationMs␟positionSec[␟volume␟shuffling␟repeating]`
    public static func parseAppleScriptSnapshot(_ output: String) -> SpotifyPlaybackSnapshot? {
        guard let track = parseAppleScriptOutput(output) else { return nil }
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.components(separatedBy: fieldSeparator)

        var volume: Double?
        var isShuffling: Bool?
        var repeatMode: RepeatMode?

        if parts.count >= 11 {
            if let rawVol = Double(parts[8].trimmingCharacters(in: .whitespacesAndNewlines)), rawVol.isFinite {
                volume = min(max(rawVol, 0), 100)
            }
            let shuffleStr = parts[9].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if shuffleStr == "true" || shuffleStr == "false" {
                isShuffling = (shuffleStr == "true")
            }
            let repeatStr = parts[10].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if repeatStr == "true" {
                repeatMode = .all
            } else if repeatStr == "false" {
                repeatMode = .off
            }
        }

        return SpotifyPlaybackSnapshot(
            track: track,
            volume: volume,
            isShuffling: isShuffling,
            repeatMode: repeatMode
        )
    }

    /// Parses `userInfo` from Spotify's `com.spotify.client.PlaybackStateChanged` distributed notification.
    public static func parseNotificationUserInfo(
        _ userInfo: [AnyHashable: Any],
        existingTrack: TrackInfo
    ) -> TrackInfo {
        parseNotificationPayload(SpotifyNotificationPayload(userInfo: userInfo), existingTrack: existingTrack)
    }

    public static func parseNotificationPayload(
        _ payload: SpotifyNotificationPayload,
        existingTrack: TrackInfo
    ) -> TrackInfo {
        let rawState = payload.playerState ?? "Stopped"
        let state = PlaybackState(spotifyState: rawState)
        if state == .stopped {
            return .empty
        }

        let id = payload.trackID ?? existingTrack.id
        let title = payload.name ?? existingTrack.title
        let artist = payload.artist ?? existingTrack.artist
        let album = payload.album ?? existingTrack.album

        let rawDuration = payload.durationMs ?? (existingTrack.durationSeconds * 1000.0)
        let durationSeconds = rawDuration > 10_000 ? rawDuration / 1000.0 : rawDuration

        let positionSeconds: Double
        if let position = payload.playbackPosition {
            positionSeconds = position
        } else if id == existingTrack.id {
            positionSeconds = existingTrack.positionSeconds
        } else {
            positionSeconds = 0
        }

        // Preserve cached artwork URL only if the track ID did not change.
        let artworkURL = (id == existingTrack.id) ? existingTrack.artworkURL : nil

        return TrackInfo(
            id: id,
            title: title,
            artist: artist,
            album: album,
            artworkURL: artworkURL,
            durationSeconds: max(durationSeconds, 0),
            positionSeconds: max(positionSeconds, 0),
            state: state
        )
    }
}

public struct AppleMusicNotificationPayload: Sendable {
    public let playerState: String?
    public let persistentID: String?
    public let name: String?
    public let artist: String?
    public let album: String?
    public let totalTimeMs: Double?

    public init(userInfo: [AnyHashable: Any]) {
        self.playerState = userInfo["Player State"] as? String
        if let strID = userInfo["PersistentID"] as? String {
            self.persistentID = strID
        } else if let numID = userInfo["PersistentID"] as? NSNumber {
            self.persistentID = numID.stringValue
        } else {
            self.persistentID = nil
        }
        self.name = userInfo["Name"] as? String
        self.artist = userInfo["Artist"] as? String
        self.album = userInfo["Album"] as? String
        self.totalTimeMs = (userInfo["Total Time"] as? NSNumber)?.doubleValue
    }
}

public enum AppleMusicParser {
    public static let fieldSeparator = "\u{001F}"

    /// Parses the delimited output returned by our Apple Music AppleScript query:
    /// `state␟persistentID␟title␟artist␟album␟durationSec␟positionSec␟volume␟shuffling␟repeatMode`
    public static func parseAppleScriptSnapshot(_ output: String) -> SpotifyPlaybackSnapshot? {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let parts = trimmed.components(separatedBy: fieldSeparator)
        guard parts.count >= 7 else { return nil }

        let state = PlaybackState(spotifyState: parts[0])
        var volume: Double?
        var isShuffling: Bool?
        var repeatMode: RepeatMode?

        if parts.count >= 10 {
            if let rawVol = Double(parts[7].trimmingCharacters(in: .whitespacesAndNewlines)), rawVol.isFinite {
                volume = min(max(rawVol, 0), 100)
            }
            let shuffleStr = parts[8].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if shuffleStr == "true" || shuffleStr == "false" {
                isShuffling = (shuffleStr == "true")
            }
            let repeatStr = parts[9].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            switch repeatStr {
            case "all":
                repeatMode = .all
            case "one":
                repeatMode = .one
            case "off":
                repeatMode = .off
            default:
                break
            }
        }

        if state == .stopped {
            return SpotifyPlaybackSnapshot(
                track: .empty,
                volume: volume,
                isShuffling: isShuffling,
                repeatMode: repeatMode
            )
        }

        let id = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        let title = parts[2].trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = parts[3].trimmingCharacters(in: .whitespacesAndNewlines)
        let album = parts[4].trimmingCharacters(in: .whitespacesAndNewlines)

        // Apple Music AppleScript returns duration and player position in seconds.
        let durationSeconds = Double(parts[5].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let positionSeconds = Double(parts[6].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0

        let track = TrackInfo(
            id: id.isEmpty ? "\(title)-\(artist)" : id,
            title: title,
            artist: artist,
            album: album,
            artworkURL: nil,
            durationSeconds: max(durationSeconds, 0),
            positionSeconds: max(positionSeconds, 0),
            state: state
        )

        return SpotifyPlaybackSnapshot(
            track: track,
            volume: volume,
            isShuffling: isShuffling,
            repeatMode: repeatMode
        )
    }

    /// Parses `userInfo` from Apple Music's `com.apple.Music.playerInfo` distributed notification.
    public static func parseNotificationUserInfo(
        _ userInfo: [AnyHashable: Any],
        existingTrack: TrackInfo
    ) -> TrackInfo {
        parseNotificationPayload(AppleMusicNotificationPayload(userInfo: userInfo), existingTrack: existingTrack)
    }

    public static func parseNotificationPayload(
        _ payload: AppleMusicNotificationPayload,
        existingTrack: TrackInfo
    ) -> TrackInfo {
        let rawState = payload.playerState ?? "Stopped"
        let state = PlaybackState(spotifyState: rawState)
        if state == .stopped {
            return .empty
        }

        let title = payload.name ?? existingTrack.title
        let artist = payload.artist ?? existingTrack.artist
        let album = payload.album ?? existingTrack.album
        let fallbackID = title.isEmpty ? existingTrack.id : "\(title)-\(artist)"
        let id = payload.persistentID ?? fallbackID

        let durationSeconds: Double
        if let totalMs = payload.totalTimeMs {
            durationSeconds = totalMs > 10_000 ? totalMs / 1000.0 : totalMs
        } else {
            durationSeconds = existingTrack.durationSeconds
        }

        let positionSeconds = (id == existingTrack.id) ? existingTrack.positionSeconds : 0

        return TrackInfo(
            id: id,
            title: title,
            artist: artist,
            album: album,
            artworkURL: nil,
            durationSeconds: max(durationSeconds, 0),
            positionSeconds: max(positionSeconds, 0),
            state: state
        )
    }
}
