import AppKit
import Foundation
import Observation

public struct SourcePlaybackState: Equatable, Sendable {
    public var track: TrackInfo
    public var volume: Double
    public var isShuffling: Bool
    public var repeatMode: RepeatMode
    public var isRunning: Bool
    public var lastUpdated: Date

    public init(
        track: TrackInfo = .empty,
        volume: Double = 100,
        isShuffling: Bool = false,
        repeatMode: RepeatMode = .off,
        isRunning: Bool = false,
        lastUpdated: Date = .distantPast
    ) {
        self.track = track
        self.volume = volume
        self.isShuffling = isShuffling
        self.repeatMode = repeatMode
        self.isRunning = isRunning
        self.lastUpdated = lastUpdated
    }
}

@MainActor
@Observable
public final class MusicPlayerController {
    private static let spotifyNotificationName = Notification.Name("com.spotify.client.PlaybackStateChanged")
    private static let appleMusicNotificationName = Notification.Name("com.apple.Music.playerInfo")

    public private(set) var activeSource: MusicSource = .spotify
    public private(set) var track: TrackInfo = .empty
    public private(set) var artwork: NSImage?
    public private(set) var volume: Double = 100
    public private(set) var isShuffling: Bool = false
    public private(set) var repeatMode: RepeatMode = .off

    public var sourcePreference: PlayerSourcePreference = .auto {
        didSet {
            guard sourcePreference != oldValue else { return }
            recomputeActiveState()
            if sourcePreference.allows(.spotify), Self.isAppRunning(.spotify) {
                Task { await refresh(source: .spotify) }
            }
            if sourcePreference.allows(.appleMusic), Self.isAppRunning(.appleMusic) {
                Task { await refresh(source: .appleMusic) }
            }
        }
    }

    public var isPopoverOpen: Bool = false {
        didSet {
            updateProgressTimer()
            if isPopoverOpen {
                refreshRunningAllowedSources()
            }
        }
    }

    private var spotifyState = SourcePlaybackState()
    private var appleMusicState = SourcePlaybackState()
    private var spotifyArtwork: NSImage?
    private var appleMusicArtwork: NSImage?
    private var lastNonZeroVolume: [MusicSource: Double] = [.spotify: 70, .appleMusic: 70]

    private let spotifyArtworkCache = NSCache<NSURL, NSImage>()
    private let appleMusicArtworkCache = NSCache<NSString, NSImage>()

    private var spotifyArtworkTask: Task<Void, Never>?
    private var appleMusicArtworkTask: Task<Void, Never>?
    private var progressTask: Task<Void, Never>?
    private var seekTask: Task<Void, Never>?
    private var volumeTask: Task<Void, Never>?

    private var spotifyObserver: NSObjectProtocol?
    private var appleMusicObserver: NSObjectProtocol?
    private var terminateObserver: NSObjectProtocol?
    private var launchObserver: NSObjectProtocol?

    public var shouldShowInMenuBar: Bool {
        track.shouldShowInMenuBar
    }

    public func shouldShowInMenuBar(showWhenPaused: Bool) -> Bool {
        track.shouldShowInMenuBar(showWhenPaused: showWhenPaused)
    }

    public init(sourcePreference: PlayerSourcePreference = .auto) {
        self.sourcePreference = sourcePreference
        spotifyArtworkCache.countLimit = 40
        appleMusicArtworkCache.countLimit = 40
    }

