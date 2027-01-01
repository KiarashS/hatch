import AppKit
import WebKit
// The same page in a plain window, to compare the pictures with.
let app = NSApplication.shared; app.setActivationPolicy(.regular)
let w = NSWindow(contentRect: NSRect(x: 200, y: 100, width: 600, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
let v = WKWebView(frame: NSRect(x: 0, y: 0, width: 600, height: 400)); w.contentView = v
v.load(URLRequest(url: URL(string: "http://127.0.0.1:8123/")!)); w.makeKeyAndOrderFront(nil); app.activate(ignoringOtherApps: true); w.makeFirstResponder(v)
app.run()
