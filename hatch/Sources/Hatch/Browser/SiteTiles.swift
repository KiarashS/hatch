//
//  SiteTiles.swift
//  Hatch
//

import DroppyKit
import SwiftUI

extension SiteTint {
    var color: Color {
        switch self {
        case .blue: return .blue
        case .purple: return .purple
        case .pink: return .pink
        case .red: return .red
        case .orange: return .orange
        case .green: return .green
        case .teal: return .teal
        case .indigo: return .indigo
        }
    }

    var title: String {
        switch self {
        case .blue: return "Blue"
        case .purple: return "Purple"
        case .pink: return "Pink"
        case .red: return "Red"
        case .orange: return "Orange"
        case .green: return "Green"
        case .teal: return "Teal"
        case .indigo: return "Indigo"
        }
    }
}

/// A site's square: its first letter on its colour, the selected one filled.
struct SiteTile: View {
    let site: Site
    var isSelected = false
    var badge = 0
    var side: CGFloat = 36

    var body: some View {
        RoundedRectangle(cornerRadius: side * 0.28, style: .continuous)
            .fill(site.tint.color.opacity(isSelected ? 1 : 0.28))
            .frame(width: side, height: side)
            .overlay {
                Text(verbatim: site.monogram)
                    .font(.system(size: side * 0.45, weight: .semibold, design: .rounded))
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.foreground))
            }
            .overlay(alignment: .topTrailing) {
                if badge > 0 { BadgeView(count: badge) }
            }
            .contentShape(Rectangle())
    }
}

private struct BadgeView: View {
    let count: Int

    var body: some View {
        Text(verbatim: SiteBadge.label(count))
            .font(.system(size: 9, weight: .bold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, DroppySpacing.xs)
            .padding(.vertical, 1)
            .background(Capsule().fill(.red))
            .offset(x: 4, y: -3)
    }
}

/// A tile that opens its site, with the site's menu on a secondary click.
struct SiteTileButton<Label: View>: View {
    @ObservedObject var model: HatchModel
    let site: Site
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    @State private var isEditing = false

    var body: some View {
        Button(action: action) { label() }
            .buttonStyle(.plain)
            .help(site.name)
            .accessibilityLabel(Text(verbatim: spokenName))
            .dropletContextMenu(site.name) { SiteMenu.items(for: site, model: model) { isEditing = true } }
            .dropletPopover(isPresented: $isEditing, acceptsKeyboardInput: true) {
                SiteForm(model: model, editing: site) { isEditing = false }
            }
    }

    private var spokenName: String {
        let badge = model.badge(for: site)
        return badge > 0 ? "\(site.name), \(badge) unread" : site.name
    }
}

/// The sites down the side of the browser.
struct SiteRail: View {
    @ObservedObject var model: HatchModel
    @State private var isAdding = false

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: DroppySpacing.sm) {
                ForEach(model.openSites) { site in
                    SiteTileButton(model: model, site: site) { model.select(site.id) } label: {
                        SiteTile(site: site, isSelected: model.selectedID == site.id, badge: model.badge(for: site))
                    }
                    .accessibilityAddTraits(model.selectedID == site.id ? .isSelected : [])
                }
                Button("Add a site", systemImage: "plus") { isAdding = true }
                    .labelStyle(.iconOnly)
                    .help("Add a site")
                    .dropletPopover(isPresented: $isAdding, acceptsKeyboardInput: true) {
                        SiteForm(model: model, editing: nil) { isAdding = false }
                    }
            }
            // Room for the badges, which sit over a tile's corner.
            .padding(.horizontal, 5)
            .padding(.vertical, DroppySpacing.xs)
        }
        .scrollIndicators(.never)
        .fixedSize(horizontal: true, vertical: false)
        .animation(DroppyAnimation.listChange, value: model.openSites)
    }
}

/// Keeps the notch open while the user works somewhere else.
struct StayOpenButton: View {
    @ObservedObject var model: HatchModel

    var body: some View {
        let staysOpen = model.settings.staysOpen
        Button(staysOpen ? "Close on a click outside" : "Keep open", systemImage: staysOpen ? "pin.slash" : "pin") {
            model.change { $0.staysOpen.toggle() }
        }
        .labelStyle(.iconOnly)
        .help(staysOpen ? "Close on a click outside" : "Keep open")
    }
}

/// What can be done with a site, wherever its menu opens.
@MainActor
enum SiteMenu {
    static func items(for site: Site, model: HatchModel, edit: @escaping @MainActor () -> Void) -> [DropletLiquidMenuItem] {
        let isVisitor = model.visitor?.id == site.id
        var items: [DropletLiquidMenuItem] = []
        if isVisitor {
            items.append(DropletLiquidMenuItem(
                title: "Keep this site", systemImage: "plus.circle.fill", isEnabled: !model.library.isFull
            ) { model.keepVisitor() })
        }
        if model.selectedID == site.id, let session = model.selectedSession {
            items.append(DropletLiquidMenuItem(title: "Forward", systemImage: "chevron.right", isEnabled: session.canGoForward) {
                session.goForward()
            })
            items.append(DropletLiquidMenuItem(title: "Go to first page", systemImage: "house.fill") { session.goHome() })
            items.append(DropletLiquidMenuItem(title: "Open in browser", systemImage: "arrow.up.forward.square.fill") {
                model.openExternally(session.address ?? site.address)
            })
            items.append(DropletLiquidMenuItem(title: "Zoom in", systemImage: "plus.magnifyingglass", beginsGroup: true) {
                _ = model.perform(.zoomIn)
            })
            items.append(DropletLiquidMenuItem(title: "Zoom out", systemImage: "minus.magnifyingglass") {
                _ = model.perform(.zoomOut)
            })
        }
        if !isVisitor {
            items.append(DropletLiquidMenuItem(title: "Edit", systemImage: "pencil", beginsGroup: true, action: edit))
            if model.library.sites.first?.id != site.id {
                items.append(DropletLiquidMenuItem(title: "Move up", systemImage: "arrow.up") { model.move(site, by: -1) })
            }
            if model.library.sites.last?.id != site.id {
                items.append(DropletLiquidMenuItem(title: "Move down", systemImage: "arrow.down") { model.move(site, by: 1) })
            }
        }
        items.append(DropletLiquidMenuItem(
            title: isVisitor ? "Close this page" : "Remove",
            systemImage: isVisitor ? "xmark" : "trash.fill",
            beginsGroup: true,
            isDestructive: !isVisitor
        ) {
            if isVisitor { model.remove(site) } else { model.removeAfterAsking(site) }
        })
        return items
    }
}
