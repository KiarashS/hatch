"""Fills Hatch with sample sites before the preview is drawn.

Runs on GitHub's copy only. The droplet itself ships with no sites.
"""
import pathlib

SOURCES = pathlib.Path("hatch/Sources/Hatch")


def replace(name, old, new):
    path = SOURCES / name
    text = path.read_text()
    assert text.count(old) == 1, f"{name}: expected one match for {old!r}"
    path.write_text(text.replace(old, new))


replace(
    "Browser/HatchModel.swift",
    "library = host.preferences.value(forKey: Keys.library, default: SiteLibrary())",
    """let work = SiteProfile(id: UUID(), name: "Work")
        library = SiteLibrary(sites: [
            Site(name: "Example", address: URL(string: "https://example.com")!, layout: .desktop),
            Site(name: "Wikipedia", address: URL(string: "https://en.m.wikipedia.org")!),
            Site(name: "GitLab", address: URL(string: "https://gitlab.com")!, profileID: work.id),
            Site(name: "A site with a rather long name", address: URL(string: "https://www.swift.org")!),
            Site(name: "MDN", address: URL(string: "https://developer.mozilla.org")!),
        ], profiles: [.personal, work])""",
)
# The form normally opens in a popover, which the preview cannot draw.
replace(
    "Surfaces/HatchSettingsPane.swift",
    """        DropletSettingsPane {
            sites
            opening
            browsing
            profiles
        }""",
    """        VStack {
            SiteForm(model: model, editing: nil) {}
            DropletSettingsPane {
                sites
                opening
                browsing
                profiles
            }
        }""",
)
