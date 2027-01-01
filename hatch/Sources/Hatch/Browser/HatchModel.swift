//
//  HatchModel.swift
//  Hatch
//
//  The sites, which one is selected, and the pages that are open.
//

import AppKit
import Combine
import DroppyKit
import WebKit

@MainActor
final class HatchModel: ObservableObject {
    @Published private(set) var library = SiteLibrary() {
        didSet { if library != oldValue { host?.preferences.setValue(library, forKey: Keys.library) } }
    }
    @Published private(set) var settings = HatchSettings() {
        didSet { if settings != oldValue { host?.preferences.setValue(settings, forKey: Keys.settings) } }
    }
    @Published private(set) var selectedID: UUID?
    /// A page opened from a link, beside the saved sites until it is kept or closed.
    @Published private(set) var visitor: Site?
    @Published private(set) var isOnScreen = false
    /// The field above the page, while one is up.
    @Published private(set) var bar: BrowserBar?

    private(set) var trackerRules: WKContentRuleList?
    var onClose: (() -> Void)?

    private var host: DropletHost?
    private var icons: SiteIconStore?
    private var sessions: [UUID: WebSession] = [:]
    private var sessionObservers: [UUID: AnyCancellable] = [:]
    private var stores: [UUID: WKWebsiteDataStore] = [:]
    private var rulesTask: Task<Void, Never>?
    private var preloadTask: Task<Void, Never>?

    private enum Keys {
        static let library = "library"
        static let settings = "settings"
        static let selected = "selected"
    }

    // MARK: Lifecycle

    func start(host: DropletHost) {
        library = host.preferences.value(forKey: Keys.library, default: SiteLibrary())
        settings = host.preferences.value(forKey: Keys.settings, default: HatchSettings())
        let saved = host.preferences.value(forKey: Keys.selected, as: UUID.self)
        selectedID = library.site(saved)?.id ?? library.sites.first?.id
        self.host = host
        let icons = SiteIconStore(
            folder: host.environment.containerDirectory.appendingPathComponent("Icons", isDirectory: true)
        )
        icons.onChange = { [weak self] in self?.objectWillChange.send() }
        icons.load(library.sites.map(\.id))
        self.icons = icons
        if settings.blocksTrackers { loadTrackerRules() }
        preloadTask = Task { [weak self] in
            // Droppy has better things to do while it starts.
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            guard let self else { return }
            for site in self.library.sites where site.staysAwake { self.session(for: site).wake() }
        }
    }

    func stop() {
        preloadTask?.cancel()
        preloadTask = nil
        rulesTask?.cancel()
        rulesTask = nil
        for session in sessions.values { session.close() }
        sessions.removeAll()
        sessionObservers.removeAll()
        stores.removeAll()
        icons?.stop()
        icons = nil
        isOnScreen = false
        bar = nil
        visitor = nil
        onClose = nil
        host = nil
    }

    // MARK: Sites

    /// The saved sites, then the visitor.
    var openSites: [Site] { library.sites + (visitor.map { [$0] } ?? []) }

    var selectedSite: Site? { openSites.first { $0.id == selectedID } }

    var selectedSession: WebSession? { selectedID.flatMap { sessions[$0] } }

    func badge(for site: Site) -> Int { sessions[site.id]?.badge ?? 0 }

    func icon(for site: Site) -> SiteIconImage? { settings.showsSiteIcons ? icons?[site.id] : nil }

    func isAwake(_ site: Site) -> Bool { sessions[site.id]?.isAwake ?? false }

    func select(_ id: UUID) {
        guard openSites.contains(where: { $0.id == id }) else { return }
        if selectedID != id { selectedSession?.hide(); bar = nil }
        selectedID = id
        if library.site(id) != nil { host?.preferences.setValue(id, forKey: Keys.selected) }
        showSelected()
    }

    @discardableResult
    func save(_ site: Site) -> Bool {
        let old = library.site(site.id)
        guard library.save(site) else { return false }
        if let old, !SiteAddress.isSameSite(old.address, site.address) { icons?.forget(site.id) }
        sessions[site.id]?.update(site)
        if selectedSite == nil { select(site.id) }
        return true
    }

    func remove(_ site: Site) {
        let index = openSites.firstIndex { $0.id == site.id } ?? 0
        end(site.id)
        icons?.forget(site.id)
        bar = nil
        if visitor?.id == site.id { visitor = nil } else { library.removeSite(site.id) }
        guard selectedID == site.id else { return }
        let left = openSites
        selectedID = left.isEmpty ? nil : left[min(index, left.count - 1)].id
        showSelected()
    }

