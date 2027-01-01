//
//  HatchDroplet.swift
//  Hatch
//

import AppKit
import Combine
import DroppyKit
import SwiftUI

/// The class Droppy's loader instantiates, named in the bundle's
/// `NSPrincipalClass`. Keep it empty: it runs before the host is ready.
@objc(HatchPrincipal)
public final class HatchPrincipal: NSObject, DropletPrincipal {
    public override init() { super.init() }

    @MainActor public func makeDroplet() -> AnyObject { HatchDroplet() }
}

/// Web apps, one move away in the notch.
@MainActor
public final class HatchDroplet: NSObject, ObservableObject, Droplet {
    /// Must equal `DroppyDropletID` in the bundle's Info.plist and `id` in
    /// droplet.json. The loader refuses the bundle if the three disagree.
    public nonisolated static let id: DropletID = "hatch"

    static let surfaceID: ExpandedSurfaceID = "browser"
    static let widgetID: ShelfWidgetID = "hatch"
    private static let shortcutID = "toggle"
    private static let chrome: ExpandedSurfaceHostSuppression = [
        .shelfWidgets, .favoritesBar, .floatingNavLane, .autoCollapse, .swipeGestures
    ]

    let model = HatchModel()
    private var host: DropletHost?
    private var presentation: ExpandedSurfacePresentation?
    private var observers: Set<AnyCancellable> = []
    /// When Droppy last stopped being the app in front.
    private var leftAt = Date.distantPast
    private var linkOpenedAt = Date.distantPast
    private var reopenedAt = Date.distantPast
    private var reopenings = 0

    public func activate(host: DropletHost) throws {
        self.host = host
        model.start(host: host)
        model.onClose = { [weak self] in self?.close() }

        // Droppy re-reads the widget and the surface's size when the droplet
        // itself says something changed.
        model.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &observers)

        // A presentation keeps what it was opened with, so the pin applies by
        // presenting again, once the new setting is in place.
        model.$settings.map(\.staysOpen).removeDuplicates().dropFirst()
            .sink { [weak self] _ in Task { self?.presentAgain() } }
            .store(in: &observers)

        NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)
            .sink { [weak self] _ in self?.leftAt = Date() }
            .store(in: &observers)

        host.shortcuts.register(id: Self.shortcutID, title: "Show or hide Hatch", defaultShortcut: nil) { [weak self] in
            self?.toggle()
        }
        host.log.info("Hatch activated")
    }

    public func deactivate() {
        observers.removeAll()
        close()
        host?.shortcuts.unregister(id: Self.shortcutID)
        model.stop()
        presentation = nil
        host = nil
    }

    public func prepareForRemoval() -> Bool {
        close()
        model.eraseEverything()
        return true
    }

    // MARK: Showing the browser

    func toggle() { if model.isOnScreen { close() } else { open() } }

    /// Shows the browser, on `site` when one is given. `false` when Droppy
    /// would not open the shelf now.
    @discardableResult
    func open(_ site: Site? = nil) -> Bool {
        guard let host else { return false }
        if let site { model.select(site.id) }
        return model.isOnScreen || present(with: host)
    }

    private func presentAgain() {
        guard let host, model.isOnScreen else { return }
        _ = present(with: host)
    }

    private func present(with host: DropletHost) -> Bool {
        guard let presentation = host.notchSurface.presentExpandedSurface(
            ExpandedSurfacePresentationRequest(surfaceID: Self.surfaceID)
        ) else { return false }
        self.presentation = presentation
        model.didShow()
        return true
    }

    @discardableResult
    func open(_ url: URL) -> Bool {
        guard SiteAddress.isWeb(url) else { return false }
        model.visit(url)
        return open()
    }

    func close() {
        guard presentation != nil else { return }
        host?.notchSurface.dismissExpandedSurface(Self.surfaceID)
    }

    func linkArrived() { linkOpenedAt = Date() }

    func openShortcuts() { host?.workspace.openShortcuts() }
}

// MARK: - The notch

extension HatchDroplet: ExpandedSurfaceHosting, ExpandedSurfaceProviding {
    public var expandedSurfaceProvider: (any ExpandedSurfaceProviding)? { self }

    public var expandedSurfaces: [ExpandedSurfaceDescriptor] {
        [
            ExpandedSurfaceDescriptor(
                id: Self.surfaceID,
                title: "Hatch",
                systemImage: "globe",
                // A page is read and typed in for longer than the shelf waits,
                // and a sideways swipe goes back in it. A click outside still
                // closes it, unless the user pinned it.
                suppresses: model.settings.staysOpen ? Self.chrome.union(.outsideClickDismissal) : Self.chrome,
                header: ShelfWidgetHeaderTraits(besideExtent: 190)
            )
        ]
    }

