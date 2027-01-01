//
//  HatchWidget.swift
//  Hatch
//

import DroppyKit
import SwiftUI

/// The sites on the shelf. Alone it names them; in a row it shows only their tiles.
struct HatchWidget: View {
    @ObservedObject var model: HatchModel
    /// Opens the browser, on a site or where it was.
    let open: (Site?) -> Void

    @State private var isAdding = false

    var body: some View {
        if model.library.sites.isEmpty {
            NoSitesView(model: model)
        } else {
            DropletWidgetComposition {
                ShelfWidgetScaffold("Hatch", systemImage: "globe") {
                    addButton
                    openButton
                } content: {
                    tiles(limit: 6, showsNames: true)
                }
            } split: {
                ShelfWidgetScaffold("Hatch", systemImage: "globe") {
                    openButton
                } content: {
                    tiles(limit: 4, showsNames: false)
                }
            }
        }
    }

    /// The row hugs its tiles, and scrolls once there are more than fit.
    @ViewBuilder private func tiles(limit: Int, showsNames: Bool) -> some View {
        if model.library.sites.count > limit {
            ScrollView(.horizontal) { row(showsNames: showsNames) }
                .scrollIndicators(.never)
                .droppyScrollEdgeFade(.horizontal)
        } else {
            row(showsNames: showsNames).frame(maxWidth: .infinity)
        }
    }

    private func row(showsNames: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(model.library.sites) { site in
                SiteTileButton(model: model, site: site) { open(site) } label: {
                    VStack(spacing: DroppySpacing.xs) {
                        SiteTile(site: site, icon: model.icon(for: site), badge: model.badge(for: site))
                        if showsNames {
                            Text(verbatim: site.name)
                                .font(.system(size: 11))
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .padding(.horizontal, 2)
                        }
                    }
                    .frame(width: showsNames ? 66 : 48)
                }
            }
        }
        // Room for the badges, which sit over a tile's corner.
        .padding(.top, 3)
    }

    private var addButton: some View {
        Button("Add a site", systemImage: "plus") { isAdding = true }
            .labelStyle(.iconOnly)
            .help("Add a site")
            .dropletPopover(isPresented: $isAdding, acceptsKeyboardInput: true) {
                SiteForm(model: model, editing: nil) { isAdding = false }
            }
    }

    private var openButton: some View {
        Button("Open", systemImage: "arrow.up.left.and.arrow.down.right") { open(nil) }
            .labelStyle(.iconOnly)
            .help("Open")
    }
}