    func removeAfterAsking(_ site: Site) {
        Task {
            let isSure = await DropletConfirmationDialog.confirm(
                title: "Remove \(site.name)?",
                message: "It leaves Hatch. You stay signed in to it in this profile.",
                confirmTitle: "Remove",
                symbol: "trash.fill",
                isDestructive: true
            )
            if isSure { remove(site) }
        }
    }

    func move(_ site: Site, by offset: Int) { library.moveSite(site.id, by: offset) }

    func merge(_ other: SiteLibrary) -> Int {
        let added = library.merge(other)
        if selectedSite == nil, let first = library.sites.first { select(first.id) }
        return added
    }

    /// Goes to an address the user typed: in the page on screen when it is the
    /// same site, so its login and its tile stay with it.
    func go(to url: URL) {
        if let session = selectedSession, SiteAddress.isSameSite(url, session.site.address) {
            session.load(url)
        } else {
            visit(url)
        }
    }

    /// Opens an address: the saved site it belongs to when it is exactly that
    /// site's page, the visitor's tile otherwise.
    func visit(_ url: URL) {
        guard SiteAddress.isWeb(url) else { return }
        if let known = library.sites.first(where: { $0.address == url }) {
            select(known.id)
        } else if var visitor {
            if !SiteAddress.isSameSite(visitor.address, url) { icons?.forget(visitor.id) }
            visitor.address = url
            visitor.name = SiteAddress.suggestedName(for: url)
            let session = session(for: visitor)
            session.load(url)
            session.update(visitor)
            self.visitor = visitor
            select(visitor.id)
        } else {
            let site = Site(name: SiteAddress.suggestedName(for: url), address: url)
            visitor = site
            select(site.id)
        }
    }

    /// Moves the visitor to the saved sites, at the page it is on now.
    func keepVisitor() {
        guard var site = visitor else { return }
        if let current = sessions[site.id]?.address, SiteAddress.isWeb(current) {
            site.address = current
            site.name = SiteAddress.suggestedName(for: current)
        }
        guard library.save(site) else { return }
        visitor = nil
        // Ask once more, now that the picture may be kept.
        icons?.forget(site.id)
        if let session = sessions[site.id] {
            session.update(site)
            pageDidFinish(session)
        }
        host?.preferences.setValue(site.id, forKey: Keys.selected)
    }

    // MARK: Profiles

    @discardableResult
    func addProfile(named name: String) -> SiteProfile? { library.addProfile(named: name) }

    /// Erases a profile's cookies, logins and caches, and signs its sites out.
    func eraseData(of profile: SiteProfile) async {
        let affected = openSites.filter { $0.profileID == profile.id }
        for site in affected { end(site.id) }
        let store = store(profile.id)
        await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        showSelected()
    }

    func removeProfile(_ profile: SiteProfile) async {
        guard profile.id != SiteProfile.personal.id else { return }
        await eraseData(of: profile)
        library.removeProfile(profile.id)
        for site in library.sites { sessions[site.id]?.update(site) }
        stores[profile.id] = nil
        // Empty by now. WebKit refuses while a page is still letting go of it.
        do { try await WKWebsiteDataStore.remove(forIdentifier: profile.id) } catch {
            host?.log.debug("An empty profile store stays on disk: \(error.localizedDescription)")
        }
    }

