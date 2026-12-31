//
//  SiteForm.swift
//  Hatch
//

import DroppyKit
import SwiftUI

/// Adds a site, or edits one, in a popover.
struct SiteForm: View {
    /// A popover takes its content's size, so the form brings a width.
    private static let width: CGFloat = 320

    private let model: HatchModel
    private let editing: Site?
    private let onDone: () -> Void

    @State private var address: String
    @State private var name: String
    @State private var layout: SiteLayout
    @State private var profileID: UUID
    @State private var tint: SiteTint?
    @State private var staysAwake: Bool
    @FocusState private var isAddressFocused: Bool

    init(model: HatchModel, editing: Site?, onDone: @escaping () -> Void) {
        self.model = model
        self.editing = editing
        self.onDone = onDone
        _address = State(initialValue: editing?.address.absoluteString ?? "")
        _name = State(initialValue: editing?.name ?? "")
        _layout = State(initialValue: editing?.layout ?? .mobile)
        _profileID = State(initialValue: editing?.profileID ?? SiteProfile.personal.id)
        _tint = State(initialValue: editing?.tint)
        _staysAwake = State(initialValue: editing?.staysAwake ?? false)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DroppySpacing.md) {
            TextField("Address", text: $address, prompt: Text("example.com"))
                .labelsHidden()
                .dropletGlassTextField()
                .focused($isAddressFocused)
                .onSubmit(save)
            TextField("Name", text: $name, prompt: Text(verbatim: url.map(SiteAddress.suggestedName) ?? "Name"))
                .labelsHidden()
                .dropletGlassTextField()
                .onSubmit(save)

            row("Layout") {
                DropletLiquidMenuPicker("Layout", selection: $layout, options: [
                    SettingsPickerOption(id: .mobile, title: "Mobile", icon: "iphone"),
                    SettingsPickerOption(id: .desktop, title: "Desktop", icon: "desktopcomputer"),
                ])
            }
            if model.library.profiles.count > 1 {
                row("Profile") {
                    DropletLiquidMenuPicker("Profile", selection: $profileID, options: model.library.profiles.map {
                        SettingsPickerOption(id: $0.id, title: $0.name, icon: "person.crop.circle.fill")
                    })
                }
            }
            row("Colour") { TintPicker(selection: $tint, suggested: .suggested(for: finalName)) }
            Toggle("Keep loaded in the background", isOn: $staysAwake)
                .toggleStyle(.switch)
                .controlSize(.small)

            HStack {
                Button("Cancel", role: .cancel, action: onDone)
                Spacer()
                if editing == nil {
                    Button("Open once") {
                        guard let url else { return }
                        model.visit(url)
                        onDone()
                    }
                    .disabled(url == nil)
                }
                Button(editing == nil ? "Add" : "Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
            if editing == nil, model.library.isFull {
                Text("You have \(SiteLibrary.siteLimit) sites, the most Hatch keeps.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(DroppySpacing.lg)
        .frame(width: Self.width)
        .onAppear { isAddressFocused = editing == nil }
    }

    private func row(_ title: String, @ViewBuilder control: () -> some View) -> some View {
        HStack {
            Text(verbatim: title)
            Spacer(minLength: DroppySpacing.sm)
            control()
        }
    }

    private var url: URL? { SiteAddress.url(from: address) }

    private var finalName: String {
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? url.map(SiteAddress.suggestedName) ?? "" : typed
    }

    private var canSave: Bool { url != nil && (editing != nil || !model.library.isFull) }

    private func save() {
        guard let url, canSave else { return }
        let site = Site(
            id: editing?.id ?? UUID(),
            name: finalName,
            address: url,
            profileID: profileID,
            layout: layout,
            tint: tint,
            zoom: editing?.zoom ?? 1,
            staysAwake: staysAwake
        )
        if model.save(site), editing == nil { model.select(site.id) }
        onDone()
    }
}

private struct TintPicker: View {
    @Binding var selection: SiteTint?
    let suggested: SiteTint

    var body: some View {
        HStack(spacing: DroppySpacing.xsm) {
            ForEach(SiteTint.allCases, id: \.self) { tint in
                let isChosen = (selection ?? suggested) == tint
                Button { selection = tint } label: {
                    Circle()
                        .fill(tint.color)
                        .frame(width: 18, height: 18)
                        .overlay {
                            if isChosen {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                }
                .buttonStyle(.plain)
                .help(tint.title)
                .accessibilityLabel(Text(verbatim: tint.title))
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
    }
}
