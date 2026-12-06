#!/bin/bash
# Link Downloader - one-line installer for macOS 11 and newer.
#   Open Terminal, paste this line, press Return:
#   /bin/bash -c "$(curl -fsSL https://linkdownloader.github.io/install.sh)"
#
# Downloads LinkDownloader-Mac.zip from this website into a temporary folder
# and runs its Install.command (which you can read in the zip or on GitHub).
# Files fetched with curl get no quarantine mark, so Gatekeeper doesn't block them.
set -e

if [ "$(uname)" != "Darwin" ]; then
  echo "This installer is for macOS. On Windows, see https://linkdownloader.github.io"
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "Downloading Link Downloader..."
curl -fsSL "https://linkdownloader.github.io/LinkDownloader-Mac.zip" -o "$TMP/LinkDownloader.zip"
ditto -x -k "$TMP/LinkDownloader.zip" "$TMP"
chmod +x "$TMP/LinkDownloader/Install.command"
"$TMP/LinkDownloader/Install.command"
