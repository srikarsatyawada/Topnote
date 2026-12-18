import AppKit
import Foundation
import Observation

@MainActor
@Observable
public final class SpotifyController {
    public nonisolated static let spotifyBundleID = "com.spotify.client"
    private static let playbackNotificationName = Notification.Name("com.spotify.client.PlaybackStateChanged")

    public private(set) var track: TrackInfo = .empty
    public private(set) var artwork: NSImage?
    public private(set) var isSpotifyRunning: Bool = false
    public private(set) var volume: Double = 100
    public private(set) var isShuffling: Bool = false
    public private(set) var repeatMode: RepeatMode = .off
    public var isPopoverOpen: Bool = false {
        didSet {
            updateProgressTimer()
            if isPopoverOpen && isSpotifyRunning {
                Task { await refreshFromSpotify() }
            }
        }
    }

    private let artworkCache = NSCache<NSURL, NSImage>()
    private var artworkTask: Task<Void, Never>?
    private var progressTask: Task<Void, Never>?
    private var seekTask: Task<Void, Never>?
    private var volumeTask: Task<Void, Never>?
    private var lastNonZeroVolume: Double = 70
    private var distributedObserver: NSObjectProtocol?
    private var terminateObserver: NSObjectProtocol?
    private var launchObserver: NSObjectProtocol?

    public var shouldShowInMenuBar: Bool {
        track.shouldShowInMenuBar
    }

    public func shouldShowInMenuBar(showWhenPaused: Bool) -> Bool {
        track.shouldShowInMenuBar(showWhenPaused: showWhenPaused)
    }

    public init() {
        artworkCache.countLimit = 40
    }

    public func start() {
        isSpotifyRunning = Self.checkSpotifyRunning()

        distributedObserver = DistributedNotificationCenter.default().addObserver(
            forName: Self.playbackNotificationName,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let payload = SpotifyNotificationPayload(userInfo: notification.userInfo ?? [:])
            Task { @MainActor [weak self] in
                self?.handlePlaybackNotification(payload: payload)
            }
        }

        let workspaceCenter = NSWorkspace.shared.notificationCenter
        terminateObserver = workspaceCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard app?.bundleIdentifier == Self.spotifyBundleID else { return }
            Task { @MainActor [weak self] in
                self?.handleSpotifyTerminated()
            }
        }

