//
//  WebSession.swift
//  Hatch
//
//  One open site: its web view, what the page reports, and when it sleeps.
//

import AppKit
import Combine
import DroppyKit
import WebKit

/// What a session needs from the rest of the droplet.
@MainActor
protocol WebSessionOwner: AnyObject {
    var settings: HatchSettings { get }
    var trackerRules: WKContentRuleList? { get }
    func dataStore(for site: Site) -> WKWebsiteDataStore
    func openExternally(_ url: URL)
    func perform(_ command: BrowserCommand) -> Bool
    func pageDidFinish(_ session: WebSession)
    func downloadDidEnd(succeeded: Bool)
}

@MainActor
final class WebSession: NSObject, ObservableObject {
    private(set) var site: Site

    @Published private(set) var page: SiteWebView?
    /// A small window the page opened, usually a sign-in.
    @Published private(set) var popup: SiteWebView?
    @Published private(set) var title = ""
    @Published private(set) var address: URL?
    @Published private(set) var isLoading = false
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var badge = 0
    @Published private(set) var failure: String?

    private weak var owner: (any WebSessionOwner)?
    private var observations: Set<AnyCancellable> = []
    /// Where a sleeping page was: its history, form fields and scroll position.
    private var sleepingState: Any?
    private var sleepTask: Task<Void, Never>?
    private var pauseTask: Task<Void, Never>?
    private var downloads: Set<WKDownload> = []
    private(set) var isVisible = false

    init(site: Site, owner: any WebSessionOwner) {
        self.site = site
        self.owner = owner
        super.init()
    }

    var isAwake: Bool { page != nil }

    /// The host of what is on screen, a popup's own when one is up, so a
    /// sign-in window always says whose it is.
    var visibleHost: String? { (popup?.url ?? address ?? site.address).host }

    // MARK: Showing and sleeping

    func show() {
        isVisible = true
        sleepTask?.cancel()
        sleepTask = nil
        pauseTask?.cancel()
        pauseTask = nil
        wake()
    }

    func hide() {
        guard isVisible else { return }
        isVisible = false
        schedulePause()
        scheduleSleep()
    }

    private func schedulePause() {
        guard owner?.settings.pausesWhenHidden == true else { return }
        pauseTask = Task { [weak self] in
            // A pinned site is away for a second and comes back.
            do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
            guard let self, !self.isVisible else { return }
            await self.page?.pauseAllMediaPlayback()
        }
    }

    func wake() {
        guard page == nil, let owner else { return }
        let page = makePage(owner: owner)
        self.page = page
        observe(page)
        if let sleepingState {
            page.interactionState = sleepingState
            self.sleepingState = nil
        } else {
            page.load(URLRequest(url: address ?? site.address))
        }
    }

    /// Lets the page go and keeps the way back to it.
    func sleep() {
        guard let page else { return }
        sleepingState = page.interactionState
        closePopup()
        release(page)
        self.page = nil
        observations.removeAll()
        isLoading = false
        // An unread count nobody is updating would only go stale.
        badge = 0
    }

    /// Ends the session for good.
    func close() {
        sleepTask?.cancel()
        sleepTask = nil
        pauseTask?.cancel()
        pauseTask = nil
        for download in downloads { download.cancel { _ in } }
        downloads.removeAll()
        isVisible = false
        sleep()
        sleepingState = nil
        owner = nil
    }

