//
//  TrackerRules.swift
//  Hatch
//
//  A short content rule list for WebKit: well-known advertising and analytics
//  hosts, blocked only when another site loads them. Written for Hatch, not
//  taken from a filter list, and no substitute for a full one.
//

import Foundation

enum TrackerRules {
    /// Raise the number when `hosts` changes, so the compiled list is rebuilt.
    static let identifier = "hatch-trackers-1"

    static let hosts = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com", "google-analytics.com",
        "adnxs.com", "adsrvr.org", "amazon-adsystem.com", "criteo.com", "criteo.net", "outbrain.com",
        "taboola.com", "rubiconproject.com", "pubmatic.com", "openx.net", "casalemedia.com",
        "scorecardresearch.com", "quantserve.com", "hotjar.com", "fullstory.com", "mixpanel.com",
        "bat.bing.com", "ads-twitter.com", "connect.facebook.net",
    ]

    static func json() throws -> String {
        let rules = hosts.map { host in
            Rule(
                trigger: .init(
                    urlFilter: #"^https?://([^/:]+\.)?"# + host.replacingOccurrences(of: ".", with: #"\."#) + "[/:]",
                    loadType: ["third-party"]
                ),
                action: .init(type: "block")
            )
        }
        return String(decoding: try JSONEncoder().encode(rules), as: UTF8.self)
    }

    private struct Rule: Encodable {
        struct Trigger: Encodable {
            let urlFilter: String
            let loadType: [String]
            enum CodingKeys: String, CodingKey {
                case urlFilter = "url-filter"
                case loadType = "load-type"
            }
        }
        struct Action: Encodable { let type: String }
        let trigger: Trigger
        let action: Action
    }
}