    /// Leaves no login behind when Hatch is removed.
    func eraseEverything() {
        for site in openSites { end(site.id) }
        icons?.forgetAll()
        for store in library.profiles.map({ store($0.id) }) {
            Task { await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) }
        }
    }

    // MARK: Settings

    func change(_ edit: (inout HatchSettings) -> Void) {
        let old = settings
        var new = settings
        edit(&new)
        settings = new
        if !new.showsSiteIcons, old.showsSiteIcons { icons?.forgetAll() }
        if new.sleepMinutes != old.sleepMinutes {
            for session in sessions.values { session.scheduleSleep() }
        }
        if new.blocksTrackers != old.blocksTrackers {
            if new.blocksTrackers, trackerRules == nil { loadTrackerRules() } else { rebuildPages() }
        }
    }

    private func rebuildPages() {
        for session in sessions.values where session.isAwake { session.rebuild(from: session.address) }
    }

    private func loadTrackerRules() {
        guard rulesTask == nil, let host else { return }
        let folder = host.environment.containerDirectory.appendingPathComponent("Rules", isDirectory: true)
        rulesTask = Task { [weak self] in
            defer { self?.rulesTask = nil }
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                guard let store = WKContentRuleListStore(url: folder) else { return }
                let compiled: WKContentRuleList?
                if let known = try? await store.contentRuleList(forIdentifier: TrackerRules.identifier) {
                    compiled = known
                } else {
                    compiled = try await store.compileContentRuleList(
                        forIdentifier: TrackerRules.identifier, encodedContentRuleList: TrackerRules.json()
                    )
                }
                guard !Task.isCancelled, let self else { return }
                self.trackerRules = compiled
                if self.settings.blocksTrackers { self.rebuildPages() }
            } catch {
                self?.host?.log.error("The tracker list did not compile: \(error.localizedDescription)")
            }
        }
    }

    // MARK: On screen

    func didShow() {
        isOnScreen = true
        showSelected()
    }

    func didHide() {
        guard isOnScreen else { return }
        isOnScreen = false
        bar = nil
        selectedSession?.hide()
    }

    func showBar(_ new: BrowserBar?) { if bar != new { bar = new } }

    private func showSelected() {
        guard isOnScreen, let site = selectedSite else { return }
        session(for: site).show()
    }

    private func session(for site: Site) -> WebSession {
        if let session = sessions[site.id] { return session }
        let session = WebSession(site: site, owner: self)
        sessions[site.id] = session
        // The tiles draw the badge and whether a site is awake.
        sessionObservers[site.id] = session.$badge.removeDuplicates().map { _ in () }
            .merge(with: session.$page.map { $0 != nil }.removeDuplicates().map { _ in () })
            .dropFirst(2)
            .sink { [weak self] in self?.objectWillChange.send() }
        return session
    }

    private func end(_ id: UUID) {
        sessions.removeValue(forKey: id)?.close()
        sessionObservers.removeValue(forKey: id)
    }

    private func store(_ profileID: UUID) -> WKWebsiteDataStore {
        if let store = stores[profileID] { return store }
        let store = WKWebsiteDataStore(forIdentifier: profileID)
        stores[profileID] = store
        return store
    }
}

// MARK: - What a session asks for

extension HatchModel: WebSessionOwner {
    func dataStore(for site: Site) -> WKWebsiteDataStore { store(site.profileID) }

    func openExternally(_ url: URL) { host?.workspace.open(url) }

    func downloadDidEnd(succeeded: Bool) { host?.feedback.play(succeeded ? .success : .failure) }

    /// A page away from its own site, a sign-in for one, has another's icon.
    func pageDidFinish(_ session: WebSession) {
        let site = session.site
        guard settings.showsSiteIcons, let icons, icons.needsIcon(site.id), let address = session.address,
              SiteAddress.isSameSite(address, site.address) else { return }
        Task { [weak self] in
            let links = await session.iconLinks()
            // It may have been removed, or shown another site, in the meantime.
            guard let self, self.sessions[site.id] === session, session.site.address == site.address,
                  icons.needsIcon(site.id) else { return }
            icons.fetch(
                site.id, from: SiteIcon.candidates(from: links, page: address), isSaved: self.library.site(site.id) != nil
            )
        }
    }

    func perform(_ command: BrowserCommand) -> Bool {
        switch command {
        case .close: onClose?()
        case .reload: selectedSession?.reload()
        case .back: selectedSession?.goBack()
        case .forward: selectedSession?.goForward()
        case .zoomIn: zoom { $0 + 0.1 }
        case .zoomOut: zoom { $0 - 0.1 }
        case .actualSize: zoom { _ in 1 }
        case .selectSite(let index):
            let sites = openSites
            guard sites.indices.contains(index) else { return false }
            select(sites[index].id)
        case .nextSite: return selectSite(offset: 1)
        case .previousSite: return selectSite(offset: -1)
        case .address: showBar(.address)
        case .find: showBar(.find)
        }
        return true
    }

    /// The next site down the side, and round again at the end.
    private func selectSite(offset: Int) -> Bool {
        let sites = openSites
        guard sites.count > 1, let index = sites.firstIndex(where: { $0.id == selectedID }) else { return false }
        select(sites[(index + offset + sites.count) % sites.count].id)
        return true
    }

    private func zoom(_ change: (Double) -> Double) {
        guard var site = selectedSite else { return }
        site.zoom = Site.clampedZoom((change(site.zoom) * 10).rounded() / 10)
        if visitor?.id == site.id { visitor = site } else { library.save(site) }
        sessions[site.id]?.update(site)
    }
}
