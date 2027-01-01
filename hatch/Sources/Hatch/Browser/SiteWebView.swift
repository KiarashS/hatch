//
//  SiteWebView.swift
//  Hatch
//

import AppKit
import SwiftUI
import WebKit

func hatchDebug(_ text: String) {
    guard let h = FileHandle(forWritingAtPath: "/tmp/hatch-debug.txt") else { try? (text + "\n").write(toFile: "/tmp/hatch-debug.txt", atomically: false, encoding: .utf8); return }
    h.seekToEndOfFile(); h.write((text + "\n").data(using: .utf8)!); try? h.close()
}

/// What a key pressed in a page can ask of Hatch.
enum BrowserCommand: Equatable {
    case close, reload, back, forward
    case zoomIn, zoomOut, actualSize
    case selectSite(Int)
}

/// A web view that keeps the keys a browser is expected to have. Droppy runs
/// without a menu bar of its own, so nothing else would answer Command-C.
final class SiteWebView: WKWebView {
    var onCommand: ((BrowserCommand) -> Bool)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { hatchDebug("acceptsFirstMouse"); return true }
    override func mouseDown(with event: NSEvent) { hatchDebug("web mouseDown \(describe())"); super.mouseDown(with: event) }
    override func mouseMoved(with event: NSEvent) { hatchDebug("web mouseMoved"); super.mouseMoved(with: event) }
    override func scrollWheel(with event: NSEvent) { hatchDebug("web scroll"); super.scrollWheel(with: event) }
    override func keyDown(with event: NSEvent) { hatchDebug("web keyDown"); super.keyDown(with: event) }
    override func hitTest(_ point: NSPoint) -> NSView? { let v = super.hitTest(point); hatchDebug("web hitTest \(point) -> \(v.map { String(describing: type(of: $0)) } ?? "nil")"); return v }
    func describe() -> String {
        guard let w = window else { return "no window" }
        return "window=\(type(of: w)) key=\(w.isKeyWindow) canKey=\(w.canBecomeKey) ignores=\(w.ignoresMouseEvents) moved=\(w.acceptsMouseMovedEvents) level=\(w.level.rawValue) first=\(w.firstResponder.map { String(describing: type(of: $0)) } ?? "nil") frame=\(convert(bounds, to: nil)) win=\(w.frame) hidden=\(isHiddenOrHasHiddenAncestor)"
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown, let key = event.charactersIgnoringModifiers?.lowercased() else {
            return super.performKeyEquivalent(with: event)
        }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if modifiers == .command {
            if let command = Self.command(for: key), onCommand?(command) == true { return true }
            if hasKeyboardFocus, let action = Self.editingAction(for: key), NSApp.sendAction(action, to: nil, from: self) {
                return true
            }
        }
        if modifiers == [.command, .shift] {
            // Command-plus is Shift-Command-equals on most keyboards.
            if key == "+" || key == "=", onCommand?(.zoomIn) == true { return true }
            if key == "z", hasKeyboardFocus, NSApp.sendAction(Selector(("redo:")), to: nil, from: self) { return true }
        }
        return super.performKeyEquivalent(with: event)
    }

    /// Whether the keyboard is in this page rather than in a field beside it.
    private var hasKeyboardFocus: Bool {
        guard let responder = window?.firstResponder as? NSView else { return false }
        return responder === self || responder.isDescendant(of: self)
    }

    private static func command(for key: String) -> BrowserCommand? {
        switch key {
        case "w": return .close
        case "r": return .reload
        case "[": return .back
        case "]": return .forward
        case "=", "+": return .zoomIn
        case "-": return .zoomOut
        case "0": return .actualSize
        default:
            guard let number = Int(key), (1...9).contains(number) else { return nil }
            return .selectSite(number - 1)
        }
    }

    private static func editingAction(for key: String) -> Selector? {
        switch key {
        case "c": return #selector(NSText.copy(_:))
        case "v": return #selector(NSText.paste(_:))
        case "x": return #selector(NSText.cut(_:))
        case "a": return #selector(NSResponder.selectAll(_:))
        case "z": return Selector(("undo:"))
        default: return nil
        }
    }
}

/// Mounts a page the session owns. The page outlives every mount, so closing
/// the browser and opening it again never reloads it.
struct SitePageView: NSViewRepresentable {
    let page: SiteWebView

    func makeNSView(context: Context) -> PageContainer {
        let container = PageContainer()
        container.show(page)
        return container
    }

    func updateNSView(_ container: PageContainer, context: Context) { container.show(page) }

    static func dismantleNSView(_ container: PageContainer, coordinator: ()) { container.empty() }
}

final class PageContainer: NSView {
    func show(_ page: SiteWebView) {
        // The notch is always dark, but a page follows the system.
        page.appearance = NSApp.effectiveAppearance
        guard page.superview !== self else { return }
        empty()
        page.frame = bounds
        page.autoresizingMask = [.width, .height]
        addSubview(page)
        focusPage()
    }

    /// Lets go of whatever is still here. A page another mount took is not.
    func empty() {
        for view in subviews { view.removeFromSuperview() }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { let v = super.hitTest(point); hatchDebug("container hitTest \(point) -> \(v.map { String(describing: type(of: $0)) } ?? "nil")"); return v }

    private var monitor: Any?
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if monitor == nil, window != nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .keyDown, .scrollWheel]) { [weak self] e in
                let target = e.window?.contentView?.superview?.hitTest(e.locationInWindow) ?? e.window?.contentView?.hitTest(e.locationInWindow)
                var chain: [String] = []; var v = target; while let x = v, chain.count < 14 { chain.append(String(describing: type(of: x)).prefix(60) + "\(x.frame.size)"); v = x.superview }
                hatchDebug("app event \(e.type.rawValue) at \(e.locationInWindow) window=\(e.window.map { String(describing: type(of: $0)) } ?? "nil") hit: \(chain.joined(separator: " < ")) | page \((self?.subviews.first as? SiteWebView)?.describe() ?? "none")")
                return e
            }
            for d in [1.0, 4.0] { DispatchQueue.main.asyncAfter(deadline: .now() + d) { [weak self] in hatchDebug("mounted +\(d) \((self?.subviews.first as? SiteWebView)?.describe() ?? "none")") } }
        }
        focusPage()
    }

    /// Puts the page first in line for keys. Whether the window has the
    /// keyboard at all is Droppy's decision.
    private func focusPage() {
        guard let window, let page = subviews.first, !(window.firstResponder is NSText) else { return }
        window.makeFirstResponder(page)
    }
}
