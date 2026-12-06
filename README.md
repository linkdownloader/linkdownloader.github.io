# Link Downloader

A free app for **Windows and Mac** that saves videos and music from **YouTube, Instagram, TikTok, Facebook and Pinterest**. Paste a link, choose **Video (MP4)** or **Audio (MP3)**, press Download.

Website: **https://linkdownloader.github.io**

- No ads, no account, no server in the middle: everything runs on your own computer
- Live progress with percentage, speed and time left
- Works with long videos and past live streams
- One-click **Update downloader** when a site changes
- Open source (MIT license) and made of plain-text scripts you can read

## Install

### Windows 10 and 11
Press **Win + R**, enter this line and press **Enter**:

```
powershell -ExecutionPolicy Bypass -Command "irm https://linkdownloader.github.io/install.ps1 | iex"
```

It runs [`docs/install.ps1`](docs/install.ps1), which downloads the zip below and runs its `Install.ps1`. If Python, yt-dlp or FFmpeg are missing, it asks before installing them with winget. Then open **Link Downloader** from your Desktop or Start Menu.

Or install from the zip:

1. Download [`LinkDownloader-Windows.zip`](docs/LinkDownloader-Windows.zip). Right-click it → **Properties** → tick **Unblock** → **OK**.
   Then right-click it → **Extract All**.
2. **Right-click** `Install.ps1` → **Run with PowerShell**. If Python, yt-dlp or FFmpeg are missing, it asks before installing them with winget.
3. Open **Link Downloader** from your Desktop or Start Menu.

The Unblock step is needed because Windows Smart App Control blocks unsigned scripts that carry the "downloaded from the internet" mark. Unblocking removes that mark from this one file; Smart App Control stays on.

### macOS 11 and newer
Open **Terminal**, paste this line and press **Return**:

```
/bin/bash -c "$(curl -fsSL https://linkdownloader.github.io/install.sh)"
```

It runs [`docs/install.sh`](docs/install.sh), which downloads the Mac zip and runs its `Install.command`. It offers to install Homebrew, Python, yt-dlp and FFmpeg if they are missing. Then open **Link Downloader** from Launchpad or Applications.

Or install from the zip:

1. Download [`LinkDownloader-Mac.zip`](docs/LinkDownloader-Mac.zip) and unzip it.
2. **Right-click** `Install.command` → **Open** → **Open**. If Python, yt-dlp or FFmpeg are missing, it asks before installing them with [Homebrew](https://brew.sh).
3. Open **Link Downloader** from `~/Applications` (right-click → Open the first time).

Files are saved to `Downloads/LinkDownloader`.

## How it works

| Path | What it is |
| --- | --- |
| `app/common/linkdl.py` | Local server on `127.0.0.1:8765` that runs yt-dlp and reports progress (Python, both systems) |
| `app/common/index.html` | The app's window |
| `app/windows/` | `Install.ps1`, `Launch.ps1` (opens the window in Edge app mode), `Uninstall.ps1` |
| `app/mac/` | `Install.command` (builds `Link Downloader.app`), `Uninstall.command` |
| `docs/` | The website (GitHub Pages) and the two zips |
| `build.py` | Rebuilds the zips: `python build.py` |

The server answers only its own window on your computer (it needs a matching `Host` and an `X-LinkDL` header, and refuses other websites). On Windows, yt-dlp runs through Python rather than as `yt-dlp.exe`, because Smart App Control blocks the unsigned exe.

## Uninstall

- Windows: open `%LOCALAPPDATA%\LinkDownloader`, right-click **Uninstall.ps1** → **Run with PowerShell**.
- Mac: right-click **Uninstall.command** → **Open**.

Your downloads are kept.

## Please use it responsibly

Download only videos you made or have permission to save, and respect each site's terms and creators' copyright. Private posts cannot be downloaded.

Link Downloader is an independent project and is not affiliated with YouTube, Google, Meta, Instagram, Facebook, TikTok, Pinterest or Apple. It is powered by [yt-dlp](https://github.com/yt-dlp/yt-dlp) and [FFmpeg](https://ffmpeg.org/).
