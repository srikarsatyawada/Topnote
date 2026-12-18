import AppKit
import Observation
import SwiftUI

@MainActor
@Observable
public final class PopoverUIState {
    public var showPreferences: Bool = false
    public init() {}
}

public struct MiniPlayerPopoverView: View {
    @Bindable var spotify: SpotifyController
    @Bindable var preferences: PreferencesStore
    @Bindable var uiState: PopoverUIState
    let onQuit: () -> Void

    public init(
        spotify: SpotifyController,
        preferences: PreferencesStore,
        uiState: PopoverUIState = PopoverUIState(),
        onQuit: @escaping () -> Void
    ) {
        self.spotify = spotify
        self.preferences = preferences
        self.uiState = uiState
        self.onQuit = onQuit
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !spotify.track.title.isEmpty {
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
        .frame(width: 296)
    }

    private var nowPlayingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                artworkView

                VStack(alignment: .leading, spacing: 3) {
                    Text(spotify.track.title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    if !spotify.track.artist.isEmpty {
                        Text(spotify.track.artist)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    if !spotify.track.album.isEmpty {
                        Text(spotify.track.album)
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }

            if spotify.track.durationSeconds > 0 {
                progressSection
            }

            controlsRow
        }
    }

    private var artworkView: some View {
        Group {
            if let image = spotify.artwork {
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

    private var progressSection: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.12))
                    Capsule()
                        .fill(Color.primary.opacity(0.75))
                        .frame(width: max(0, geo.size.width * spotify.track.progress))
                }
            }
            .frame(height: 4)

            HStack {
                Text(TrackInfo.formatTime(spotify.track.positionSeconds))
                Spacer()
                Text(TrackInfo.formatTime(spotify.track.durationSeconds))
            }
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(.secondary)
        }
    }

    private var controlsRow: some View {
        HStack(spacing: 18) {
            Spacer()

            Button {
                spotify.previousTrack()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 15))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .help("Previous Track")

            Button {
                spotify.togglePlayPause()
            } label: {
                Image(systemName: spotify.track.state == .playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 34, height: 34)
                    .background(Color.primary.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
            .help(spotify.track.state == .playing ? "Pause" : "Play")

            Button {
                spotify.nextTrack()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 15))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .help("Next Track")

            Spacer()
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
                Text("Start playing a track in Spotify to show it in your menu bar.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var footerRow: some View {
        HStack(spacing: 10) {
            Button {
                spotify.openSpotify()
            } label: {
                Label("Spotify", systemImage: "arrow.up.forward.app")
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
