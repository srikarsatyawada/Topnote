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
        state == .playing && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
