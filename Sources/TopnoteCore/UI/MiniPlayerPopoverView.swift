import AppKit
import Observation
import SwiftUI

@MainActor
@Observable
public final class PopoverUIState {
    public var showPreferences: Bool = false
    public var isScrubbing: Bool = false
    public var scrubFraction: Double = 0
    public var isHoveringProgress: Bool = false
    public var isDraggingVolume: Bool = false
    public var volumeDragFraction: Double = 1
    public var isHoveringVolume: Bool = false
    public init() {}
}

public struct MiniPlayerPopoverView: View {
    @Bindable var player: MusicPlayerController
    @Bindable var preferences: PreferencesStore
    @Bindable var uiState: PopoverUIState
    let onQuit: () -> Void

    public init(
        player: MusicPlayerController,
        preferences: PreferencesStore,
        uiState: PopoverUIState = PopoverUIState(),
        onQuit: @escaping () -> Void
    ) {
        self.player = player
        self.preferences = preferences
        self.uiState = uiState
        self.onQuit = onQuit
    }

    public var body: some View {
        ZStack {
            ambientBackgroundView

            VStack(alignment: .leading, spacing: 12) {
                if !player.track.title.isEmpty {
                    nowPlayingSection
                } else {
                    emptyStateSection
                }

                Divider()

                footerRow

                if uiState.showPreferences {
                    Divider()
                    preferencesSection
                }
            }
            .padding(14)
        }
        .frame(width: 296)
        .clipped()
    }

