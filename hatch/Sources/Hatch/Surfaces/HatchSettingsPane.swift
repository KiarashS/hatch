//
//  HatchSettingsPane.swift
//  Hatch
//

import AppKit
import DroppyKit
import SwiftUI
import UniformTypeIdentifiers

struct HatchSettingsPane: View {
    @ObservedObject var model: HatchModel
    let openShortcuts: () -> Void

    @State private var isAddingSite = false
    @State private var newProfile = ""
    @State private var fileNote = ""

    var body: some View {
        DropletSettingsPane {
            sites
            opening
            browsing
            profiles
        }
    }

    // MARK: Sites

    private var sites: some View {
        DropletSettingsSection {
            settingsSectionHeader("Sites")
        } content: {
            DropletSettingsCard {
                ForEach(model.library.sites) { SiteRow(model: model, site: $0) }
                DropletControlRow(title: model.library.sites.isEmpty ? "No sites yet" : "Another site") {
                    Button("Add a site", systemImage: "plus") { isAddingSite = true }
                        .disabled(model.library.isFull)
                        .dropletPopover(isPresented: $isAddingSite, acceptsKeyboardInput: true) {
                            SiteForm(model: model, editing: nil) { isAddingSite = false }
                        }
                }
                DropletControlRow(
                    title: fileNote.isEmpty ? "Site list" : fileNote,
                    infoTip: "A file with your sites and profile names. It holds no logins."
                ) {
                    Button("Import", action: importSites)
                    Button("Export", action: exportSites)
                        .disabled(model.library.sites.isEmpty)
                }
            }
        }
    }

    // MARK: Where it opens

    private var opening: some View {
        DropletSettingsSection {
            settingsSectionHeader("Opening")
        } content: {
            DropletSettingsCard {
                DropletControlRow(title: "Keyboard shortcut") {
                    Button("Set in Shortcuts", action: openShortcuts)
                }
                notchRow
                DropletToggleRow(
                    title: "Keep open",
                    subtitle: "A click outside no longer closes a site. Close it with its close button or your shortcut.",
                    isOn: setting(\.staysOpen)
                )
            }
        }
    }

    private var notchRow: some View {
        DropletControlRow(title: "Size in the notch") {
            DropletLiquidMenuPicker("Size in the notch", selection: setting(\.notchSize), options: [
                SettingsPickerOption(id: .small, title: "Small", icon: "s.square.fill"),
                SettingsPickerOption(id: .medium, title: "Medium", icon: "m.square.fill"),
                SettingsPickerOption(id: .large, title: "Large", icon: "l.square.fill"),
            ])
        }
    }

    // MARK: Browsing

    private var browsing: some View {
        DropletSettingsSection {
            settingsSectionHeader("Browsing")
        } content: {
            DropletSettingsCard {
                DropletControlRow(
                    title: "Put hidden sites to sleep",
                    infoTip: "Frees their memory and stops their unread counts. A site can opt out."
                ) {
                    DropletLiquidMenuPicker(
                        "Put hidden sites to sleep",
                        selection: setting(\.sleepMinutes),
                        options: HatchSettings.sleepChoices.map {
                            SettingsPickerOption(id: $0, title: Self.sleepTitle($0), icon: $0 == 0 ? "sun.max.fill" : "moon.fill")
                        }
                    )
                }
                DropletControlRow(title: "Search with") {
                    DropletLiquidMenuPicker(
                        "Search with",
                        selection: setting(\.searchEngine),
                        options: SearchEngine.allCases.map {
                            SettingsPickerOption(id: $0, title: $0.title, icon: "magnifyingglass")
                        }
                    )
                }
                DropletToggleRow(
                    title: "Show site icons",
                    subtitle: "Fetched from a site when you open it.",
                    isOn: setting(\.showsSiteIcons)
                )
                DropletToggleRow(
                    title: "Pause sound and video when hidden",
                    subtitle: "Off, music goes on playing after you close Hatch.",
                    isOn: setting(\.pausesWhenHidden)
                )
                DropletToggleRow(
                    title: "Open new windows in the browser",
                    subtitle: "A link to another site opens in your default browser.",
                    isOn: setting(\.opensNewWindowsInBrowser)
                )
                DropletToggleRow(
                    title: "Block common trackers",
                    subtitle: "A short list of tracking hosts, not a full ad blocker.",
                    isOn: setting(\.blocksTrackers)
                )
                DropletToggleRow(
                    title: "Let AI apps read the open page",
                    subtitle: "For apps you connected to Droppy's MCP server.",
                    isOn: setting(\.allowsReadingPages)
                )
            }
        }
    }

