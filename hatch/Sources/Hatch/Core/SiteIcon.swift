//
//  SiteIcon.swift
//  Hatch
//

import Foundation

/// An icon a page names in its head.
struct SiteIconLink: Codable, Equatable, Sendable {
    var rel: String
    var href: String
    var sizes: String
    var type: String
}

enum SiteIcon {
    /// Every icon the page names, as JSON, for `JSONDecoder`.
    static let script = """
    JSON.stringify(Array.from(document.querySelectorAll('link[rel][href]'))
        .filter(link => /(^|\\s)(icon|apple-touch-icon(-precomposed)?)(\\s|$)/i.test(link.rel))
        .slice(0, 20)
        .map(link => ({rel: link.rel, href: link.href, sizes: link.getAttribute('sizes') || '', type: link.type || ''})))
    """

    /// The addresses to try, best first: the home screen icon fills a tile, the
    /// largest tab icon comes next, and most servers still have a favicon.ico.
    static func candidates(from links: [SiteIconLink], page: URL) -> [URL] {
        let ranked = links
            .filter { !$0.type.lowercased().contains("svg") && !$0.href.lowercased().hasSuffix(".svg") }
            .map { (link: $0, score: score($0)) }
            .sorted { $0.score > $1.score }
            .compactMap { URL(string: $0.link.href) }
        let fallback = URL(string: "/favicon.ico", relativeTo: page)?.absoluteURL
        var seen = Set<URL>()
        let all = (ranked + (fallback.map { [$0] } ?? [])).filter { SiteAddress.isWeb($0) && seen.insert($0).inserted }
        return Array(all.prefix(3)) + (all.count > 3 ? [all[all.count - 1]] : [])
    }

    private static func score(_ link: SiteIconLink) -> Int {
        let side = link.sizes.lowercased().split(separator: " ")
            .compactMap { $0.split(separator: "x").first.flatMap { Int($0) } }.max() ?? 0
        let isTouchIcon = link.rel.lowercased().contains("apple-touch-icon")
        // A touch icon is 180 points unless it says otherwise.
        return isTouchIcon ? 10_000 + (side == 0 ? 180 : min(side, 512)) : min(side, 512)
    }
}
