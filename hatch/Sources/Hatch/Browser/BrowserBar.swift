//
//  BrowserBar.swift
//  Hatch
//

import DroppyKit
import SwiftUI

/// A field above the page, up only while it is used.
enum BrowserBar: Equatable {
    case address, find
}

struct BrowserBarView: View {
    let model: HatchModel
    let session: WebSession
    let bar: BrowserBar

    @State private var text = ""
    @State private var isMissing = false
    @State private var search: Task<Void, Never>?

    var body: some View {
        HStack(spacing: DroppySpacing.sm) {
            DroppyShelfSearchField(
                bar == .address ? "Search or type an address" : "Find in page",
                text: $text,
                focusesOnAppear: true,
                onSubmit: submit,
                onCancel: close
            )
            if bar == .find {
                if isMissing {
                    Text("Not found")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("Previous", systemImage: "chevron.up") { find(backwards: true) }
                    .labelStyle(.iconOnly)
                    .help("Previous")
                    .disabled(text.isEmpty)
                Button("Next", systemImage: "chevron.down") { find() }
                    .labelStyle(.iconOnly)
                    .help("Next")
                    .disabled(text.isEmpty)
            }
            Button("Done", systemImage: "xmark", action: close)
                .labelStyle(.iconOnly)
                .help("Done")
        }
        .onChange(of: text) { if bar == .find { find(isTyping: true) } }
        .onDisappear { search?.cancel() }
    }

    private func submit() {
        switch bar {
        case .find:
            find()
        case .address:
            guard let url = model.settings.searchEngine.destination(for: text) else { return }
            close()
            model.go(to: url)
        }
    }

    private func find(backwards: Bool = false, isTyping: Bool = false) {
        search?.cancel()
        let words = text
        guard !words.isEmpty else { isMissing = false; return }
        search = Task {
            let found = await session.find(words, backwards: backwards, fromSelection: isTyping)
            if !Task.isCancelled { isMissing = !found }
        }
    }

    private func close() {
        model.showBar(nil)
        session.focusPage()
    }
}
