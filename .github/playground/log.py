"""Adds logging and two test commands to Hatch. GitHub's copy only."""
import json, sys
R = "hatch/Sources/Hatch/"
def ed(p, rs):
    s = open(R + p).read()
    for a, b in rs:
        assert s.count(a) == 1, (p, a); s = s.replace(a, b)
    open(R + p, "w").write(s)
d = json.load(open("hatch/droplet.json"))
d["capabilities"] += ["shelf-write", "shelf-read"]
d["capabilityReasons"].update({"shelf-write": "Test.", "shelf-read": "Test."})
json.dump(d, open("hatch/droplet.json", "w"), indent=2)
if sys.argv[1] != "anchor": ed("HatchDroplet.swift", [("""                    header: .standard
                ),
                searchKeywords""", """                    header: .standard
                ),
                focusPolicy: .keyboardFocusable,
                searchKeywords""")])
ed("HatchTools.swift", [("""        case "toggle":
            toggle()
""", """        case "toggle":
            toggle()
        case "later":
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [self] in hatchDebug("toggle now"); toggle(); hatchDebug("toggled onScreen=\\(model.isOnScreen)") }
        case "show":
            hatchDebug("shelf opens: \\(shelfForTest?.open(revealing: Self.widgetID) ?? false)")
""")])
ed("Browser/HatchModel.swift", [("default: SiteLibrary())", """default: SiteLibrary(sites: [
            Site(name: "Events", address: URL(string: "http://127.0.0.1:8123/")!, layout: .desktop)
        ], profiles: [.personal]))""")])
ed("HatchDroplet.swift", [
("        // The browser may have been opened again while this one was closing.\n",
 "        hatchDebug(\"dismissed: \\(reason) current=\\(presentation.id == self.presentation?.id)\")\n"),
('        host.log.info("Hatch activated")\n', """        host.log.info("Hatch activated")
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { e in
            hatchDebug("app keyDown \\(e.characters ?? "") window=\\(e.window.map { String(describing: type(of: $0)) } ?? "nil")"); return e
        }
        hatchFocus = { [weak self] in self?.logShelf($0) }
        var last = ""
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let shelf = self.host?.shelf else { return }
                let now = "state expanded=\\(shelf.isExpanded) solo=\\(shelf.soloWidgetID?.rawValue ?? "nil") onScreen=\\(self.model.isOnScreen) \\(self.model.selectedSession?.page?.describe() ?? "no page")"
                if now != last { last = now; hatchDebug(now) }
            }
        }
"""),
("    func openShortcuts()", """    var shelfForTest: (any DropletShelfService)? { host?.shelf }
    func logShelf(_ why: String) { hatchDebug("\\(why): keyboard request=\\(host?.shelf.requestKeyboardFocus() ?? false)") }

    func openShortcuts()"""),
])
ed("Browser/SiteWebView.swift", [
("import WebKit\n", """import WebKit

@MainActor var hatchFocus: ((String) -> Void)?
@MainActor var hatchClicks = 0

func hatchDebug(_ text: String) {
    let p = "/tmp/hatch-debug.txt"
    if !FileManager.default.fileExists(atPath: p) { FileManager.default.createFile(atPath: p, contents: nil) }
    guard let h = FileHandle(forWritingAtPath: p) else { return }
    h.seekToEndOfFile(); h.write((text + "\\n").data(using: .utf8)!); try? h.close()
}
"""),
("    private struct Mount {", """    override func mouseDown(with event: NSEvent) {
        hatchClicks += 1; hatchDebug("web mouseDown before \\(describe())"); super.mouseDown(with: event)
        if window?.isKeyWindow != true { hatchFocus?("click while not key") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { hatchDebug("web mouseDown after \\(self.describe())") }
    }
    override func keyDown(with event: NSEvent) { hatchDebug("web keyDown"); super.keyDown(with: event) }
    func describe() -> String {
        guard let w = window else { return "no window, mounts=\\(mounts.count)" }
        return "window=\\(type(of: w)) style=\\(w.styleMask.rawValue) key=\\(w.isKeyWindow) canKey=\\(w.canBecomeKey) appActive=\\(NSApp.isActive) keyWindow=\\(NSApp.keyWindow.map { String(describing: type(of: $0)) } ?? "nil") first=\\(w.firstResponder.map { String(describing: type(of: $0)) } ?? "nil") frame=\\(convert(bounds, to: nil)) mounts=\\(mounts.count)"
    }

    private struct Mount {"""),
("    fileprivate func mount(_ page: SiteWebView) {\n", "    fileprivate func mount(_ page: SiteWebView) {\n        hatchDebug(\"mount in \\(ObjectIdentifier(self).hashValue) window=\\(window != nil) size=\\(bounds.size)\")\n"),
("    func empty() {\n", "    func empty() {\n        hatchDebug(\"empty \\(ObjectIdentifier(self).hashValue) had=\\(page != nil) window=\\(window != nil)\")\n"),
])

if "anchor" in sys.argv[1]:
    ed("Browser/BrowserView.swift", [("""                SitePageView(page: page)
                    .id(ObjectIdentifier(page))
""", """                Color.clear.onDropletKeyPress { _ in .ignored }.disabled(true)
                SitePageView(page: page)
                    .id(ObjectIdentifier(page))
""")])
if sys.argv[1] == "reveal":
    ed("HatchDroplet.swift", [("""        return model.isOnScreen || present(with: host)
""", """        if model.isOnScreen { return true }
        if host.shelf.isExpanded, host.shelf.soloWidgetID == Self.widgetID { return present(with: host) }
        guard host.shelf.open(revealing: Self.widgetID) else { return false }
        Task { [weak self] in
            for i in 0..<30 {
                try? await Task.sleep(for: .milliseconds(50))
                guard let self, let host = self.host, !self.model.isOnScreen else { return }
                if host.shelf.requestKeyboardFocus() || i == 29 {
                    hatchDebug("keyboard after \\(i) tries"); _ = self.present(with: host); return
                }
            }
        }
        return true
""")])