    public func start() {
        spotifyState.isRunning = Self.isAppRunning(.spotify)
        appleMusicState.isRunning = Self.isAppRunning(.appleMusic)

        let distributedCenter = DistributedNotificationCenter.default()

        spotifyObserver = distributedCenter.addObserver(
            forName: Self.spotifyNotificationName,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let payload = SpotifyNotificationPayload(userInfo: notification.userInfo ?? [:])
            Task { @MainActor [weak self] in
                self?.handleSpotifyNotification(payload: payload)
            }
        }

        appleMusicObserver = distributedCenter.addObserver(
            forName: Self.appleMusicNotificationName,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let payload = AppleMusicNotificationPayload(userInfo: notification.userInfo ?? [:])
            Task { @MainActor [weak self] in
                self?.handleAppleMusicNotification(payload: payload)
            }
        }

        let workspaceCenter = NSWorkspace.shared.notificationCenter

        terminateObserver = workspaceCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let bundleID = app?.bundleIdentifier else { return }
            Task { @MainActor [weak self] in
                if bundleID == MusicSource.spotify.bundleID {
                    self?.handleAppTerminated(.spotify)
                } else if bundleID == MusicSource.appleMusic.bundleID {
                    self?.handleAppTerminated(.appleMusic)
                }
            }
        }

