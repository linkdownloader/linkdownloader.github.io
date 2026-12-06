# Link Downloader - one-line installer for Windows 10 and 11.
#   Press Win + R, enter the line below, press Enter:
#   powershell -ExecutionPolicy Bypass -Command "irm https://linkdownloader.github.io/install.ps1 | iex"
#
# Downloads LinkDownloader-Windows.zip from this website into a temporary
# folder and runs its Install.ps1 (which you can read in the zip or on GitHub).

$ErrorActionPreference = 'Stop'
$Host.UI.RawUI.WindowTitle = 'Link Downloader setup'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'

$tmp = Join-Path $env:TEMP ('LinkDownloader-setup-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
    Write-Host 'Downloading Link Downloader...'
    Invoke-WebRequest 'https://linkdownloader.github.io/LinkDownloader-Windows.zip' -OutFile "$tmp\LinkDownloader.zip" -UseBasicParsing
    Expand-Archive -LiteralPath "$tmp\LinkDownloader.zip" -DestinationPath $tmp
    & "$tmp\LinkDownloader\Install.ps1"
} catch {
    Write-Host ''
    Write-Host "Setup failed: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host 'Check your internet connection and try again.'
    Read-Host 'Press Enter to close this window' | Out-Null
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
