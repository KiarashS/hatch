//
//  SiteWebView.swift
//  Hatch
//

import AppKit
import SwiftUI
import WebKit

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

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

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

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        focusPage()
    }

    /// Puts the page first in line for keys. Whether the window has the
    /// keyboard at all is Droppy's decision.
    private func focusPage() {
        guard let window, let page = subviews.first, !(window.firstResponder is NSText) else { return }
        window.makeFirstResponder(page)
    }
}