        launchObserver = workspaceCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let bundleID = app?.bundleIdentifier else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                if bundleID == MusicSource.spotify.bundleID {
                    self.spotifyState.isRunning = true
                    if self.sourcePreference.allows(.spotify) {
                        await self.refresh(source: .spotify)
                    }
                } else if bundleID == MusicSource.appleMusic.bundleID {
                    self.appleMusicState.isRunning = true
                    if self.sourcePreference.allows(.appleMusic) {
                        await self.refresh(source: .appleMusic)
                    }
                }
            }
        }

        recomputeActiveState()
        refreshRunningAllowedSources()
    }

    public func stop() {
        let distributedCenter = DistributedNotificationCenter.default()
        if let spotifyObserver {
            distributedCenter.removeObserver(spotifyObserver)
            self.spotifyObserver = nil
        }
        if let appleMusicObserver {
            distributedCenter.removeObserver(appleMusicObserver)
            self.appleMusicObserver = nil
        }
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        if let terminateObserver {
            workspaceCenter.removeObserver(terminateObserver)
            self.terminateObserver = nil
        }
        if let launchObserver {
            workspaceCenter.removeObserver(launchObserver)
            self.launchObserver = nil
        }
        spotifyArtworkTask?.cancel()
        appleMusicArtworkTask?.cancel()
        progressTask?.cancel()
        seekTask?.cancel()
        volumeTask?.cancel()
    }

    public func refresh(source: MusicSource) async {
        guard sourcePreference.allows(source) else { return }
        guard Self.isAppRunning(source) else {
            handleAppTerminated(source)
            return
        }

        switch source {
        case .spotify:
            await refreshSpotify()
        case .appleMusic:
            await refreshAppleMusic()
        }
    }

    public func togglePlayPause() {
        let source = activeSource
        guard Self.isAppRunning(source) else { return }
        let script = "tell application \"\(source.appleScriptAppName)\" to playpause"
        Task { [weak self] in
            _ = await Self.runAppleScript(script)
            try? await Task.sleep(for: .milliseconds(120))
            await self?.refresh(source: source)
        }
    }

    public func nextTrack() {
        let source = activeSource
        guard Self.isAppRunning(source) else { return }
        let script = "tell application \"\(source.appleScriptAppName)\" to next track"
        Task { [weak self] in
            _ = await Self.runAppleScript(script)
            try? await Task.sleep(for: .milliseconds(150))
            await self?.refresh(source: source)
        }
    }

    public func previousTrack() {
        let source = activeSource
        guard Self.isAppRunning(source) else { return }
        let script = "tell application \"\(source.appleScriptAppName)\" to previous track"
        Task { [weak self] in
            _ = await Self.runAppleScript(script)
            try? await Task.sleep(for: .milliseconds(150))
            await self?.refresh(source: source)
        }
    }

    public func seek(to seconds: Double) {
        let source = activeSource
        guard Self.isAppRunning(source), track.durationSeconds > 0 else { return }
        let clamped = SpotifyController.clampSeekPosition(seconds, duration: track.durationSeconds)
        updateState(for: source) { $0.track.positionSeconds = clamped }
        recomputeActiveState()

        seekTask?.cancel()
        let script = Self.makeSeekAppleScript(source: source, seconds: clamped)
        seekTask = Task { [weak self] in
            _ = await Self.runAppleScript(script)
            guard !Task.isCancelled else { return }
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            await self?.refresh(source: source)
        }
    }

    public func setVolume(_ newVolume: Double) {
        let source = activeSource
        guard Self.isAppRunning(source) else { return }
        let clamped = SpotifyController.clampVolume(newVolume)
        updateState(for: source) { $0.volume = clamped }
        if clamped > 0 {
            lastNonZeroVolume[source] = clamped
        }
        recomputeActiveState()

        volumeTask?.cancel()
        let script = Self.makeVolumeAppleScript(source: source, volume: clamped)
        volumeTask = Task {
            try? await Task.sleep(for: .milliseconds(35))
            guard !Task.isCancelled else { return }
            _ = await Self.runAppleScript(script)
        }
    }

    public func toggleMute() {
        let source = activeSource
        if volume > 0 {
            lastNonZeroVolume[source] = volume
            setVolume(0)
        } else {
            let restore = lastNonZeroVolume[source] ?? 70
            setVolume(max(restore, 20))
        }
    }

    public func toggleShuffle() {
        let source = activeSource
        guard Self.isAppRunning(source) else { return }
        let nextValue = !isShuffling
        updateState(for: source) { $0.isShuffling = nextValue }
        recomputeActiveState()

        let script = Self.makeShuffleAppleScript(source: source, enabled: nextValue)
        Task { [weak self] in
            _ = await Self.runAppleScript(script)
            try? await Task.sleep(for: .milliseconds(120))
            await self?.refresh(source: source)
        }
    }

    public func cycleRepeat() {
        let source = activeSource
        guard Self.isAppRunning(source) else { return }
        let nextMode = Self.nextRepeatMode(current: repeatMode, source: source)
        updateState(for: source) { $0.repeatMode = nextMode }
        recomputeActiveState()

        let script = Self.makeRepeatAppleScript(source: source, mode: nextMode)
        Task { [weak self] in
            _ = await Self.runAppleScript(script)
            try? await Task.sleep(for: .milliseconds(120))
            await self?.refresh(source: source)
        }
    }

    public func openActivePlayer() {
        let source = activeSource
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: source.bundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    // MARK: - Pure Testable Helpers

    public nonisolated static func selectActiveSource(
        spotify: SourcePlaybackState,
        appleMusic: SourcePlaybackState,
        preference: PlayerSourcePreference
    ) -> MusicSource {
        switch preference {
        case .spotifyOnly:
            return .spotify
        case .appleMusicOnly:
            return .appleMusic
        case .auto:
            let spotifyPlaying = spotify.track.state == .playing && !spotify.track.title.isEmpty
            let applePlaying = appleMusic.track.state == .playing && !appleMusic.track.title.isEmpty

            if spotifyPlaying && applePlaying {
                return appleMusic.lastUpdated > spotify.lastUpdated ? .appleMusic : .spotify
            }
            if spotifyPlaying { return .spotify }
            if applePlaying { return .appleMusic }

            let spotifyPaused = spotify.track.state == .paused && !spotify.track.title.isEmpty
            let applePaused = appleMusic.track.state == .paused && !appleMusic.track.title.isEmpty

            if spotifyPaused && applePaused {
                return appleMusic.lastUpdated > spotify.lastUpdated ? .appleMusic : .spotify
            }
            if spotifyPaused { return .spotify }
            if applePaused { return .appleMusic }

            if appleMusic.isRunning && !spotify.isRunning {
                return .appleMusic
            }
            return .spotify
        }
    }

    public nonisolated static func nextRepeatMode(current: RepeatMode, source: MusicSource) -> RepeatMode {
        switch source {
        case .spotify:
            return current.isActive ? .off : .all
        case .appleMusic:
            switch current {
            case .off:
                return .all
            case .all:
                return .one
            case .one:
                return .off
            }
        }
    }

    public nonisolated static func makeSeekAppleScript(source: MusicSource, seconds: Double) -> String {
        let safeSeconds = (seconds.isFinite && seconds > 0) ? seconds : 0
        let formatted = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), safeSeconds)
        return "tell application \"\(source.appleScriptAppName)\" to set player position to \(formatted)"
    }

    public nonisolated static func makeVolumeAppleScript(source: MusicSource, volume: Double) -> String {
        let intVol = Int(SpotifyController.clampVolume(volume))
        return "tell application \"\(source.appleScriptAppName)\" to set sound volume to \(intVol)"
    }

    public nonisolated static func makeShuffleAppleScript(source: MusicSource, enabled: Bool) -> String {
        let value = enabled ? "true" : "false"
        switch source {
        case .spotify:
            return "tell application \"Spotify\" to set shuffling to \(value)"
        case .appleMusic:
            return "tell application \"Music\" to set shuffle enabled to \(value)"
        }
    }

    public nonisolated static func makeRepeatAppleScript(source: MusicSource, mode: RepeatMode) -> String {
        switch source {
        case .spotify:
            return "tell application \"Spotify\" to set repeating to \(mode.isActive ? "true" : "false")"
        case .appleMusic:
            return "tell application \"Music\" to set song repeat to \(mode.rawValue)"
        }
    }

    // MARK: - Private Implementation

    private func refreshRunningAllowedSources() {
        if sourcePreference.allows(.spotify), Self.isAppRunning(.spotify) {
            Task { await refresh(source: .spotify) }
        }
        if sourcePreference.allows(.appleMusic), Self.isAppRunning(.appleMusic) {
            Task { await refresh(source: .appleMusic) }
        }
    }

    private func refreshSpotify() async {
        spotifyState.isRunning = true

        let script = """
        set sep to ASCII character 31
        tell application "Spotify"
            set pState to (player state as string)
            set pVol to sound volume
            set pShuf to shuffling
            set pRep to repeating
            if pState is "stopped" then
                return "stopped" & sep & "" & sep & "" & sep & "" & sep & "" & sep & "" & sep & "0" & sep & "0" & sep & pVol & sep & pShuf & sep & pRep
            end if
            set tID to id of current track
            set tName to name of current track
            set tArtist to artist of current track
            set tAlbum to album of current track
            set tArtwork to artwork url of current track
            set tDuration to duration of current track
            set tPosition to player position
            return pState & sep & tID & sep & tName & sep & tArtist & sep & tAlbum & sep & tArtwork & sep & tDuration & sep & tPosition & sep & pVol & sep & pShuf & sep & pRep
        end tell
        """

        guard let output = await Self.runAppleScript(script),
              let snapshot = SpotifyParser.parseAppleScriptSnapshot(output) else {
            return
        }

        let previousArtworkURL = spotifyState.track.artworkURL
        let previousTrackID = spotifyState.track.id
        let stateChanged = snapshot.track.state != spotifyState.track.state || snapshot.track.id != previousTrackID

        spotifyState.track = snapshot.track
        if let vol = snapshot.volume {
            spotifyState.volume = vol
            if vol > 0 { lastNonZeroVolume[.spotify] = vol }
        }
        if let shuf = snapshot.isShuffling {
            spotifyState.isShuffling = shuf
        }
        if let rep = snapshot.repeatMode {
            spotifyState.repeatMode = rep
        }
        if stateChanged || spotifyState.lastUpdated == .distantPast {
            spotifyState.lastUpdated = Date()
        }

        recomputeActiveState()

        if snapshot.track.id != previousTrackID || snapshot.track.artworkURL != previousArtworkURL || spotifyArtwork == nil {
            loadSpotifyArtwork(for: snapshot.track.artworkURL)
        }
    }

    private func refreshAppleMusic() async {
        appleMusicState.isRunning = true

        let script = """
        set sep to ASCII character 31
        tell application "Music"
            set pState to (player state as string)
            set pVol to sound volume
            set pShuf to shuffle enabled
            set pRep to (song repeat as string)
            if pState is "stopped" then
                return "stopped" & sep & "" & sep & "" & sep & "" & sep & "" & sep & "0" & sep & "0" & sep & pVol & sep & pShuf & sep & pRep
            end if
            set tID to persistent ID of current track
            set tName to name of current track
            set tArtist to artist of current track
            set tAlbum to album of current track
            set tDuration to duration of current track
            set tPosition to player position
            return pState & sep & tID & sep & tName & sep & tArtist & sep & tAlbum & sep & tDuration & sep & tPosition & sep & pVol & sep & pShuf & sep & pRep
        end tell
        """

        guard let output = await Self.runAppleScript(script),
              let snapshot = AppleMusicParser.parseAppleScriptSnapshot(output) else {
            return
        }

        let previousTrackID = appleMusicState.track.id
        let stateChanged = snapshot.track.state != appleMusicState.track.state || snapshot.track.id != previousTrackID

        appleMusicState.track = snapshot.track
        if let vol = snapshot.volume {
            appleMusicState.volume = vol
            if vol > 0 { lastNonZeroVolume[.appleMusic] = vol }
        }
        if let shuf = snapshot.isShuffling {
            appleMusicState.isShuffling = shuf
        }
        if let rep = snapshot.repeatMode {
            appleMusicState.repeatMode = rep
        }
        if stateChanged || appleMusicState.lastUpdated == .distantPast {
            appleMusicState.lastUpdated = Date()
        }

        recomputeActiveState()

        if snapshot.track.state == .stopped {
            appleMusicArtwork = nil
            recomputeActiveState()
        } else if snapshot.track.id != previousTrackID || appleMusicArtwork == nil {
            loadAppleMusicLocalArtwork(for: snapshot.track.id)
        }
    }

    private func handleSpotifyNotification(payload: SpotifyNotificationPayload) {
        spotifyState.isRunning = true
        let previousID = spotifyState.track.id
        let updated = SpotifyParser.parseNotificationPayload(payload, existingTrack: spotifyState.track)
        spotifyState.track = updated
        spotifyState.lastUpdated = Date()

        if updated.state == .stopped {
            spotifyArtwork = nil
            recomputeActiveState()
            return
        }

        if updated.id != previousID {
            spotifyArtwork = nil
        }
        recomputeActiveState()

        if sourcePreference.allows(.spotify), (updated.id != previousID || updated.artworkURL == nil) {
            Task { await refresh(source: .spotify) }
        }
    }

    private func handleAppleMusicNotification(payload: AppleMusicNotificationPayload) {
        appleMusicState.isRunning = true
        let previousID = appleMusicState.track.id
        let updated = AppleMusicParser.parseNotificationPayload(payload, existingTrack: appleMusicState.track)
        appleMusicState.track = updated
        appleMusicState.lastUpdated = Date()

        if updated.state == .stopped {
            appleMusicArtwork = nil
            recomputeActiveState()
            return
        }

        if updated.id != previousID {
            appleMusicArtwork = nil
        }
        recomputeActiveState()

        if sourcePreference.allows(.appleMusic), updated.id != previousID {
            Task { await refresh(source: .appleMusic) }
        }
    }

    private func handleAppTerminated(_ source: MusicSource) {
        switch source {
        case .spotify:
            spotifyState = SourcePlaybackState(isRunning: false)
            spotifyArtwork = nil
            spotifyArtworkTask?.cancel()
        case .appleMusic:
            appleMusicState = SourcePlaybackState(isRunning: false)
            appleMusicArtwork = nil
            appleMusicArtworkTask?.cancel()
        }
        recomputeActiveState()
    }

    private func updateState(for source: MusicSource, _ mutate: (inout SourcePlaybackState) -> Void) {
        switch source {
        case .spotify:
            mutate(&spotifyState)
        case .appleMusic:
            mutate(&appleMusicState)
        }
    }

    private func recomputeActiveState() {
        let selected = Self.selectActiveSource(
            spotify: spotifyState,
            appleMusic: appleMusicState,
            preference: sourcePreference
        )
        activeSource = selected

        let state = (selected == .spotify) ? spotifyState : appleMusicState
        let selectedArtwork = (selected == .spotify) ? spotifyArtwork : appleMusicArtwork

        track = state.track
        volume = state.volume
        isShuffling = state.isShuffling
        repeatMode = state.repeatMode
        artwork = selectedArtwork
        updateProgressTimer()
    }

    private func updateProgressTimer() {
        progressTask?.cancel()
        progressTask = nil

        guard isPopoverOpen, track.state == .playing, track.durationSeconds > 0 else {
            return
        }

        progressTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { break }
                guard self.isPopoverOpen, self.track.state == .playing else { break }
                let nextPos = min(self.track.positionSeconds + 1, self.track.durationSeconds)
                self.updateState(for: self.activeSource) { $0.track.positionSeconds = nextPos }
                self.track.positionSeconds = nextPos
            }
        }
    }

    private func loadSpotifyArtwork(for url: URL?) {
        spotifyArtworkTask?.cancel()
        guard let url else {
            spotifyArtwork = nil
            if activeSource == .spotify { artwork = nil }
            return
        }

        if let cached = spotifyArtworkCache.object(forKey: url as NSURL) {
            spotifyArtwork = cached
            if activeSource == .spotify { artwork = cached }
            return
        }

        spotifyArtworkTask = Task { [weak self] in
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                guard !Task.isCancelled, let image = NSImage(data: data) else { return }
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.spotifyArtworkCache.setObject(image, forKey: url as NSURL)
                    if self.spotifyState.track.artworkURL == url {
                        self.spotifyArtwork = image
                        if self.activeSource == .spotify {
                            self.artwork = image
                        }
                    }
                }
            } catch {
                // Keep placeholder artwork if offline or cancelled.
            }
        }
    }

    /// Reads local embedded artwork directly from Music.app via NSAppleScript (strictly local, zero network calls).
    private func loadAppleMusicLocalArtwork(for trackID: String) {
        appleMusicArtworkTask?.cancel()
        guard !trackID.isEmpty else {
            appleMusicArtwork = nil
            if activeSource == .appleMusic { artwork = nil }
            return
        }

        let cacheKey = trackID as NSString
        if let cached = appleMusicArtworkCache.object(forKey: cacheKey) {
            appleMusicArtwork = cached
            if activeSource == .appleMusic { artwork = cached }
            return
        }

        appleMusicArtworkTask = Task { [weak self] in
            let data = await Self.fetchAppleMusicArtworkData()
            guard !Task.isCancelled else { return }
            let image = data.flatMap { NSImage(data: $0) }
            await MainActor.run { [weak self] in
                guard let self else { return }
                if let image {
                    self.appleMusicArtworkCache.setObject(image, forKey: cacheKey)
                }
                if self.appleMusicState.track.id == trackID {
                    self.appleMusicArtwork = image
                    if self.activeSource == .appleMusic {
                        self.artwork = image
                    }
                }
            }
        }
    }

    private static func isAppRunning(_ source: MusicSource) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: source.bundleID).isEmpty
    }

    nonisolated private static func fetchAppleMusicArtworkData() async -> Data? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let source = """
                tell application "Music"
                    if (count of artworks of current track) > 0 then
                        return raw data of artwork 1 of current track
                    end if
                end tell
                """
                guard let script = NSAppleScript(source: source) else {
                    continuation.resume(returning: nil)
                    return
                }
                var error: NSDictionary?
                let descriptor = script.executeAndReturnError(&error)
                guard error == nil else {
                    continuation.resume(returning: nil)
                    return
                }
                let data = descriptor.data
                continuation.resume(returning: data.isEmpty ? nil : data)
            }
        }
    }

    nonisolated private static func runAppleScript(_ source: String) async -> String? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                process.arguments = ["-e", source]

                let stdout = Pipe()
                let stderr = Pipe()
                process.standardOutput = stdout
                process.standardError = stderr

                do {
                    try process.run()
                    process.waitUntilExit()
                    guard process.terminationStatus == 0 else {
                        continuation.resume(returning: nil)
                        return
                    }
                    let data = stdout.fileHandleForReading.readDataToEndOfFile()
                    let text = String(data: data, encoding: .utf8)
                    continuation.resume(returning: text)
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}