        launchObserver = workspaceCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard app?.bundleIdentifier == Self.spotifyBundleID else { return }
            Task { @MainActor [weak self] in
                self?.isSpotifyRunning = true
                await self?.refreshFromSpotify()
            }
        }

        if isSpotifyRunning {
            Task { await refreshFromSpotify() }
        }
    }

    public func stop() {
        if let distributedObserver {
            DistributedNotificationCenter.default().removeObserver(distributedObserver)
            self.distributedObserver = nil
        }
        if let terminateObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(terminateObserver)
            self.terminateObserver = nil
        }
        if let launchObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(launchObserver)
            self.launchObserver = nil
        }
        artworkTask?.cancel()
        progressTask?.cancel()
        seekTask?.cancel()
        volumeTask?.cancel()
    }

    public func refreshFromSpotify() async {
        guard Self.checkSpotifyRunning() else {
            handleSpotifyTerminated()
            return
        }
        isSpotifyRunning = true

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

        let previousArtworkURL = track.artworkURL
        let previousTrackID = track.id
        track = snapshot.track
        if let vol = snapshot.volume {
            volume = vol
            if vol > 0 {
                lastNonZeroVolume = vol
            }
        }
        if let shuf = snapshot.isShuffling {
            isShuffling = shuf
        }
        if let rep = snapshot.repeatMode {
            repeatMode = rep
        }
        updateProgressTimer()

        if snapshot.track.id != previousTrackID || snapshot.track.artworkURL != previousArtworkURL || artwork == nil {
            loadArtwork(for: snapshot.track.artworkURL)
        }
    }

    public func togglePlayPause() {
        guard Self.checkSpotifyRunning() else { return }
        Task {
            _ = await Self.runAppleScript("tell application \"Spotify\" to playpause")
            try? await Task.sleep(for: .milliseconds(120))
            await refreshFromSpotify()
        }
    }

    public func nextTrack() {
        guard Self.checkSpotifyRunning() else { return }
        Task {
            _ = await Self.runAppleScript("tell application \"Spotify\" to next track")
            try? await Task.sleep(for: .milliseconds(150))
            await refreshFromSpotify()
        }
    }

    public func previousTrack() {
        guard Self.checkSpotifyRunning() else { return }
        Task {
            _ = await Self.runAppleScript("tell application \"Spotify\" to previous track")
            try? await Task.sleep(for: .milliseconds(150))
            await refreshFromSpotify()
        }
    }

    public func seek(to seconds: Double) {
        guard Self.checkSpotifyRunning(), track.durationSeconds > 0 else { return }
        let clamped = Self.clampSeekPosition(seconds, duration: track.durationSeconds)
        track.positionSeconds = clamped
        updateProgressTimer()

        seekTask?.cancel()
        let script = Self.makeSeekAppleScript(seconds: clamped)
        seekTask = Task { [weak self] in
            _ = await Self.runAppleScript(script)
            guard !Task.isCancelled else { return }
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            await self?.refreshFromSpotify()
        }
    }

    public nonisolated static func clampSeekPosition(_ seconds: Double, duration: Double) -> Double {
        guard seconds.isFinite, duration.isFinite, duration > 0 else { return 0 }
        return min(max(seconds, 0), duration)
    }

    public nonisolated static func makeSeekAppleScript(seconds: Double) -> String {
        let safeSeconds = (seconds.isFinite && seconds > 0) ? seconds : 0
        let formatted = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), safeSeconds)
        return "tell application \"Spotify\" to set player position to \(formatted)"
    }

    public func setVolume(_ newVolume: Double) {
        guard Self.checkSpotifyRunning() else { return }
        let clamped = Self.clampVolume(newVolume)
        volume = clamped
        if clamped > 0 {
            lastNonZeroVolume = clamped
        }

        volumeTask?.cancel()
        let script = Self.makeVolumeAppleScript(volume: clamped)
        volumeTask = Task {
            try? await Task.sleep(for: .milliseconds(35))
            guard !Task.isCancelled else { return }
            _ = await Self.runAppleScript(script)
        }
    }

    public func toggleMute() {
        if volume > 0 {
            lastNonZeroVolume = volume
            setVolume(0)
        } else {
            setVolume(max(lastNonZeroVolume, 20))
        }
    }

    public func toggleShuffle() {
        guard Self.checkSpotifyRunning() else { return }
        let nextValue = !isShuffling
        isShuffling = nextValue
        let script = Self.makeShuffleAppleScript(enabled: nextValue)
        Task { [weak self] in
            _ = await Self.runAppleScript(script)
            try? await Task.sleep(for: .milliseconds(120))
            await self?.refreshFromSpotify()
        }
    }

    public func cycleRepeat() {
        guard Self.checkSpotifyRunning() else { return }
        let nextEnabled = !repeatMode.isActive
        repeatMode = nextEnabled ? .all : .off
        let script = Self.makeRepeatAppleScript(enabled: nextEnabled)
        Task { [weak self] in
            _ = await Self.runAppleScript(script)
            try? await Task.sleep(for: .milliseconds(120))
            await self?.refreshFromSpotify()
        }
    }

    public nonisolated static func clampVolume(_ volume: Double) -> Double {
        guard volume.isFinite else { return 0 }
        return min(max(volume.rounded(), 0), 100)
    }

    public nonisolated static func makeVolumeAppleScript(volume: Double) -> String {
        let intVol = Int(clampVolume(volume))
        return "tell application \"Spotify\" to set sound volume to \(intVol)"
    }

    public nonisolated static func makeShuffleAppleScript(enabled: Bool) -> String {
        "tell application \"Spotify\" to set shuffling to \(enabled ? "true" : "false")"
    }

    public nonisolated static func makeRepeatAppleScript(enabled: Bool) -> String {
        "tell application \"Spotify\" to set repeating to \(enabled ? "true" : "false")"
    }

    public func openSpotify() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.spotifyBundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    private func handlePlaybackNotification(payload: SpotifyNotificationPayload) {
        isSpotifyRunning = true
        let previousID = track.id
        let updated = SpotifyParser.parseNotificationPayload(payload, existingTrack: track)
        track = updated
        updateProgressTimer()

        if updated.state == .stopped {
            artwork = nil
            return
        }

        if updated.id != previousID || updated.artworkURL == nil {
            if updated.id != previousID {
                artwork = nil
            }
            Task { await refreshFromSpotify() }
        }
    }

    private func handleSpotifyTerminated() {
        isSpotifyRunning = false
        track = .empty
        artwork = nil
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
                self.track.positionSeconds = nextPos
            }
        }
    }

    private func loadArtwork(for url: URL?) {
        artworkTask?.cancel()
        guard let url else {
            artwork = nil
            return
        }

        if let cached = artworkCache.object(forKey: url as NSURL) {
            artwork = cached
            return
        }

        artworkTask = Task { [weak self] in
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                guard !Task.isCancelled, let image = NSImage(data: data) else { return }
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.artworkCache.setObject(image, forKey: url as NSURL)
                    if self.track.artworkURL == url {
                        self.artwork = image
                    }
                }
            } catch {
                // Keep placeholder artwork if offline or request cancelled.
            }
        }
    }

    private static func checkSpotifyRunning() -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: spotifyBundleID).isEmpty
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
