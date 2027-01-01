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
    case selectSite(Int), nextSite, previousSite
    case address, find
}

/// A web view that keeps the keys a browser is expected to have. Droppy runs
/// without a menu bar of its own, so nothing else would answer Command-C.
final class SiteWebView: WKWebView {
    var onCommand: ((BrowserCommand) -> Bool)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// A click in a page means the user wants to type there as well.
    override var needsPanelToBecomeKey: Bool { true }

    private struct Mount { weak var container: PageContainer? }
    /// Oldest first.
    private var mounts: [Mount] = []

    fileprivate func addContainer(_ container: PageContainer) {
        if !mounts.contains(where: { $0.container === container }) { mounts.append(Mount(container: container)) }
        settle()
    }

    fileprivate func removeContainer(_ container: PageContainer) {
        mounts.removeAll { $0.container === container || $0.container == nil }
        if superview === container { removeFromSuperview() }
        settle()
    }

    /// Takes the page off screen for good.
    func leaveScreen() {
        mounts.removeAll()
        removeFromSuperview()
    }

    /// Moves the page to the newest container on screen, if it is not there.
    fileprivate func settle() {
        guard let home = mounts.last(where: { $0.container?.window != nil })?.container ?? mounts.last?.container,
              superview !== home else { return }
        home.mount(self)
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
        if modifiers.subtracting(.shift) == .control, event.keyCode == Self.tabKey,
           onCommand?(modifiers.contains(.shift) ? .previousSite : .nextSite) == true {
            return true
        }
        if modifiers == [.command, .shift] {
            // Command-plus is Shift-Command-equals on most keyboards.
            if key == "+" || key == "=", onCommand?(.zoomIn) == true { return true }
            if key == "z", hasKeyboardFocus, NSApp.sendAction(Selector(("redo:")), to: nil, from: self) { return true }
        }
        return super.performKeyEquivalent(with: event)
    }

    private static let tabKey: UInt16 = 48

    /// Whether the keyboard is in this page rather than in a field beside it.
    fileprivate var hasKeyboardFocus: Bool {
        guard let responder = window?.firstResponder as? NSView else { return false }
        return responder === self || responder.isDescendant(of: self)
    }

    private static func command(for key: String) -> BrowserCommand? {
        switch key {
        case "w": return .close
        case "r": return .reload
        case "l": return .address
        case "f": return .find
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

/// Shows a page for as long as it is on screen.
///
/// Droppy can draw the surface twice while the notch opens, and a page can only
/// be in one place. The newest container in a window has it, and the page moves
/// on to the next one when that container goes.
final class PageContainer: NSView {
    private weak var page: SiteWebView?

    override init(frame: NSRect) {
        super.init(frame: frame)
        // How Droppy finds a part of its notch that is typed in: a click there
        // gives the notch the keyboard. DroppyKit's own `onDropletKeyPress`
        // sets the same mark, and also takes the focus back on every key press
        // unless a native text field has it, which a web page is not.
        setAccessibilityIdentifier("DroppyKit.KeyboardFocusAnchor")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func show(_ page: SiteWebView) {
        // The notch is always dark, but a page follows the system.
        page.appearance = NSApp.effectiveAppearance
        if self.page !== page { empty() }
        self.page = page
        page.addContainer(self)
    }

    func empty() {
        guard let page else { return }
        self.page = nil
        page.removeContainer(self)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: nil)
        guard let window else { return }
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowBecameKey), name: NSWindow.didBecomeKeyNotification, object: window
        )
        // Not now: AppKit is still going through the views it moved.
        Task { [weak self] in
            guard let self, let page = self.page else { return }
            page.settle()
            self.focus(page)
        }
    }

    /// The keyboard came back, after a menu or another app: the page has it
    /// again unless something else was given it meanwhile.
    @objc private func windowBecameKey() {
        guard let page, window?.firstResponder === window else { return }
        focus(page)
    }

    fileprivate func mount(_ page: SiteWebView) {
        page.frame = bounds
        page.autoresizingMask = [.width, .height]
        addSubview(page)
        focus(page)
    }

    /// Puts the page first in line for keys. Whether the window has the
    /// keyboard at all is Droppy's decision.
    private func focus(_ page: SiteWebView) {
        guard let window, page.superview === self, !page.hasKeyboardFocus, !(window.firstResponder is NSText) else { return }
        window.makeFirstResponder(page)
    }
}