    func scheduleSleep() {
        sleepTask?.cancel()
        sleepTask = nil
        guard !isVisible, isAwake, !site.staysAwake, let minutes = owner?.settings.sleepMinutes, minutes > 0 else { return }
        sleepTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(minutes * 60)) } catch { return }
                guard let self, !self.isVisible else { return }
                // Music keeps playing and a download finishes; look again later.
                guard await !self.isBusy(), !Task.isCancelled, !self.isVisible else { continue }
                self.sleep()
                return
            }
        }
    }

    private func isBusy() async -> Bool {
        guard downloads.isEmpty else { return true }
        guard let page else { return false }
        return await page.requestMediaPlaybackState() == .playing
    }

    // MARK: The page

    /// Applies an edited site. A new address, profile or layout needs a new
    /// page; the rest changes in place.
    func update(_ new: Site) {
        let old = site
        site = new
        page?.pageZoom = new.zoom
        if old.staysAwake != new.staysAwake {
            page?.configuration.preferences.inactiveSchedulingPolicy = schedulingPolicy
            if new.staysAwake { wake() } else { scheduleSleep() }
        }
        // A page the user kept is already at its new address.
        let hasMoved = old.address != new.address && new.address != address
        guard hasMoved || old.profileID != new.profileID || old.layout != new.layout else { return }
        rebuild(from: hasMoved || old.profileID != new.profileID ? new.address : address)
    }

    /// A page out of sight still counts its unread messages, more slowly
    /// unless it was asked to stay loaded.
    private var schedulingPolicy: WKPreferences.InactiveSchedulingPolicy { site.staysAwake ? .none : .throttle }

    /// Builds the page again, for a change only a new web view picks up.
    func rebuild(from url: URL?) {
        let wasAwake = isAwake
        sleep()
        sleepingState = nil
        address = url
        if wasAwake { wake() }
        if !isVisible { scheduleSleep() }
    }

    func load(_ url: URL) {
        closePopup()
        failure = nil
        sleepingState = nil
        address = url
        if let page { page.load(URLRequest(url: url)) } else { wake() }
    }

    func reload() {
        failure = nil
        if let popup { popup.reload(); return }
        guard let page else { wake(); return }
        // Nothing was ever committed when the first load failed.
        if page.url == nil { page.load(URLRequest(url: address ?? site.address)) } else { page.reload() }
    }

    func stopLoading() { (popup ?? page)?.stopLoading() }
    func goHome() { load(site.address) }

    func goBack() {
        if popup != nil { closePopup() } else { page?.goBack() }
    }

    func goForward() { page?.goForward() }

    func closePopup() {
        guard let popup else { return }
        release(popup)
        self.popup = nil
    }

    func focusPage() {
        guard let page = popup ?? page else { return }
        page.window?.makeFirstResponder(page)
    }

    /// Droppy answers Command-A before a page can, so it is in the menu.
    func selectAll() {
        focusPage()
        (popup ?? page)?.selectAll(nil)
    }

    /// Selects the next match. `fromSelection` starts at the match that is
    /// selected, for a word that is still being typed.
    func find(_ words: String, backwards: Bool, fromSelection: Bool) async -> Bool {
        guard let page = popup ?? page else { return false }
        if fromSelection {
            _ = try? await page.evaluateJavaScript(
                "getSelection().rangeCount && getSelection().collapseToStart(); ''", in: nil, contentWorld: .defaultClient
            )
        }
        let configuration = WKFindConfiguration()
        configuration.backwards = backwards
        return (try? await page.find(words, configuration: configuration))?.matchFound ?? false
    }

    /// The icons the page names, for its tile.
    func iconLinks() async -> [SiteIconLink] {
        guard let page,
              let json = try? await page.evaluateJavaScript(SiteIcon.script, in: nil, contentWorld: .defaultClient) as? String
        else { return [] }
        return (try? JSONDecoder().decode([SiteIconLink].self, from: Data(json.utf8))) ?? []
    }

    /// The text on screen, for an AI app the user let read pages.
    func readText(limit: Int) async throws -> String {
        guard let page else { return "" }
        let text = try await page.evaluateJavaScript("document.body ? document.body.innerText : ''") as? String
        return String((text ?? "").prefix(limit))
    }

    private func makePage(owner: any WebSessionOwner) -> SiteWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = owner.dataStore(for: site)
        // Sites tell browsers apart by this, and Safari is the browser whose
        // engine this is.
        configuration.applicationNameForUserAgent = "Version/\(Self.safariVersion).0 Safari/605.1.15"
        configuration.defaultWebpagePreferences.preferredContentMode = site.layout == .mobile ? .mobile : .desktop
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.preferences.inactiveSchedulingPolicy = schedulingPolicy
        // Only a click opens a window; the default on macOS lets any page do it.
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        if owner.settings.blocksTrackers, let rules = owner.trackerRules {
            configuration.userContentController.add(rules)
        }
        // A page loaded in the background still lays out at a real size.
        let page = SiteWebView(frame: CGRect(x: 0, y: 0, width: 420, height: 700), configuration: configuration)
        prepare(page)
        page.pageZoom = site.zoom
        return page
    }

    private func prepare(_ page: SiteWebView) {
        if site.layout == .mobile { page.customUserAgent = Self.mobileUserAgent }
        page.navigationDelegate = self
        page.uiDelegate = self
        page.allowsBackForwardNavigationGestures = true
        page.onCommand = { [weak self] in self?.owner?.perform($0) ?? false }
    }

    private func release(_ page: SiteWebView) {
        page.stopLoading()
        page.navigationDelegate = nil
        page.uiDelegate = nil
        page.onCommand = nil
        page.leaveScreen()
    }

    private func observe(_ page: SiteWebView) {
        observations.removeAll()
        page.publisher(for: \.title).sink { [weak self] title in
            self?.title = title ?? ""
            self?.badge = SiteBadge.count(in: title ?? "")
        }.store(in: &observations)
        page.publisher(for: \.url).sink { [weak self] url in
            if let url { self?.address = url }
        }.store(in: &observations)
        page.publisher(for: \.isLoading).sink { [weak self] in self?.isLoading = $0 }.store(in: &observations)
        page.publisher(for: \.canGoBack).sink { [weak self] in self?.canGoBack = $0 }.store(in: &observations)
        page.publisher(for: \.canGoForward).sink { [weak self] in self?.canGoForward = $0 }.store(in: &observations)
    }

    /// The Safari that ships with this macOS: 17 with macOS 14, 18 with 15,
    /// and the same number since macOS 26.
    private static var safariVersion: Int {
        let system = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        return system >= 26 ? system : system + 3
    }

    private static var mobileUserAgent: String {
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) "
            + "Version/\(safariVersion).0 Mobile/15E148 Safari/604.1"
    }
}

