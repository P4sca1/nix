#!/usr/bin/env bash
# Bump pkgs/claude-desktop to the newest release in Anthropic's apt repository.
#
# Claude's in-app updater is disabled on Linux ("updates via apt"), so the
# "Update available" button does nothing; run this instead and rebuild.
# The apt package index carries version and SHA256, so nothing is downloaded
# here. The index is fetched over HTTPS from the same host that serves the
# .deb; its GPG signature is not checked.
set -euo pipefail

cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"

index_url="https://downloads.claude.ai/claude-desktop/apt/stable/dists/stable/main/binary-amd64/Packages"

# One "version sha256" line per claude-desktop stanza, newest last.
latest=$(
  curl -fsSL "$index_url" |
    awk '
      $1 == "Package:" { pkg = $2; ver = "" }
      $1 == "Version:" { ver = $2 }
      $1 == "SHA256:" && pkg == "claude-desktop" && ver != "" { print ver, $2 }
    ' |
    sort -V |
    tail -n 1
)
read -r version sha256 <<<"$latest"

# These values come from the network and end up in a URL and a file.
if [[ ! $version =~ ^[0-9]+(\.[0-9]+)+$ || ! $sha256 =~ ^[0-9a-f]{64}$ ]]; then
  echo "Unexpected apt index entry: '$latest'" >&2
  exit 1
fi

current=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' source.json)
echo "Current: $current"
echo "Latest:  $version"

if [[ $current == "$version" ]]; then
  echo "Already up to date."
  exit 0
fi

hash=$(nix hash convert --to sri --hash-algo sha256 "$sha256")
printf '{\n  "version": "%s",\n  "hash": "%s"\n}\n' "$version" "$hash" >source.json

echo "Updated source.json to $version. Rebuild to apply."
