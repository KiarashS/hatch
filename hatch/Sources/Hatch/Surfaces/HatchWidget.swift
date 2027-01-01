//
//  HatchWidget.swift
//  Hatch
//

import DroppyKit
import SwiftUI

/// The sites on the shelf. Alone it names them; in a row it shows the first few.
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

    private func tiles(limit: Int, showsNames: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(model.library.sites.prefix(limit)) { site in
                SiteTileButton(model: model, site: site) { open(site) } label: {
                    VStack(spacing: DroppySpacing.xs) {
                        SiteTile(site: site, icon: model.icon(for: site), badge: model.badge(for: site))
                        if showsNames {
                            Text(verbatim: site.name)
                                .font(.system(size: 11))
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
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
