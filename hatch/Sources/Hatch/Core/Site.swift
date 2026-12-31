//
//  Site.swift
//  Hatch
//
//  What the user saves: sites, the profiles that keep their logins apart, and
//  the settings. Plain values, so they can be stored, exported and tested
//  without a web view.
//

import Foundation

/// Which layout a site is asked for.
enum SiteLayout: String, Codable, CaseIterable, Sendable {
    case mobile
    case desktop
}

/// The colour of a site's tile. The site's own icon is never fetched: nothing
/// is requested from a site before the user opens it.
enum SiteTint: String, Codable, CaseIterable, Sendable {
    case blue, purple, pink, red, orange, green, teal, indigo

    /// A steady first colour for a new site, so two sites rarely match.
    static func suggested(for name: String) -> SiteTint {
        let sum = name.lowercased().unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return allCases[sum % allCases.count]
    }
}

struct Site: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    var name: String
    var address: URL
    var profileID: UUID
    var layout: SiteLayout
    var tint: SiteTint
    /// Page zoom, 1 is 100%.
    var zoom: Double
    /// Never put to sleep, for a site whose title carries an unread count.
    var staysAwake: Bool

    init(
        id: UUID = UUID(),
        name: String,
        address: URL,
        profileID: UUID = SiteProfile.personal.id,
        layout: SiteLayout = .mobile,
        tint: SiteTint? = nil,
        zoom: Double = 1,
        staysAwake: Bool = false
    ) {
        self.id = id
        self.name = name
        self.address = address
        self.profileID = profileID
        self.layout = layout
        self.tint = tint ?? .suggested(for: name)
        self.zoom = Self.clampedZoom(zoom)
        self.staysAwake = staysAwake
    }

    static func clampedZoom(_ value: Double) -> Double {
        guard value.isFinite else { return 1 }
        return min(max(value, 0.5), 2)
    }

    /// The letter on the tile.
    var monogram: String {
        name.first { $0.isLetter || $0.isNumber }.map { String($0).uppercased() } ?? "•"
    }
}

/// A separate set of cookies, logins and site storage.
struct SiteProfile: Codable, Identifiable, Equatable, Sendable {
    /// Also names the profile's data store on disk, so it never changes.
    let id: UUID
    var name: String

    /// The profile every install starts with. A fixed id of Hatch's own, so
    /// its data never mixes with Droppy's or another droplet's default store.
    static let personal = SiteProfile(
        id: UUID(uuid: (0x5A, 0x17, 0xE1, 0xE7, 0x0B, 0x1D, 0x4C, 0x2A, 0x9E, 0x51, 0x3D, 0x7C, 0x20, 0x26, 0x12, 0x28)),
        name: "Personal"
    )
}

/// Everything the user saved, and the only thing Export writes.
struct SiteLibrary: Codable, Equatable, Sendable {
    static let siteLimit = 40

    private(set) var sites: [Site] = []
    private(set) var profiles: [SiteProfile] = [.personal]

    init() {}

    init(sites: [Site], profiles: [SiteProfile]) {
        self.sites = sites
        self.profiles = profiles
        repair()
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sites = try container.decodeIfPresent([Site].self, forKey: .sites) ?? []
        profiles = try container.decodeIfPresent([SiteProfile].self, forKey: .profiles) ?? []
        repair()
    }

    /// A stored or imported library can name a profile it does not hold,
    /// repeat an id, or carry an address no browser should open.
    private mutating func repair() {
        var seenProfiles = Set<UUID>()
        profiles = profiles.filter { seenProfiles.insert($0.id).inserted }
        if !seenProfiles.contains(SiteProfile.personal.id) {
            profiles.insert(.personal, at: 0)
            seenProfiles.insert(SiteProfile.personal.id)
        }
        var seenSites = Set<UUID>()
        sites = sites
            .filter { SiteAddress.isWeb($0.address) && seenSites.insert($0.id).inserted }
            .prefix(Self.siteLimit)
            .map { site in
                var site = site
                site.zoom = Site.clampedZoom(site.zoom)
                if !seenProfiles.contains(site.profileID) { site.profileID = SiteProfile.personal.id }
                return site
            }
    }

    var isFull: Bool { sites.count >= Self.siteLimit }

    func site(_ id: UUID?) -> Site? { sites.first { $0.id == id } }

    func profile(_ id: UUID) -> SiteProfile { profiles.first { $0.id == id } ?? .personal }

    /// Adds a site, or replaces the one with the same id in place.
    @discardableResult
    mutating func save(_ site: Site) -> Bool {
        guard SiteAddress.isWeb(site.address) else { return false }
        if let index = sites.firstIndex(where: { $0.id == site.id }) {
            sites[index] = site
            return true
        }
        guard !isFull else { return false }
        sites.append(site)
        return true
    }

    mutating func removeSite(_ id: UUID) { sites.removeAll { $0.id == id } }

    /// Moves a site by `offset` places, stopping at either end.
    mutating func moveSite(_ id: UUID, by offset: Int) {
        guard let from = sites.firstIndex(where: { $0.id == id }) else { return }
        let to = min(max(from + offset, 0), sites.count - 1)
        guard to != from else { return }
        sites.insert(sites.remove(at: from), at: to)
    }

    @discardableResult
    mutating func addProfile(named name: String) -> SiteProfile? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !profiles.contains(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) else { return nil }
        let profile = SiteProfile(id: UUID(), name: trimmed)
        profiles.append(profile)
        return profile
    }

    /// Removes a profile; its sites move to Personal. Personal stays.
    mutating func removeProfile(_ id: UUID) {
        guard id != SiteProfile.personal.id else { return }
        profiles.removeAll { $0.id == id }
        for index in sites.indices where sites[index].profileID == id {
            sites[index].profileID = SiteProfile.personal.id
        }
    }

    /// Merges an exported library: what is here stays, a site already saved
    /// under the same address and profile is not added twice.
    mutating func merge(_ other: SiteLibrary) -> Int {
        for profile in other.profiles where !profiles.contains(where: { $0.id == profile.id }) {
            profiles.append(profile)
        }
        var added = 0
        for site in other.sites {
            let isKnown = sites.contains {
                $0.id == site.id || ($0.address == site.address && $0.profileID == site.profileID)
            }
            if !isKnown, save(site) { added += 1 }
        }
        return added
    }
}
