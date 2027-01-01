"""Publishes the droplet that was just built on the repository's Releases page.

Every build of a changed droplet gets its own release. A push that leaves the
hatch/ folder alone builds the same droplet again, so it publishes nothing.

Usage: release.py <build number> <Hatch.droplet.zip> [--dry-run]
"""
import json
import pathlib
import re
import subprocess
import sys


def git(*args):
    return subprocess.run(["git", *args], check=True, capture_output=True, text=True).stdout.strip()


def changelog(version):
    text = pathlib.Path("hatch/CHANGELOG.md").read_text()
    match = re.search(rf"^## \[{re.escape(version)}\][^\n]*\n(.*?)(?=^## |\Z)", text, re.M | re.S)
    if not match or not match.group(1).strip():
        sys.exit(f"error: hatch/CHANGELOG.md has no notes for {version}")
    return match.group(1).strip()


number, package = sys.argv[1], sys.argv[2]
manifest = json.loads(pathlib.Path("hatch/droplet.json").read_text())
version = manifest["version"]
tag = f"v{version}-build.{number}"

tags = git("tag", "--list", "v*-build.*", "--merged", "HEAD", "--sort=-v:refname").splitlines()
previous = max(tags, key=lambda name: int(name.rsplit(".", 1)[1]), default=None)
if previous and not git("diff", "--name-only", previous, "HEAD", "--", "hatch"):
    print(f"The droplet is the same as in {previous}. Nothing to publish.")
    sys.exit()

notes = []
if previous:
    commits = git("log", "--reverse", "--format=- %s", f"{previous}..HEAD", "--", "hatch")
    notes += [f"## Changes since {previous}", "", commits, ""]
notes += [f"## What is in {version}", "", changelog(version), ""]
notes += [
    "## Install", "",
    f"Needs Droppy {manifest['minAppVersion']} or later. Unzip `Hatch.droplet.zip`, then drop `Hatch.droplet` on the "
    "Store page in Droppy, under Local droplets, or in Droppy Playground. "
    "Droppy did not sign this build, so it asks before running it.",
]
body = "\n".join(notes)
print(tag, body, sep="\n\n")
if "--dry-run" not in sys.argv:
    subprocess.run(
        ["gh", "release", "create", tag, package, "--target", git("rev-parse", "HEAD"),
         "--title", f"Hatch {version} (build {number})", "--notes", body, "--latest"],
        check=True,
    )
