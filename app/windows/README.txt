LINK DOWNLOADER - free video downloader for Windows 10 and 11
==============================================================

Paste a YouTube, Instagram, TikTok, Facebook or Pinterest link and save it
as a video (MP4) or audio (MP3). Everything runs on your own PC.

SETUP
1. Before extracting: right-click the zip > Properties > tick Unblock > OK.
   (Smart App Control blocks downloaded scripts until you do.)
   Then right-click the zip > Extract All.
2. RIGHT-CLICK Install.ps1 and choose "Run with PowerShell".
   (Not a double-click: that only opens it in Notepad.)
   It installs the app for your user account and adds "Link Downloader"
   to your Desktop and Start Menu. If Python, yt-dlp or FFmpeg are missing,
   it asks before installing them with winget (Windows' official installer).
3. Open "Link Downloader" from your Desktop.

USING IT
- Paste a link, choose Video (MP4) or Audio only (MP3), press Download.
- Files are saved in Downloads\LinkDownloader.
- If a site stops working, press "Update downloader" in the app.
- Website and updates: https://linkdownloader.github.io

REMOVING IT
Run Uninstall.ps1 from %LOCALAPPDATA%\LinkDownloader (right-click >
Run with PowerShell). Your downloaded files are kept.

PLEASE NOTE
- Only download videos you own or have permission to save. Respect each
  site's terms and creators' copyright.
- Private posts cannot be downloaded.
- Link Downloader is not affiliated with YouTube, Google, Meta, Instagram,
  Facebook, TikTok or Pinterest. It uses the open-source yt-dlp project.
