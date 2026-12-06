# Removes Link Downloader (the app and its shortcuts).
# Your downloaded videos in Downloads\LinkDownloader are NOT deleted.
# Python, yt-dlp and ffmpeg stay installed; remove them from Settings > Apps if you want.

$Dest = Join-Path $env:LOCALAPPDATA 'LinkDownloader'
Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='python.exe' OR Name='pythonw.exe'" |
    Where-Object { $_.CommandLine -match 'LinkDownloader\\(server\.ps1|linkdl\.py)' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

Remove-Item -LiteralPath (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Link Downloader.lnk') -ErrorAction SilentlyContinue
Remove-Item -LiteralPath (Join-Path ([Environment]::GetFolderPath('Programs')) 'Link Downloader.lnk') -ErrorAction SilentlyContinue
Set-Location $env:TEMP
Remove-Item -LiteralPath $Dest -Recurse -Force -ErrorAction SilentlyContinue
Write-Host 'Link Downloader was removed. Your downloads are still in Downloads\LinkDownloader.'
