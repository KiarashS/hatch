//
//  BrowserView.swift
//  Hatch
//
//  What opens in the notch: a header, the sites down the side, and the page.
//

import DroppyKit
import SwiftUI

struct BrowserView: View {
    @ObservedObject var model: HatchModel
    /// A gallery picture: nothing loads and nothing is clicked.
    var isPreview = false
    let onClose: () -> Void

    @State private var isEditing = false

    var body: some View {
        VStack(spacing: DroppySpacing.smd) {
            if let session = model.selectedSession, !isPreview {
                SessionHeader(model: model, session: session) { trailingControls }
            } else {
                ShelfWidgetHeader(model.selectedSite?.name ?? "Sites", systemImage: "globe") { trailingControls }
            }
            HStack(spacing: DroppySpacing.smd) {
                if !model.openSites.isEmpty {
                    SiteRail(model: model)
                }
                page.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder private var page: some View {
        if model.openSites.isEmpty {
            NoSitesView(model: model)
        } else if let session = model.selectedSession, !isPreview {
            SessionPage(session: session)
        } else {
            PageBackdrop()
        }
    }

    @ViewBuilder private var trailingControls: some View {
        if let site = model.selectedSite {
            DropletOptionsButton("Site options") { SiteMenu.items(for: site, model: model) { isEditing = true } }
                .dropletPopover(isPresented: $isEditing, acceptsKeyboardInput: true) {
                    SiteForm(model: model, editing: site) { isEditing = false }
                }
        }
        if model.selectedSite != nil { StayOpenButton(model: model) }
        Button("Close", systemImage: "xmark", action: onClose)
            .labelStyle(.iconOnly)
            .help("Close")
    }
}

/// The header follows the page: its host while a sign-in window is up, and
/// back and reload as they apply.
private struct SessionHeader<Trailing: View>: View {
    @ObservedObject var model: HatchModel
    @ObservedObject var session: WebSession
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        ShelfWidgetHeader(title, systemImage: session.popup == nil ? "globe" : "macwindow") {
            Button("Back", systemImage: "chevron.left") { session.goBack() }
                .labelStyle(.iconOnly)
                .help("Back")
                .disabled(!session.canGoBack && session.popup == nil)
            Button(
                session.isLoading ? "Stop" : "Reload",
                systemImage: session.isLoading ? "xmark.circle" : "arrow.clockwise"
            ) {
                if session.isLoading { session.stopLoading() } else { session.reload() }
            }
            .labelStyle(.iconOnly)
            .help(session.isLoading ? "Stop" : "Reload")
            trailing()
        }
    }

    /// A page away from its site shows where it is, so a look-alike sign-in
    /// page never hides behind the site's name.
    private var title: String {
        let host = session.visibleHost ?? session.site.name
        if session.popup != nil { return host }
        let isHome = SiteAddress.isSameSite(session.address ?? session.site.address, session.site.address)
        return isHome ? session.site.name : host
    }
}

private struct SessionPage: View {
    @ObservedObject var session: WebSession

    var body: some View {
        ZStack {
            PageBackdrop()
            if let failure = session.failure, session.popup == nil {
                ShelfWidgetEmptyState(
                    "This page didn't open",
                    systemImage: "wifi.exclamationmark",
                    message: failure,
                    action: .init("Try again", systemImage: "arrow.clockwise") { session.reload() }
                )
            } else if let page = session.popup ?? session.page {
                KeyboardArea()
                SitePageView(page: page)
                    .id(ObjectIdentifier(page))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: DroppyRadius.medium, style: .continuous))
        .animation(DroppyAnimation.state, value: session.failure)
    }
}

/// Tells Droppy that a click here is about to be followed by typing, so the
/// notch takes the keyboard. Disabled, because the keys belong to the page:
/// enabled, it would take the cursor out of a text field.
private struct KeyboardArea: View {
    var body: some View {
        Color.clear
            .onDropletKeyPress { _ in .ignored }
            .disabled(true)
    }
}

/// What shows before the first paint of a page.
private struct PageBackdrop: View {
    var body: some View {
        RoundedRectangle(cornerRadius: DroppyRadius.medium, style: .continuous)
            .fill(AdaptiveColors.notchSurfaceCardFill)
    }
}

struct NoSitesView: View {
    let model: HatchModel
    @State private var isAdding = false

    var body: some View {
        ShelfWidgetEmptyState(
            "No sites yet",
            systemImage: "globe",
            message: "Add a site to keep it one move away.",
            action: .init("Add a site", systemImage: "plus") { isAdding = true }
        )
        .dropletPopover(isPresented: $isAdding, acceptsKeyboardInput: true) {
            SiteForm(model: model, editing: nil) { isAdding = false }
        }
    }
}
