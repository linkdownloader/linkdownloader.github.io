#!/bin/bash
# Link Downloader installer for macOS.
# Builds "Link Downloader.app" in ~/Applications and offers to install
# Python, yt-dlp and FFmpeg with Homebrew if they are missing.

cd "$(dirname "$0")" || exit 1
SRC="$(pwd)"
APP="$HOME/Applications/Link Downloader.app"

pause_exit() { echo; read -r -p "Press Enter to close this window. " _; exit "${1:-0}"; }

echo "Setting up Link Downloader..."
echo
# Files from the internet carry a quarantine flag; clear it on this folder only.
xattr -dr com.apple.quarantine "$SRC" 2>/dev/null

# 1. Homebrew (the free, standard Mac package installer)
BREW=""
for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
  if [ -x "$b" ]; then BREW="$b"; break; fi
done
find_brew() {
  BREW=""
  for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$b" ]; then BREW="$b"; return; fi
  done
}
if [ -z "$BREW" ]; then
  echo "Link Downloader needs Homebrew, the free standard Mac package installer"
  echo "(https://brew.sh), to install Python, yt-dlp and FFmpeg."
  read -r -p "Install Homebrew now with its official installer? (y/n) " a
  if [[ "$a" =~ ^[Yy] ]]; then
    echo "Homebrew will ask for your Mac password (typing shows nothing; that's normal)."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" || true
    find_brew
  fi
  if [ -z "$BREW" ]; then
    echo "Homebrew isn't installed, so Link Downloader can't be set up yet."
    echo "Install it from https://brew.sh, then run this installer again."
    pause_exit 1
  fi
fi
eval "$("$BREW" shellenv)"

# 2. The free tools it needs
missing=()
for f in python yt-dlp ffmpeg; do
  "$BREW" list --formula "$f" >/dev/null 2>&1 || missing+=("$f")
done
if [ ${#missing[@]} -gt 0 ]; then
  echo "Link Downloader needs these free tools, which are not installed yet:"
  printf '  - %s\n' "${missing[@]}"
  read -r -p "Install them now with Homebrew? (y/n) " a
  if [[ "$a" =~ ^[Yy] ]]; then
    "$BREW" install "${missing[@]}" || { echo "Homebrew could not install them."; pause_exit 1; }
  else
    echo "Downloads won't work until they're installed. Run the installer again to retry (see https://linkdownloader.github.io)."
  fi
fi

# 3. Build the app bundle
osascript -e 'tell application "Link Downloader" to quit' >/dev/null 2>&1
pkill -f "Link Downloader.app/Contents/Resources/linkdl.py" 2>/dev/null
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$SRC/linkdl.py" "$SRC/index.html" "$SRC/icon.png" "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Link Downloader</string>
  <key>CFBundleDisplayName</key><string>Link Downloader</string>
  <key>CFBundleIdentifier</key><string>io.github.linkdownloader</string>
  <key>CFBundleVersion</key><string>1.1.0</string>
  <key>CFBundleShortVersionString</key><string>1.1.0</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleExecutable</key><string>LinkDownloader</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

cat > "$APP/Contents/MacOS/LinkDownloader" <<'LAUNCH'
#!/bin/bash
# Starts the Link Downloader server (if needed) and opens its window.
R="$(cd "$(dirname "$0")/../Resources" && pwd)"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
URL="http://127.0.0.1:8765/"
ping_app() { curl -s -m 2 -H 'X-LinkDL: 1' "${URL}ping" >/dev/null 2>&1; }
if ! ping_app; then
  PY="$(command -v python3)"
  nohup "$PY" "$R/linkdl.py" --app >"$TMPDIR/linkdownloader.log" 2>&1 &
  for _ in $(seq 1 40); do ping_app && break; sleep 0.25; done
fi
if ! ping_app; then
  osascript -e 'display alert "Link Downloader could not start" message "Run the installer from linkdownloader.github.io again to install Python, yt-dlp and FFmpeg."'
  exit 1
fi
for b in "Google Chrome" "Microsoft Edge" "Brave Browser" "Chromium"; do
  if [ -d "/Applications/$b.app" ]; then
    open -na "$b" --args --app="$URL" --window-size=760,780
    exit 0
  fi
done
open "$URL"
LAUNCH
chmod +x "$APP/Contents/MacOS/LinkDownloader"

# App icon from icon.png
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$SRC/icon.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null 2>&1
  d=$((s * 2))
  sips -z $d $d "$SRC/icon.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null 2>&1
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns" 2>/dev/null
touch "$APP"

echo
echo "Installed: $APP"
if [ ${#missing[@]} -eq 0 ] || "$BREW" list --formula yt-dlp >/dev/null 2>&1; then
  echo "All set. Open Link Downloader from your Applications folder (or Launchpad / Spotlight)."
  open -R "$APP"
fi
pause_exit 0
