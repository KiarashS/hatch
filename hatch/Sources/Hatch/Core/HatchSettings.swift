//
//  HatchSettings.swift
//  Hatch
//

import Foundation

/// How much room a site takes when it opens from the notch.
enum NotchSize: String, Codable, CaseIterable, Sendable {
    case small, medium, large

    /// What to ask Droppy for. Droppy clamps it to the display.
    func size(standard: CGSize, maximum: CGSize) -> CGSize {
        let wanted: CGSize
        switch self {
        case .small: wanted = CGSize(width: 480, height: 460)
        case .medium: wanted = CGSize(width: 680, height: 560)
        case .large: wanted = maximum
        }
        return CGSize(
            width: max(standard.width, min(wanted.width, maximum.width)),
            height: max(standard.height, min(wanted.height, maximum.height))
        )
    }
}

struct HatchSettings: Codable, Equatable, Sendable {
    var notchSize: NotchSize = .medium
    /// Keeps the notch open when the user clicks somewhere else.
    var staysOpen = false

    /// A link that asks for a new window and leaves the site opens in the
    /// default browser.
    var opensNewWindowsInBrowser = true
    var blocksTrackers = false
    var searchEngine = SearchEngine.google
    var showsSiteIcons = true
    /// Pauses what a site plays when it goes out of sight.
    var pausesWhenHidden = false
    /// Minutes a hidden site stays loaded. 0 keeps it loaded.
    var sleepMinutes = 15
    /// Lets an AI app connected to Droppy read the page on screen.
    var allowsReadingPages = false

    static let sleepChoices = [5, 15, 60, 0]

    init() {}

    /// Every key is optional, so a setting added later never discards the
    /// ones already saved.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = HatchSettings()
        func read<Value: Decodable>(_ key: CodingKeys, _ standard: Value) -> Value {
            (try? values.decodeIfPresent(Value.self, forKey: key)) ?? standard
        }
        notchSize = read(.notchSize, fallback.notchSize)
        staysOpen = read(.staysOpen, fallback.staysOpen)
        opensNewWindowsInBrowser = read(.opensNewWindowsInBrowser, fallback.opensNewWindowsInBrowser)
        blocksTrackers = read(.blocksTrackers, fallback.blocksTrackers)
        searchEngine = read(.searchEngine, fallback.searchEngine)
        showsSiteIcons = read(.showsSiteIcons, fallback.showsSiteIcons)
        pausesWhenHidden = read(.pausesWhenHidden, fallback.pausesWhenHidden)
        sleepMinutes = max(0, read(.sleepMinutes, fallback.sleepMinutes))
        allowsReadingPages = read(.allowsReadingPages, fallback.allowsReadingPages)
    }
}
