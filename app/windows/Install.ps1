# Installs Link Downloader for the current user:
#   - copies the app to %LOCALAPPDATA%\LinkDownloader
#   - adds Desktop and Start Menu shortcuts
# Needs: Python with the yt-dlp package, and FFmpeg (offers to install them with winget if missing).

#
# To install: right-click Install.ps1 and choose "Run with PowerShell".

$ErrorActionPreference = 'Stop'
$Src  = Split-Path -Parent $MyInvocation.MyCommand.Path
$Dest = Join-Path $env:LOCALAPPDATA 'LinkDownloader'
Write-Host 'Setting up Link Downloader...'
New-Item -ItemType Directory -Force -Path $Dest | Out-Null
# Files from the internet carry a "downloaded" mark; clear it on this folder only.
Get-ChildItem -LiteralPath $Src -File | Unblock-File -ErrorAction SilentlyContinue

# Stop a running copy (older versions used server.ps1) so its files can be replaced
Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='python.exe' OR Name='pythonw.exe'" |
    Where-Object { $_.CommandLine -match 'LinkDownloader\\(server\.ps1|linkdl\.py)' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Remove-Item -LiteralPath (Join-Path $Dest 'server.ps1') -ErrorAction SilentlyContinue

foreach ($f in 'linkdl.py', 'index.html', 'Launch.ps1', 'Uninstall.ps1', 'app.ico', 'icon.png') {
    Copy-Item -LiteralPath (Join-Path $Src $f) -Destination $Dest -Force
}

$shell = New-Object -ComObject WScript.Shell
$targets = @(
    (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Link Downloader.lnk'),
    (Join-Path ([Environment]::GetFolderPath('Programs')) 'Link Downloader.lnk')
)
foreach ($lnkPath in $targets) {
    $lnk = $shell.CreateShortcut($lnkPath)
    $lnk.TargetPath       = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $lnk.Arguments        = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$Dest\Launch.ps1`""
    $lnk.WorkingDirectory = $Dest
    $lnk.IconLocation     = "$Dest\app.ico,0"
    $lnk.WindowStyle      = 7   # minimized, so no console flash
    $lnk.Description      = 'Download videos from YouTube, Instagram, TikTok, Facebook and Pinterest'
    $lnk.Save()
}

Write-Host "Installed to $Dest" -ForegroundColor Green
Write-Host 'Shortcuts added to your Desktop and Start Menu: "Link Downloader".'

# Check the free tools it needs, and offer to install any that are missing
function Get-Py { Get-ChildItem "$env:LOCALAPPDATA\Programs\Python\Python3*\python.exe" -ErrorAction SilentlyContinue | Select-Object -Last 1 }
function Test-Yt($py) { if (-not $py) { return $false }; & $py.FullName -c "import yt_dlp" 2>$null; $LASTEXITCODE -eq 0 }
function Test-Ff { [bool]((Get-Command ffmpeg -ErrorAction SilentlyContinue) -or
      (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter ffmpeg.exe -ErrorAction SilentlyContinue | Select-Object -First 1)) }

$py = Get-Py; $ytOk = Test-Yt $py; $ffOk = Test-Ff
$missing = @()
if (-not $py)   { $missing += 'Python (python.org, about 30 MB)' }
if (-not $ytOk) { $missing += 'yt-dlp (the open-source downloader, from PyPI)' }
if (-not $ffOk) { $missing += 'FFmpeg (joins video and audio, about 100 MB)' }

if ($missing.Count -gt 0) {
    Write-Host ''
    Write-Host 'Link Downloader needs these free tools, which are not installed yet:' -ForegroundColor Yellow
    $missing | ForEach-Object { Write-Host "  - $_" }
    $winget = Get-Command winget -ErrorAction SilentlyContinue
    if (-not $winget) {
        Write-Host 'winget (App Installer) was not found. Install "App Installer" from the Microsoft Store, then run Install.ps1 again.' -ForegroundColor Red
    } elseif ((Read-Host 'Install them now with winget, Windows'' official installer? (Y/N)') -match '^[Yy]') {
        $wg = @('-e', '--silent', '--scope', 'user', '--accept-source-agreements', '--accept-package-agreements')
        if (-not $py)   { winget install --id Python.Python.3.13 @wg; $py = Get-Py }
        if (-not $ffOk) { winget install --id Gyan.FFmpeg @wg }
        if ($py -and -not (Test-Yt $py)) {
            & $py.FullName -m pip install -U --disable-pip-version-check --no-warn-script-location 'yt-dlp[default]'
        }
        $ytOk = Test-Yt $py; $ffOk = Test-Ff
    }
}
if ($py -and $ytOk -and $ffOk) {
    Write-Host ''
    Write-Host 'All set. Open "Link Downloader" from your Desktop or Start Menu.' -ForegroundColor Green
} else {
    Write-Host ''
    Write-Host 'Some tools are still missing, so downloads will not work yet. Run Install.ps1 again to retry.' -ForegroundColor Yellow
}
if ($Host.Name -eq 'ConsoleHost') { Write-Host ''; Read-Host 'Press Enter to close this window' | Out-Null }
