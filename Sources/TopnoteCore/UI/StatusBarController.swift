import AppKit
import Observation
import SwiftUI

private final class NonInteractiveHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

@MainActor
public final class StatusBarController: NSObject, NSPopoverDelegate {
    private let spotify: SpotifyController
    private let preferences: PreferencesStore
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private var labelHostingView: NonInteractiveHostingView<MenuBarLabelView>?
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

        let hostingView = NonInteractiveHostingView(
            rootView: MenuBarLabelView(
                text: "",
                measuredTextWidth: 0,
                maxWidth: CGFloat(preferences.maxWidth),
                enableMarquee: preferences.enableMarquee
            )
        )
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(hostingView)

        NSLayoutConstraint.activate([
            hostingView.leadingAnchor.constraint(equalTo: button.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: button.trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: button.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: button.bottomAnchor)
        ])

        self.labelHostingView = hostingView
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
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.updateStatusBar()
                self.observeState()
            }
        }
    }

    private func updateStatusBar() {
        let shouldShow = spotify.shouldShowInMenuBar || popover.isShown || temporarilyVisible
        statusItem.isVisible = shouldShow

        guard shouldShow else { return }

        let formattedText = spotify.track.formattedMenuBarText(format: preferences.displayFormat)
        let displayText = formattedText.isEmpty ? "Topnote" : formattedText
        let maxW = CGFloat(preferences.maxWidth)
        let textWidth = MenuBarTextMetrics.measuredWidth(for: displayText)
        let intrinsicWidth = textWidth + MenuBarTextMetrics.horizontalPadding
        let clampedWidth = min(max(intrinsicWidth, 40), maxW)

        statusItem.length = clampedWidth
        labelHostingView?.rootView = MenuBarLabelView(
            text: displayText,
            measuredTextWidth: textWidth,
            maxWidth: clampedWidth,
            enableMarquee: preferences.enableMarquee
        )
    }

    @objc private func handleStatusBarClick(_ sender: AnyObject?) {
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
