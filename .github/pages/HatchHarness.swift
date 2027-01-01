//
//  Loads real pages through Hatch's own browser code and checks the result.
//
//  Runs on GitHub's copy only, in place of the preview app.
//

import AppKit
import WebKit
@testable import Hatch

@MainActor
private final class Owner: WebSessionOwner {
    var settings = HatchSettings()
    var trackerRules: WKContentRuleList?
    private var stores: [UUID: WKWebsiteDataStore] = [:]

    func dataStore(for site: Site) -> WKWebsiteDataStore {
        if let store = stores[site.profileID] { return store }
        let store = WKWebsiteDataStore(forIdentifier: site.profileID)
        stores[site.profileID] = store
        return store
    }
    func openExternally(_ url: URL) {}
    func perform(_ command: BrowserCommand) -> Bool { false }
    func pageDidFinish(_ session: WebSession) {}
    func downloadDidEnd(succeeded: Bool) {}
}

@main
@MainActor
struct PageCheck {
    static var failures = 0

    static func check(_ name: String, _ passed: Bool, _ detail: String = "") {
        print("\(passed ? "PASS" : "FAIL") \(name) \(detail)")
        if !passed { failures += 1 }
    }

    /// Polls five times a second, for up to 30 seconds.
    static func wait(tries: Int = 150, _ condition: () async -> Bool) async -> Bool {
        for _ in 0..<tries {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return false
    }

    static func script(_ session: WebSession, _ source: String) async -> String {
        guard let page = session.page else { return "no page" }
        do { return try await page.evaluateJavaScript(source) as? String ?? "" } catch { return "error: \(error)" }
    }

    /// Plays ten quiet seconds over and over.
    static let silence = """
    var bytes = new Uint8Array(44 + 80000).fill(128), view = new DataView(bytes.buffer);
    [[0, 'RIFF'], [8, 'WAVE'], [12, 'fmt '], [36, 'data']].forEach(([at, word]) =>
        [...word].forEach((letter, i) => { bytes[at + i] = letter.charCodeAt(0); }));
    view.setUint32(4, 36 + 80000, true); view.setUint32(16, 16, true); view.setUint16(20, 1, true);
    view.setUint16(22, 1, true); view.setUint32(24, 8000, true); view.setUint32(28, 8000, true);
    view.setUint16(32, 1, true); view.setUint16(34, 8, true); view.setUint32(40, 80000, true);
    var track = () => URL.createObjectURL(new Blob([bytes], { type: 'audio/wav' }));
    var player = new Audio(track());
    player.loop = true; player.play(); ''
    """

    static func main() {
        setvbuf(stdout, nil, _IONBF, 0)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task {
            await run()
            exit(failures == 0 ? 0 : 1)
        }
        app.run()
    }

    static func run() async {
        let owner = Owner()
        let address = URL(string: "https://www.iana.org/help/example-domains")!
        let session = WebSession(site: Site(name: "Example", address: address, layout: .desktop), owner: owner)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 680, height: 520),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        let container = PageContainer(frame: NSRect(x: 0, y: 0, width: 680, height: 520))
        window.contentView = container
        window.orderFront(nil)

        session.show()
        if let page = session.page { container.show(page) }
        let loaded = await wait { session.title == "Example Domains" && !session.isLoading }
        check("a page loads", loaded, "title=\(session.title) failure=\(session.failure ?? "none")")
        let text = (try? await session.readText(limit: 500)) ?? ""
        check("its text can be read", text.contains("documentation purposes"), "characters=\(text.count)")
        check("the page fills the browser", session.page?.frame.size == container.bounds.size)

        if let page = session.page, let image = try? await page.takeSnapshot(configuration: nil),
           let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
           let png = bitmap.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["PAGE_PICTURE"] ?? "page.png"))
        }

        let found = await session.find("documentation", backwards: false, fromSelection: false)
        let missing = await session.find("no such words", backwards: false, fromSelection: false)
        check("find in page tells found from missing", found && !missing, "found=\(found) missing=\(!missing)")
        let icons = await session.iconLinks()
        check("the page names its icons", !icons.isEmpty, "\(icons.count)")

        // Music goes on when Hatch hides, and into the next track, unless the
        // user asked for silence.
        let music = WebSession(site: Site(name: "Music", address: URL(string: "https://example.com")!), owner: owner)
        func advances() async -> Bool {
            let before = Double(await script(music, "String(player.currentTime)")) ?? -1
            return await wait(tries: 30) { (Double(await script(music, "String(player.currentTime)")) ?? -1) > before + 0.2 }
        }
        func mute() async -> String { await script(music, "String(player.paused)") }
        music.show()
        if let page = music.page { container.show(page) }
        _ = await wait { music.title == "Example Domain" && !music.isLoading }
        _ = await script(music, silence)
        check("sound plays", await advances(), "paused=\(await mute())")
        music.hide()
        if let page = session.page { container.show(page) }
        try? await Task.sleep(for: .seconds(3))
        check("it goes on when Hatch hides", await advances(), "window=\(music.page?.window != nil) paused=\(await mute())")
        _ = await script(music, "player.src = track(); player.play(); ''")
        check("the next track starts while hidden", await advances(), "paused=\(await mute())")
        music.show()
        if let page = music.page { container.show(page) }
        owner.settings.pausesWhenHidden = true
        music.hide()
        if let page = session.page { container.show(page) }
        try? await Task.sleep(for: .seconds(3))
        check("it pauses when asked to", await mute() == "true")
        owner.settings.pausesWhenHidden = false
        music.close()

        // Asleep and back: same page, and its cookies are still there.
        _ = await script(session, "document.cookie = 'hatch=1; path=/; max-age=600'; ''")
        session.sleep()
        check("a sleeping site lets its page go", !session.isAwake)
        session.wake()
        if let page = session.page { container.show(page) }
        let back = await wait { session.title == "Example Domains" && !session.isLoading }
        check("it comes back to the same page", back, "address=\(session.address?.absoluteString ?? "none")")
        // WebKit reports some woken pages as loading for ever. Hatch must not.
        var stuck = 0
        for _ in 1...6 {
            session.sleep()
            session.wake()
            if let page = session.page { container.show(page) }
            try? await Task.sleep(for: .milliseconds(2500))
            if session.isLoading { stuck += 1 }
        }
        check("no wake is left loading", stuck == 0, "stuck=\(stuck) of 6")
        let kept = await wait { await script(session, "document.cookie").contains("hatch=1") }
        check("it keeps its login", kept)

        // The same site in another profile must not see that cookie.
        let other = WebSession(site: Site(name: "Other", address: address, profileID: UUID()), owner: owner)
        other.wake()
        let otherLoaded = await wait { other.title == "Example Domains" && !other.isLoading }
        let cookies = await script(other, "document.cookie")
        check("another profile has its own logins", otherLoaded && cookies.isEmpty, "cookies=[\(cookies)]")
        let agent = await script(other, "navigator.userAgent")
        check("the mobile layout asks as a phone", agent.contains("iPhone"), agent)

        let lost = WebSession(site: Site(name: "Lost", address: URL(string: "https://nowhere.invalid")!), owner: owner)
        lost.wake()
        let failed = await wait { lost.failure != nil }
        check("a site that is down says so", failed, lost.failure ?? "")

        do {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("rules")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let list = try await WKContentRuleListStore(url: folder)?.compileContentRuleList(
                forIdentifier: TrackerRules.identifier, encodedContentRuleList: TrackerRules.json()
            )
            check("the tracker list compiles", list != nil)
        } catch { check("the tracker list compiles", false, "\(error)") }

        for session in [session, other, lost] { session.close() }
    }
}