    @ViewBuilder
    private var ambientBackgroundView: some View {
        if let image = player.artwork {
            GeometryReader { geo in
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: geo.size.width * 1.4, height: geo.size.height * 1.4)
                    .position(x: geo.size.width / 2, y: geo.size.height * 0.35)
                    .blur(radius: 36, opaque: false)
                    .saturation(1.35)
                    .opacity(0.18)
                    .mask(
                        LinearGradient(
                            colors: [.black, .black.opacity(0.55), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
            .allowsHitTesting(false)
            .animation(.easeInOut(duration: 0.45), value: player.track.id)
        }
    }

    private var nowPlayingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                artworkView

                VStack(alignment: .leading, spacing: 3) {
                    Text(player.track.title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    if !player.track.artist.isEmpty {
                        Text(player.track.artist)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    if !player.track.album.isEmpty {
                        Text(player.track.album)
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }

            if player.track.durationSeconds > 0 {
                progressSection
            }

            controlsRow

            volumeRow
        }
    }

    private var artworkView: some View {
        Group {
            if let image = player.artwork {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    LinearGradient(
                        colors: [Color.green.opacity(0.35), Color.teal.opacity(0.25)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "music.note")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 56, height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5)
        )
    }

    private var displayedProgress: Double {
        uiState.isScrubbing ? uiState.scrubFraction : player.track.progress
    }

    private var displayedPositionSeconds: Double {
        if uiState.isScrubbing {
            return uiState.scrubFraction * player.track.durationSeconds
        }
        return player.track.positionSeconds
    }

    private var progressSection: some View {
        let isActive = uiState.isHoveringProgress || uiState.isScrubbing
        let barHeight: CGFloat = isActive ? 6 : 4
        let thumbSize: CGFloat = 10

        return VStack(spacing: 2) {
            GeometryReader { geo in
                let width = max(geo.size.width, 1)
                let filledWidth = width * displayedProgress
                let thumbX = min(max(filledWidth, thumbSize / 2), max(width - thumbSize / 2, thumbSize / 2))

                ZStack(alignment: .leading) {
                    Color.clear

                    Capsule()
                        .fill(Color.primary.opacity(0.14))
                        .frame(height: barHeight)

                    Capsule()
                        .fill(Color.primary.opacity(isActive ? 0.9 : 0.75))
                        .frame(width: max(0, filledWidth), height: barHeight)

                    if isActive {
                        Circle()
                            .fill(Color.primary)
                            .frame(width: thumbSize, height: thumbSize)
                            .shadow(color: .black.opacity(0.25), radius: 1.5, y: 0.5)
                            .position(x: thumbX, y: geo.size.height / 2)
                    }
                }
                .contentShape(Rectangle())
                .animation(.easeOut(duration: 0.12), value: isActive)
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .local)
                        .onChanged { value in
                            uiState.isScrubbing = true
                            uiState.scrubFraction = min(max(value.location.x / width, 0), 1)
                        }
                        .onEnded { value in
                            let finalFraction = min(max(value.location.x / width, 0), 1)
                            uiState.scrubFraction = finalFraction
                            let targetSeconds = finalFraction * player.track.durationSeconds
                            player.seek(to: targetSeconds)
                            uiState.isScrubbing = false
                        }
                )
            }
            .frame(height: 14)
            .onHover { hovering in
                uiState.isHoveringProgress = hovering
                if hovering {
                    NSCursor.pointingHand.set()
                } else {
                    NSCursor.arrow.set()
                }
            }
            .onDisappear {
                if uiState.isHoveringProgress {
                    uiState.isHoveringProgress = false
                    NSCursor.arrow.set()
                }
                uiState.isScrubbing = false
            }

            HStack {
                Text(TrackInfo.formatTime(displayedPositionSeconds))
                Spacer()
                Text(TrackInfo.formatTime(player.track.durationSeconds))
            }
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(.secondary)
        }
    }

    private var controlsRow: some View {
        HStack(spacing: 14) {
            Button {
                player.toggleShuffle()
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: "shuffle")
                        .font(.system(size: 12, weight: player.isShuffling ? .semibold : .regular))
                        .foregroundStyle(player.isShuffling ? Color.accentColor : .secondary)
                    Circle()
                        .fill(player.isShuffling ? Color.accentColor : Color.clear)
                        .frame(width: 3, height: 3)
                }
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(player.isShuffling ? "Shuffle: On" : "Shuffle: Off")

            Spacer(minLength: 0)

            Button {
                player.previousTrack()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 15))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .help("Previous Track")

            Button {
                player.togglePlayPause()
            } label: {
                Image(systemName: player.track.state == .playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 34, height: 34)
                    .background(Color.primary.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
            .help(player.track.state == .playing ? "Pause" : "Play")

            Button {
                player.nextTrack()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 15))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .help("Next Track")

            Spacer(minLength: 0)

            Button {
                player.cycleRepeat()
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: player.repeatMode.symbolName)
                        .font(.system(size: 12, weight: player.repeatMode.isActive ? .semibold : .regular))
                        .foregroundStyle(player.repeatMode.isActive ? Color.accentColor : .secondary)
                    Circle()
                        .fill(player.repeatMode.isActive ? Color.accentColor : Color.clear)
                        .frame(width: 3, height: 3)
                }
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(player.repeatMode.helpText)
        }
    }

    private var displayedVolumeFraction: Double {
        if uiState.isDraggingVolume {
            return uiState.volumeDragFraction
        }
        return min(max(player.volume / 100.0, 0), 1)
    }

    private var volumeSymbolName: String {
        let vol = displayedVolumeFraction
        if vol <= 0.001 {
            return "speaker.slash.fill"
        } else if vol < 0.34 {
            return "speaker.wave.1.fill"
        } else if vol < 0.67 {
            return "speaker.wave.2.fill"
        } else {
            return "speaker.wave.3.fill"
        }
    }

    private var volumeRow: some View {
        let isActive = uiState.isHoveringVolume || uiState.isDraggingVolume
        let barHeight: CGFloat = isActive ? 5 : 3.5
        let thumbSize: CGFloat = 9

        return HStack(spacing: 8) {
            Button {
                player.toggleMute()
            } label: {
                Image(systemName: volumeSymbolName)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(displayedVolumeFraction <= 0.001 ? "Unmute" : "Mute")

            GeometryReader { geo in
                let width = max(geo.size.width, 1)
                let filledWidth = width * displayedVolumeFraction
                let thumbX = min(max(filledWidth, thumbSize / 2), max(width - thumbSize / 2, thumbSize / 2))

                ZStack(alignment: .leading) {
                    Color.clear

                    Capsule()
                        .fill(Color.primary.opacity(0.14))
                        .frame(height: barHeight)

                    Capsule()
                        .fill(Color.primary.opacity(isActive ? 0.85 : 0.65))
                        .frame(width: max(0, filledWidth), height: barHeight)

                    if isActive {
                        Circle()
                            .fill(Color.primary)
                            .frame(width: thumbSize, height: thumbSize)
                            .shadow(color: .black.opacity(0.25), radius: 1.5, y: 0.5)
                            .position(x: thumbX, y: geo.size.height / 2)
                    }
                }
                .contentShape(Rectangle())
                .animation(.easeOut(duration: 0.12), value: isActive)
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .local)
                        .onChanged { value in
                            let fraction = min(max(value.location.x / width, 0), 1)
                            uiState.isDraggingVolume = true
                            uiState.volumeDragFraction = fraction
                            player.setVolume(fraction * 100.0)
                        }
                        .onEnded { value in
                            let fraction = min(max(value.location.x / width, 0), 1)
                            uiState.volumeDragFraction = fraction
                            player.setVolume(fraction * 100.0)
                            uiState.isDraggingVolume = false
                        }
                )
            }
            .frame(height: 14)
            .onHover { hovering in
                uiState.isHoveringVolume = hovering
                if hovering {
                    NSCursor.pointingHand.set()
                } else {
                    NSCursor.arrow.set()
                }
            }
            .onDisappear {
                if uiState.isHoveringVolume {
                    uiState.isHoveringVolume = false
                    NSCursor.arrow.set()
                }
                uiState.isDraggingVolume = false
            }

            Text("\(Int((displayedVolumeFraction * 100).rounded()))%")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 28, alignment: .trailing)
        }
    }

    private var emptyStateSubtitle: String {
        switch preferences.playerSource {
        case .auto:
            return "Start playing a track in Spotify or Apple Music to show it in your menu bar."
        case .spotifyOnly:
            return "Start playing a track in Spotify to show it in your menu bar."
        case .appleMusicOnly:
            return "Start playing a track in Apple Music to show it in your menu bar."
        }
    }

    private var emptyStateSection: some View {
        HStack(spacing: 10) {
            Image(systemName: "music.note.list")
                .font(.system(size: 18))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Nothing Playing")
                    .font(.system(size: 13, weight: .semibold))
                Text(emptyStateSubtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var footerRow: some View {
        HStack(spacing: 10) {
            Button {
                player.openActivePlayer()
            } label: {
                Label(player.activeSource.displayName, systemImage: "arrow.up.forward.app")
                    .font(.system(size: 11.5))
            }
            .buttonStyle(.borderless)

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    uiState.showPreferences.toggle()
                }
            } label: {
                Label("Settings", systemImage: uiState.showPreferences ? "gearshape.fill" : "gearshape")
                    .font(.system(size: 11.5))
            }
            .buttonStyle(.borderless)

            Button(role: .destructive) {
                onQuit()
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 11.5))
            }
            .buttonStyle(.borderless)
            .help("Quit Topnote")
        }
    }

    private var preferencesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Player")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("", selection: $preferences.playerSource) {
                    ForEach(PlayerSourcePreference.allCases) { source in
                        Text(source.label).tag(source)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
            }

            HStack {
                Text("Format")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("", selection: $preferences.displayFormat) {
                    ForEach(DisplayFormat.allCases) { format in
                        Text(format.label).tag(format)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Max Width")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(preferences.maxWidth)) pt")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: $preferences.maxWidth,
                    in: PreferencesStore.minWidth...PreferencesStore.maxWidthLimit,
                    step: 10
                )
                .controlSize(.small)
            }

            Toggle("Scroll long titles (marquee)", isOn: $preferences.enableMarquee)
                .font(.system(size: 11.5))
                .toggleStyle(.switch)
                .controlSize(.small)

            Toggle("Show when paused", isOn: $preferences.showWhenPaused)
                .font(.system(size: 11.5))
                .toggleStyle(.switch)
                .controlSize(.small)

            Toggle("Show equalizer in menu bar", isOn: $preferences.showEqualizer)
                .font(.system(size: 11.5))
                .toggleStyle(.switch)
                .controlSize(.small)

            Toggle(
                "Launch at Login",
                isOn: Binding(
                    get: { preferences.launchAtLogin },
                    set: { preferences.setLaunchAtLogin($0) }
                )
            )
            .font(.system(size: 11.5))
            .toggleStyle(.switch)
            .controlSize(.small)

            if let error = preferences.launchAtLoginError {
                Text(error)
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 2)
    }
}
