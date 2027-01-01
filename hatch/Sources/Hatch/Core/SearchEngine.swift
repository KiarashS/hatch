//
//  SearchEngine.swift
//  Hatch
//

import Foundation

/// Where words typed into the address field go.
enum SearchEngine: String, Codable, CaseIterable, Sendable {
    case google, duckDuckGo, bing, ecosia

    var title: String {
        switch self {
        case .google: return "Google"
        case .duckDuckGo: return "DuckDuckGo"
        case .bing: return "Bing"
        case .ecosia: return "Ecosia"
        }
    }

    private var address: String {
        switch self {
        case .google: return "https://www.google.com/search"
        case .duckDuckGo: return "https://duckduckgo.com/"
        case .bing: return "https://www.bing.com/search"
        case .ecosia: return "https://www.ecosia.org/search"
        }
    }

    func url(for words: String) -> URL? {
        guard var parts = URLComponents(string: address) else { return nil }
        parts.queryItems = [URLQueryItem(name: "q", value: words)]
        // A plus is a space in a query, and URLComponents leaves it alone.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return parts.url
    }

    /// The address that was typed, or a search for the words that were.
    func destination(for input: String) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return SiteAddress.url(from: text) ?? url(for: text)
    }
}
