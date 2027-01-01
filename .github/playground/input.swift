import CoreGraphics
import Foundation
// input move x y | click x y | scroll dy | type text | key code [cmd]
let a = CommandLine.arguments
let source = CGEventSource(stateID: .hidSystemState)
func mouse(_ t: CGEventType, _ p: CGPoint) { CGEvent(mouseEventSource: source, mouseType: t, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap); usleep(60000) }
func here() -> CGPoint { CGEvent(source: nil)!.location }
switch a[1] {
case "size": let b = CGDisplayBounds(CGMainDisplayID()); print(Int(b.width), Int(b.height))
case "move", "click":
    let end = CGPoint(x: Double(a[2])!, y: Double(a[3])!), start = here()
    for i in 1...12 { let f = Double(i) / 12; mouse(.mouseMoved, CGPoint(x: start.x + (end.x - start.x) * f, y: start.y + (end.y - start.y) * f)) }
    if a[1] == "click" { mouse(.leftMouseDown, end); mouse(.leftMouseUp, end) }
case "scroll": for _ in 0..<5 { CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 1, wheel1: Int32(a[2])!, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap); usleep(40000) }
case "type": for u in a[2].utf16 { for down in [true, false] { let e = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down)!; var c = u; e.flags = []; e.keyboardSetUnicodeString(stringLength: 1, unicodeString: &c); e.post(tap: .cghidEventTap); usleep(30000) } }
case "key": for down in [true, false] { let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(a[2])!, keyDown: down)!; e.flags = a.count > 3 ? (a[3] == "cmd" ? .maskCommand : a[3] == "ctrl" ? .maskControl : .maskShift) : []; e.post(tap: .cghidEventTap); usleep(30000) }
default: break
}