    public func makeExpandedSurfaceView(_ id: ExpandedSurfaceID, context: ExpandedSurfaceContext) -> AnyView {
        guard id == Self.surfaceID else { return AnyView(EmptyView()) }
        return AnyView(
            ExpandedSurfaceBox(context: context) {
                BrowserView(model: model, isPreview: context.isPreview) { [weak self] in self?.close() }
            }
        )
    }

    public func expandedSurfaceSize(_ id: ExpandedSurfaceID, fitting proposal: ExpandedSurfaceSizeProposal) -> CGSize? {
        model.settings.notchSize.size(standard: proposal.standardSize, maximum: proposal.maximumSize)
    }

    public func expandedSurfaceDidDismiss(
        _ id: ExpandedSurfaceID, presentation: ExpandedSurfacePresentation, reason: ExpandedSurfaceDismissalReason
    ) {
        // The browser may have been opened again while this one was closing.
        guard presentation.id == self.presentation?.id else { return }
        self.presentation = nil
        model.didHide()
        if reason == .userCollapsedShelf { reopenIfNobodyClosedIt() }
    }

    /// Droppy closes the shelf on a click outside even for a surface that asks
    /// it not to, and when a link that woke Droppy hands the front back. A
    /// pinned site returns from both, a site opened by a link from the second.
    private func reopenIfNobodyClosedIt() {
        let clickedElsewhere = Self.userJustClicked && !Self.pointerIsOnNotch
        Task { [weak self] in
            guard let self, let host = self.host, !self.model.isOnScreen else { return }
            let now = Date()
            let droppyLeft = now.timeIntervalSince(self.leftAt) < 0.5
            let linkJustOpened = now.timeIntervalSince(self.linkOpenedAt) < 3
            // One click can close the shelf twice while it is still moving.
            let closedAgain = now.timeIntervalSince(self.reopenedAt) < 1 && self.reopenings < 3
            guard self.model.settings.staysOpen
                ? clickedElsewhere || droppyLeft || closedAgain
                : linkJustOpened && droppyLeft
            else { return }
            self.reopenings = closedAgain ? self.reopenings + 1 : 1
            self.reopenedAt = now
            _ = self.present(with: host)
        }
    }

    private static var userJustClicked: Bool {
        [CGEventType.leftMouseDown, .rightMouseDown].contains {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) < 0.5
        }
    }

    /// A click on the notch itself is how the shelf is closed by hand.
    private static var pointerIsOnNotch: Bool {
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) }) else { return false }
        return screen.frame.maxY - pointer.y < 40 && abs(pointer.x - screen.frame.midX) < 200
    }
}

// MARK: - The shelf

extension HatchDroplet: ShelfWidgetCompositionProviding {
    public var widgetDescriptors: [ShelfWidgetDescriptor] {
        [
            ShelfWidgetDescriptor(
                id: Self.widgetID,
                title: "Hatch",
                systemImage: "globe",
                layoutTraits: ShelfWidgetLayoutTraits(
                    single: ShelfWidgetModeSize(width: 420, contentHeight: 100),
                    split: ShelfWidgetModeSize(width: 210, contentHeight: 76),
                    header: .standard
                ),
                searchKeywords: ["web", "site", "browser"]
            )
        ]
    }

    public func makeWidgetContent(_ id: ShelfWidgetID, layout: ShelfWidgetLayout) -> AnyView {
        AnyView(HatchWidget(model: model) { [weak self] in self?.open($0) })
    }

    public func makeWidgetSettingsPopover(_ id: ShelfWidgetID) -> AnyView? { nil }
}

// MARK: - Settings

extension HatchDroplet: SettingsPaneProviding {
    public func makeSettingsPane(context: SettingsPaneContext) -> AnyView {
        AnyView(HatchSettingsPane(model: model) { [weak self] in self?.openShortcuts() })
    }

    public var settingsSearchEntries: [SettingsSearchEntry] {
        [
            SettingsSearchEntry(title: "Sites", keywords: ["web", "add", "bookmark"]),
            SettingsSearchEntry(title: "Size in the notch", keywords: ["large", "small"]),
            SettingsSearchEntry(title: "Keep open", keywords: ["pin", "click outside"]),
            SettingsSearchEntry(title: "Put hidden sites to sleep", keywords: ["memory", "background"]),
            SettingsSearchEntry(title: "Block common trackers", keywords: ["privacy", "ads"]),
            SettingsSearchEntry(title: "Search with", keywords: ["search engine", "address"]),
            SettingsSearchEntry(title: "Show site icons", keywords: ["favicon", "tile"]),
            SettingsSearchEntry(title: "Pause sound and video when hidden", keywords: ["music", "mute"]),
            SettingsSearchEntry(title: "Profiles", keywords: ["account", "login", "cookies"]),
        ]
    }
}
