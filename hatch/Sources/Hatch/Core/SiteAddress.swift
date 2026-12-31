//
//  SiteAddress.swift
//  Hatch
//

import Foundation

/// Turns what the user typed into an address, and answers the questions the
/// browser asks about one.
enum SiteAddress {
    /// The only schemes Hatch opens as a page of its own accord.
    static func isWeb(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        return !(url.host ?? "").isEmpty
    }

    /// `news.example.com/today`, `https://example.com`, `localhost:3000`.
    /// `nil` for anything that is not a web address, a sentence included.
    static func url(from input: String) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return nil }

        if text.contains("://") {
            guard let url = URL(string: text), isWeb(url), url.user == nil, url.password == nil else { return nil }
            return url
        }
        // `mailto:` and friends have no `//`, and a user name before an `@`
        // is how a link pretends to be another site.
        let authority = text.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        guard !authority.contains("@") else { return nil }
        let pieces = authority.split(separator: ":", omittingEmptySubsequences: false)
        guard pieces.count <= 2, let host = pieces.first, !host.isEmpty else { return nil }
        if pieces.count == 2, Int(pieces[1]) == nil { return nil }

        let isLocal = isLocalHost(String(host))
        guard isLocal || (host.contains(".") && !host.hasPrefix(".") && !host.hasSuffix(".")) else { return nil }
        guard let url = URL(string: (isLocal ? "http://" : "https://") + text), isWeb(url) else { return nil }
        return url
    }

    static func isLocalHost(_ host: String) -> Bool {
        let host = host.lowercased()
        return host == "localhost" || host.hasSuffix(".localhost") || host == "127.0.0.1"
    }

    /// A first name for a site: `mail.example.com` is "Example".
    static func suggestedName(for url: URL) -> String {
        guard let host = url.host?.lowercased(), !host.isEmpty else { return "" }
        if isLocalHost(host) { return "Localhost" }
        // An IP address has no name in it.
        if host.allSatisfy({ $0.isNumber || $0 == "." || $0 == ":" }) { return host }
        let labels = registrableDomain(host).split(separator: ".")
        guard let name = labels.first else { return host }
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    static func isSameSite(_ first: URL?, _ second: URL?) -> Bool {
        guard let first = first?.host?.lowercased(), let second = second?.host?.lowercased() else { return false }
        return registrableDomain(first) == registrableDomain(second)
    }

    /// The part of a host its owner registered. This is a short rule rather
    /// than the public suffix list: it only decides whether a new window
    /// stays in Hatch, never what a page may read.
    static func registrableDomain(_ host: String) -> String {
        let labels = host.split(separator: ".").map(String.init)
        guard labels.count > 2 else { return host }
        let secondLevel: Set<String> = ["co", "com", "net", "org", "gov", "edu", "ac"]
        let takesThree = labels[labels.count - 1].count == 2 && secondLevel.contains(labels[labels.count - 2])
        return labels.suffix(takesThree ? 3 : 2).joined(separator: ".")
    }
}

/// The unread count a site writes into its title: "(3) Inbox", "Inbox (12)",
/// "[2] Chat".
enum SiteBadge {
    static func count(in title: String) -> Int {
        for (open, close) in [("(", ")"), ("[", "]")] {
            var rest = title[...]
            while let start = rest.range(of: open) {
                rest = rest[start.upperBound...]
                guard let end = rest.range(of: close) else { break }
                let inside = rest[..<end.lowerBound].filter { $0 != "," && $0 != "." }
                let digits = inside.hasSuffix("+") ? inside.dropLast() : inside[...]
                // Four digits at most and never a year: "Report (2026)".
                if !digits.isEmpty, digits.count <= 4, digits.allSatisfy({ $0.isASCII && $0.isNumber }),
                   let value = Int(digits), !(1900...2100).contains(value) {
                    return value
                }
            }
        }
        return 0
    }

    static func label(_ count: Int) -> String { count > 99 ? "99+" : String(count) }
}
