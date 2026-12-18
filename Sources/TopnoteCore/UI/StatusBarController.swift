import AppKit
import Observation
import SwiftUI

@MainActor
public final class StatusBarController: NSObject, NSPopoverDelegate {
    private let spotify: SpotifyController
    private let preferences: PreferencesStore
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private var marqueeView: MenuBarMarqueeView?
    private var currentLabelConfig: MenuBarLabelConfig?
    private var globalClickMonitor: Any?
    private var temporarilyVisible: Bool = false

    public init(spotify: SpotifyController, preferences: PreferencesStore) {
        self.spotify = spotify
        self.preferences = preferences
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()

        super.init()

        configureStatusItem()
        configurePopover()
        updateStatusBar()
        observeState()
    }

    public func revealPopoverTemporarily() {
        temporarilyVisible = true
        updateStatusBar()
        showPopover()
    }

    public func shutdown() {
        removeGlobalClickMonitor()
        popover.close()
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    private func configureStatusItem() {
        statusItem.autosaveName = "TopnoteStatusItem"
        statusItem.isVisible = false

        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(handleStatusBarClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.title = ""

        let marqueeView = MenuBarMarqueeView(frame: button.bounds)
        marqueeView.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(marqueeView)

        NSLayoutConstraint.activate([
            marqueeView.leadingAnchor.constraint(equalTo: button.leadingAnchor),
            marqueeView.trailingAnchor.constraint(equalTo: button.trailingAnchor),
            marqueeView.topAnchor.constraint(equalTo: button.topAnchor),
            marqueeView.bottomAnchor.constraint(equalTo: button.bottomAnchor)
        ])

        self.marqueeView = marqueeView
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        let contentView = MiniPlayerPopoverView(
            spotify: spotify,
            preferences: preferences,
            onQuit: { NSApp.terminate(nil) }
        )
        popover.contentViewController = NSHostingController(rootView: contentView)
    }

    private func observeState() {
        withObservationTracking {
            _ = spotify.track
            _ = spotify.isPopoverOpen
            _ = preferences.maxWidth
            _ = preferences.displayFormat
            _ = preferences.enableMarquee
            _ = preferences.showWhenPaused
            _ = preferences.showEqualizer
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.updateStatusBar()
                self.observeState()
            }
        }
    }

    private func updateStatusBar() {
        let shouldShow = spotify.shouldShowInMenuBar(showWhenPaused: preferences.showWhenPaused)
            || popover.isShown
            || temporarilyVisible
        statusItem.isVisible = shouldShow

        guard shouldShow else { return }

        let formattedText = spotify.track.formattedMenuBarText(format: preferences.displayFormat)
        let hasTrack = !formattedText.isEmpty
        let displayText = hasTrack ? formattedText : "Topnote"
        let showEq = preferences.showEqualizer && hasTrack
        let isPlaying = spotify.track.state == .playing
        let isDimmed = hasTrack && spotify.track.state == .paused
        let maxW = CGFloat(preferences.maxWidth)
        let textWidth = MenuBarTextMetrics.measuredWidth(for: displayText)
        let accessoryWidth = showEq ? MenuBarTextMetrics.equalizerSlotWidth : 0
        let intrinsicWidth = textWidth + MenuBarTextMetrics.horizontalPadding + accessoryWidth
        let clampedWidth = min(max(intrinsicWidth, 40), maxW)

        let newConfig = MenuBarLabelConfig(
            text: displayText,
            measuredTextWidth: textWidth,
            maxWidth: clampedWidth,
            enableMarquee: preferences.enableMarquee,
            showEqualizer: showEq,
            isPlaying: isPlaying,
            isDimmed: isDimmed
        )

        guard newConfig != currentLabelConfig else { return }
        currentLabelConfig = newConfig
        statusItem.length = clampedWidth
        marqueeView?.configure(newConfig)
    }

    @objc private func handleStatusBarClick(_ sender: AnyObject?) {
        if let event = NSApp.currentEvent,
           event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            spotify.togglePlayPause()
            return
        }

        if popover.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        spotify.isPopoverOpen = true
        installGlobalClickMonitor()
    }

    private func closePopover() {
        popover.performClose(nil)
    }

    public func popoverDidClose(_ notification: Notification) {
        spotify.isPopoverOpen = false
        temporarilyVisible = false
        removeGlobalClickMonitor()
        updateStatusBar()
    }

    private func installGlobalClickMonitor() {
        removeGlobalClickMonitor()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.popover.isShown else { return }
                self.closePopover()
            }
        }
    }

    private func removeGlobalClickMonitor() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
    }
}
