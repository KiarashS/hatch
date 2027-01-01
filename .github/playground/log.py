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
if sys.argv[1] == "noanchor": ed("HatchDroplet.swift", [("""                    header: .standard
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
 "        hatchDebug(\"dismissed: \\(Date().timeIntervalSince1970) \\(reason) current=\\(presentation.id == self.presentation?.id)\")\n"),
('        host.log.info("Hatch activated")\n', """        host.log.info("Hatch activated")
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { e in
            let first = e.window?.firstResponder
            hatchDebug("app keyDown \\(e.characters ?? "") code=\\(e.keyCode) flags=\\(e.modifierFlags.rawValue) first=\\(first.map { String(describing: type(of: $0)) } ?? "nil") modal=\\(NSApp.modalWindow != nil)")
            DispatchQueue.main.async { hatchDebug("  then first=\\(e.window?.firstResponder.map { String(describing: type(of: $0)) } ?? "nil")") }
            FORWARD
            return e
        }
        for n in [NSApplication.didResignActiveNotification, NSApplication.didBecomeActiveNotification, NSWindow.didResignKeyNotification, NSWindow.didBecomeKeyNotification] {
            NotificationCenter.default.publisher(for: n).sink { hatchDebug("note \\(n.rawValue) \\(($0.object as? NSWindow).map { String(describing: type(of: $0)) } ?? "") at \\(Date().timeIntervalSince1970)") }.store(in: &observers)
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
    override func resignFirstResponder() -> Bool {
        let r = super.resignFirstResponder()
        hatchDebug("RESIGN \\(r) " + Thread.callStackSymbols.dropFirst().prefix(28).map { $0.split(separator: " ", maxSplits: 3).dropFirst().filter { !$0.hasPrefix("0x") }.joined(separator: " ").prefix(130) }.joined(separator: " <- "))
        return r
    }
    override func becomeFirstResponder() -> Bool { let r = super.becomeFirstResponder(); hatchDebug("BECOME \\(r)"); return r }
    override func keyDown(with event: NSEvent) { hatchDebug("web keyDown \\(event.keyCode)"); super.keyDown(with: event) }
    override func flagsChanged(with event: NSEvent) { hatchDebug("web flags"); super.flagsChanged(with: event) }
    func describe() -> String {
        guard let w = window else { return "no window, mounts=\\(mounts.count)" }
        return "window=\\(type(of: w)) style=\\(w.styleMask.rawValue) key=\\(w.isKeyWindow) canKey=\\(w.canBecomeKey) appActive=\\(NSApp.isActive) keyWindow=\\(NSApp.keyWindow.map { String(describing: type(of: $0)) } ?? "nil") first=\\(w.firstResponder.map { String(describing: type(of: $0)) } ?? "nil") frame=\\(convert(bounds, to: nil)) mounts=\\(mounts.count)"
    }

    private struct Mount {"""),
("    fileprivate func mount(_ page: SiteWebView) {\n", "    fileprivate func mount(_ page: SiteWebView) {\n        hatchDebug(\"mount in \\(ObjectIdentifier(self).hashValue) window=\\(window != nil) size=\\(bounds.size)\")\n"),
("    func empty() {\n", "    func empty() {\n        hatchDebug(\"empty \\(ObjectIdentifier(self).hashValue) had=\\(page != nil) window=\\(window != nil)\")\n"),
])


ed("HatchDroplet.swift", [("            FORWARD\n", "")])
if sys.argv[1] == "noanchor":
    ed("Browser/BrowserView.swift", [("                KeyboardArea()\n", "")])
if sys.argv[1] == "marker":
    ed("Browser/BrowserView.swift", [("                KeyboardArea()\n", "                Marker()\n"), ("/// What shows before the first paint of a page.\n", """struct Marker: NSViewRepresentable {
    final class V: NSView { override func hitTest(_ p: NSPoint) -> NSView? { nil } }
    func makeNSView(context: Context) -> V { let v = V(); v.setAccessibilityIdentifier("DroppyKit.KeyboardFocusAnchor"); return v }
    func updateNSView(_ v: V, context: Context) {}
}
/// What shows before the first paint of a page.
""")])

if sys.argv[1] in ("union", "takeover"):
    ed("HatchDroplet.swift", [("        if reason == .userCollapsedShelf { reopenIfNobodyClosedIt() }\n", "")])
if sys.argv[1] == "takeover":
    ed("HatchDroplet.swift", [("Self.chrome.union(.outsideClickDismissal)", ".takeover")])
ed("HatchDroplet.swift", [("        self.presentation = presentation\n", "        self.presentation = presentation\n        hatchDebug(\"presented, suppresses \\(expandedSurfaces[0].suppresses.rawValue) pinned=\\(model.settings.staysOpen)\")\n")])

ed("Browser/SiteWebView.swift", [("    override func performKeyEquivalent(with event: NSEvent) -> Bool {\n", "    override func performKeyEquivalent(with event: NSEvent) -> Bool {\n        hatchDebug(\"equivalent \\(event.charactersIgnoringModifiers ?? \"\") focus=\\(hasKeyboardFocus) target=\\(NSApp.target(forAction: #selector(NSResponder.selectAll(_:))).map { String(describing: type(of: $0)) } ?? \"nil\")\")\n")])
if sys.argv[1] == "direct":
    ed("Browser/SiteWebView.swift", [("let action = Self.editingAction(for: key), NSApp.sendAction(action, to: nil, from: self)", "let action = Self.editingAction(for: key), NSApp.sendAction(action, to: self, from: self)")])

ed("Surfaces/SiteForm.swift", [("        .onAppear { isAddressFocused = editing == nil }\n", "        .onAppear { isAddressFocused = editing == nil }\n        .onChange(of: address) { hatchDebug(\"form address \\(address)\") }\n        .onChange(of: isAddressFocused) { hatchDebug(\"form focus \\(isAddressFocused)\") }\n")])
