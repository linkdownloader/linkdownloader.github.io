# Link Downloader

A free Windows app that saves videos and music from **YouTube, Instagram, TikTok, Facebook and Pinterest**. Paste a link, choose **Video (MP4)** or **Audio (MP3)**, press Download.

- No ads, no account, no website in the middle: everything runs on your own PC
- Live progress with percentage, speed and time left
- Works with long videos and past live streams
- One-click **Update downloader** when a site changes
- Open source (MIT license) and made of plain-text scripts you can read

## Download

Get **LinkDownloader.zip** from the website (the GitHub Pages link for this repository), or from [`docs/LinkDownloader.zip`](docs/LinkDownloader.zip).

## Install (Windows 10 and 11)

1. Right-click `LinkDownloader.zip` and choose **Extract All**.
2. Double-click **Setup.bat**.
   It installs the app for your Windows account and adds **Link Downloader** to your Desktop and Start Menu.
   If Python, yt-dlp or FFmpeg are missing, it asks before installing them with winget, Windows' official installer.
3. Open **Link Downloader** from your Desktop.

If Windows shows *"Windows protected your PC"*, choose **More info → Run anyway**. The app is free and has no paid code-signing certificate.

Files are saved to `Downloads\LinkDownloader`.

## How it works

| File | What it does |
| --- | --- |
| `app/Setup.bat` | Runs the installer |
| `app/Install.ps1` | Copies the app to `%LOCALAPPDATA%\LinkDownloader`, adds shortcuts, offers to install missing tools |
| `app/Launch.ps1` | Starts the app and opens its window (Microsoft Edge app mode) |
| `app/server.ps1` | Small local server on `localhost:8765` that runs yt-dlp and reports progress |
| `app/index.html` | The app's window |
| `app/Uninstall.ps1` | Removes the app and shortcuts; keeps your downloads |

yt-dlp runs through Python rather than as `yt-dlp.exe`, because Windows Smart App Control blocks the unsigned exe. The local server only answers requests from the app's own window.

## Uninstall

Open `%LOCALAPPDATA%\LinkDownloader`, right-click **Uninstall.ps1** and choose **Run with PowerShell**.

## Please use it responsibly

Download only videos you made or have permission to save, and respect each site's terms and creators' copyright. Private posts cannot be downloaded.

Link Downloader is an independent project and is not affiliated with YouTube, Google, Meta, Instagram, Facebook, TikTok or Pinterest. It is powered by [yt-dlp](https://github.com/yt-dlp/yt-dlp) and [FFmpeg](https://ffmpeg.org/).
