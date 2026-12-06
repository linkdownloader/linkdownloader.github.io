#!/bin/bash
# Removes Link Downloader. Your downloads in Downloads/LinkDownloader are kept.
# Python, yt-dlp and FFmpeg stay installed (remove them with: brew uninstall yt-dlp ffmpeg).
pkill -f "Link Downloader.app/Contents/Resources/linkdl.py" 2>/dev/null
rm -rf "$HOME/Applications/Link Downloader.app"
echo "Link Downloader was removed. Your downloads are still in Downloads/LinkDownloader."
read -r -p "Press Enter to close this window. " _