// MARK: - Navigation

extension WebSession: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        if action.shouldPerformDownload { return .download }

        let isClick = action.navigationType == .linkActivated
        switch url.scheme?.lowercased() ?? "" {
        case "http", "https":
            if isClick, action.modifierFlags.contains(.command) {
                owner?.openExternally(url)
                return .cancel
            }
            return .allow
        case "about", "blob", "data":
            return .allow
        default:
            // Mail, phone and app links: only for a click, never because a
            // page redirected there.
            if isClick { owner?.openExternally(url) }
            return .cancel
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if let http = response.response as? HTTPURLResponse,
           http.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") == true {
            return .download
        }
        return response.canShowMIMEType ? .allow : .download
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { start(download) }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { start(download) }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        guard webView === page else { return }
        failure = nil
        isLoading = true
    }

    /// WebKit can go on reporting `isLoading` for a page it has put back
    /// after a sleep, so the end of the navigation counts as well.
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView === page else { return }
        isLoading = false
        owner?.pageDidFinish(self)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        report(error, from: webView)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        report(error, from: webView)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if webView === popup { closePopup(); return }
        guard webView === page else { return }
        // A page nobody is looking at comes back when it is opened again.
        if isVisible { failure = "The page stopped responding." } else { sleep() }
    }

    private func report(_ error: any Error, from webView: WKWebView) {
        guard webView === page else { return }
        let error = error as NSError
        // A load replaced by another, or turned into a download, is not a failure.
        if error.domain == NSURLErrorDomain, error.code == NSURLErrorCancelled { return }
        if error.domain == "WebKitErrorDomain", error.code == 102 { return }
        failure = error.localizedDescription
    }
}

// MARK: - Windows, dialogs and file panels

extension WebSession: WKUIDelegate {
    func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        let url = action.request.url
        let isWebPage = url.map(SiteAddress.isWeb) ?? false
        // A window with a size, or one the page fills in afterwards, talks to
        // the page that opened it: sign-ins work this way.
        if windowFeatures.width != nil || windowFeatures.height != nil || !isWebPage {
            if let url, !isWebPage, url.scheme?.lowercased() != "about" {
                if action.navigationType == .linkActivated { owner?.openExternally(url) }
                return nil
            }
            closePopup()
            let popup = SiteWebView(frame: webView.bounds, configuration: configuration)
            prepare(popup)
            self.popup = popup
            return popup
        }
        guard let url else { return nil }
        let leavesSite = !SiteAddress.isSameSite(url, webView.url ?? site.address)
        if leavesSite, owner?.settings.opensNewWindowsInBrowser == true || action.modifierFlags.contains(.command) {
            owner?.openExternally(url)
        } else {
            webView.load(action.request)
        }
        return nil
    }

    func webViewDidClose(_ webView: WKWebView) {
        if webView === popup { closePopup() }
    }

    func webView(
        _ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo
    ) async {
        _ = await ask(message, from: frame)
    }

    func webView(
        _ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo
    ) async -> Bool {
        await ask(message, from: frame)
    }

    /// A page's dialog names the site it came from. A page off screen gets no
    /// dialog: it would come out of nowhere.
    private func ask(_ message: String, from frame: WKFrameInfo) async -> Bool {
        guard isVisible else { return false }
        return await DropletConfirmationDialog.confirm(
            title: frame.securityOrigin.host.isEmpty ? site.name : frame.securityOrigin.host,
            message: String(message.prefix(600)),
            confirmTitle: "OK",
            symbol: "globe"
        )
    }

    func webView(
        _ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo
    ) async -> [URL]? {
        guard isVisible else { return nil }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.canChooseFiles = true
        let answer = await panel.begin()
        return answer == .OK ? panel.urls : nil
    }

    /// Asking would put up a prompt in Droppy's name for every site.
    func webView(
        _ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
        initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType
    ) async -> WKPermissionDecision {
        .deny
    }
}

// MARK: - Downloads

extension WebSession: WKDownloadDelegate {
    private func start(_ download: WKDownload) {
        download.delegate = self
        downloads.insert(download)
    }

    func download(
        _ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String
    ) async -> URL? {
        // The user picks the place, so a page can never drop a file by itself.
        let panel = NSSavePanel()
        panel.nameFieldStringValue = suggestedFilename
        panel.canCreateDirectories = true
        let answer = await panel.begin()
        guard answer == .OK, let url = panel.url else {
            downloads.remove(download)
            return nil
        }
        // The save panel asked about replacing; WebKit refuses an existing file.
        try? FileManager.default.removeItem(at: url)
        return url
    }

    func downloadDidFinish(_ download: WKDownload) {
        downloads.remove(download)
        owner?.downloadDidEnd(succeeded: true)
    }

    func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) {
        // One the user cancelled in the save panel is already gone.
        guard downloads.remove(download) != nil else { return }
        owner?.downloadDidEnd(succeeded: false)
    }
}