    private static func sleepTitle(_ minutes: Int) -> String {
        switch minutes {
        case 0: return "Never"
        case 60: return "After 1 hour"
        default: return "After \(minutes) minutes"
        }
    }

    // MARK: Profiles

    private var profiles: some View {
        DropletSettingsSection {
            settingsSectionHeader("Profiles")
        } content: {
            DropletSettingsCard {
                ForEach(model.library.profiles) { profile in
                    DropletControlRow(title: profile.name) {
                        DropletOptionsButton("Options for \(profile.name)") { profileMenu(profile) }
                    }
                }
                DropletControlRow(title: "New profile", infoTip: "Keeps its own logins, so one site can hold two accounts.") {
                    TextField("Name", text: $newProfile, prompt: Text("Name"))
                        .labelsHidden()
                        .dropletGlassTextField()
                        .onSubmit(addProfile)
                    Button("Add", action: addProfile)
                        .disabled(newProfile.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func addProfile() {
        if model.addProfile(named: newProfile) != nil { newProfile = "" }
    }

    private func profileMenu(_ profile: SiteProfile) -> [DropletLiquidMenuItem] {
        var items = [
            DropletLiquidMenuItem(title: "Clear logins and data", systemImage: "eraser.fill", isDestructive: true) {
                confirm(
                    "Clear the data in \(profile.name)?",
                    "You are signed out of every site in this profile.",
                    action: "Clear", symbol: "eraser.fill"
                ) { await model.eraseData(of: profile) }
            }
        ]
        if profile.id != SiteProfile.personal.id {
            items.append(DropletLiquidMenuItem(title: "Remove", systemImage: "trash.fill", isDestructive: true) {
                confirm(
                    "Remove \(profile.name)?",
                    "Its logins and data are erased, and its sites move to Personal.",
                    action: "Remove", symbol: "trash.fill"
                ) { await model.removeProfile(profile) }
            })
        }
        return items
    }

    private func confirm(
        _ title: String, _ message: String, action: String, symbol: String,
        then work: @escaping @MainActor () async -> Void
    ) {
        Task {
            let isSure = await DropletConfirmationDialog.confirm(
                title: title, message: message, confirmTitle: action, symbol: symbol, isDestructive: true
            )
            if isSure { await work() }
        }
    }

    // MARK: Files

    private func exportSites() {
        Task {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.json]
            panel.nameFieldStringValue = "Hatch sites.json"
            guard await panel.begin() == .OK, let url = panel.url else { return }
            do {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                try encoder.encode(model.library).write(to: url, options: .atomic)
                fileNote = "Exported"
            } catch {
                fileNote = "The file could not be saved"
            }
        }
    }

    private func importSites() {
        Task {
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.json]
            guard await panel.begin() == .OK, let url = panel.url else { return }
            guard let data = try? Data(contentsOf: url),
                  let library = try? JSONDecoder().decode(SiteLibrary.self, from: data) else {
                fileNote = "That file has no sites in it"
                return
            }
            let added = model.merge(library)
            fileNote = added == 1 ? "Added 1 site" : "Added \(added) sites"
        }
    }

    private func setting<Value>(_ key: WritableKeyPath<HatchSettings, Value>) -> Binding<Value> {
        Binding(
            get: { model.settings[keyPath: key] },
            set: { value in model.change { $0[keyPath: key] = value } }
        )
    }
}

private struct SiteRow: View {
    @ObservedObject var model: HatchModel
    let site: Site
    @State private var isEditing = false

    var body: some View {
        DropletControlRow(title: site.name, infoTip: site.address.absoluteString) {
            DropletOptionsButton("Options for \(site.name)") { SiteMenu.items(for: site, model: model) { isEditing = true } }
                .dropletPopover(isPresented: $isEditing, acceptsKeyboardInput: true) {
                    SiteForm(model: model, editing: site) { isEditing = false }
                }
        }
    }
}
