# Opens Link Downloader in its own app window (starts the background server if needed).
$AppDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$Url    = 'http://127.0.0.1:8765/'

function Test-Server {
    try { (Invoke-WebRequest "$($Url)ping" -Headers @{ 'X-LinkDL' = '1' } -UseBasicParsing -TimeoutSec 2).StatusCode -eq 200 }
    catch { $false }
}

if (-not (Test-Server)) {
    $py = Get-ChildItem "$env:LOCALAPPDATA\Programs\Python\Python3*\pythonw.exe" -ErrorAction SilentlyContinue |
          Sort-Object FullName -Descending | Select-Object -First 1
    if ($py) {
        Start-Process -FilePath $py.FullName -ArgumentList @("`"$(Join-Path $AppDir 'linkdl.py')`"", '--app') -WorkingDirectory $AppDir -WindowStyle Hidden
        for ($i = 0; $i -lt 40 -and -not (Test-Server); $i++) { Start-Sleep -Milliseconds 500 }
    }
    if (-not (Test-Server)) {
        Add-Type -AssemblyName PresentationFramework
        [System.Windows.MessageBox]::Show("Link Downloader couldn't start.`n`nMake sure Python and yt-dlp are installed: right-click Install.ps1 > Run with PowerShell again.", 'Link Downloader') | Out-Null
        exit 1
    }
}

$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
          "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($edge) { Start-Process $edge -ArgumentList "--app=$Url", '--window-size=760,780' }
else { Start-Process $Url }
