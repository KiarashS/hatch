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
ed("HatchDroplet.swift", [("""                    header: .standard
                ),
                searchKeywords""", """                    header: .standard
                ),
                focusPolicy: .keyboardFocusable,
                searchKeywords""")])
ed("HatchTools.swift", [("""        case "toggle":
            toggle()
""", """        case "toggle":
            toggle()
        case "focus":
            logShelf("focus")
        case "reveal":
            close()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [self] in
                hatchDebug("reveal: \\(shelfForTest?.open(revealing: Self.widgetID) ?? false)")
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [self] in
                    logShelf("widget open"); _ = open(); logShelf("presented")
                }
            }
""")])
ed("HatchDroplet.swift", [("    func openShortcuts()", """    var shelfForTest: (any DropletShelfService)? { host?.shelf }
    func logShelf(_ why: String) {
        guard let shelf = host?.shelf else { return }
        hatchDebug("\\(why): keyboard=\\(shelf.requestKeyboardFocus()) expanded=\\(shelf.isExpanded) solo=\\(shelf.soloWidgetID?.rawValue ?? "nil") \\(model.selectedSession?.page?.describe() ?? "no page")")
    }

    func openShortcuts()""")])
ed("Browser/SiteWebView.swift", [
("import WebKit\n", """import WebKit

func hatchDebug(_ text: String) {
    let p = "/tmp/hatch-debug.txt"
    if !FileManager.default.fileExists(atPath: p) { FileManager.default.createFile(atPath: p, contents: nil) }
    guard let h = FileHandle(forWritingAtPath: p) else { return }
    h.seekToEndOfFile(); h.write((text + "\\n").data(using: .utf8)!); try? h.close()
}
"""),
("    private struct Mount {", """    override func mouseDown(with event: NSEvent) {
        hatchDebug("web mouseDown before \\(describe())"); super.mouseDown(with: event)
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
