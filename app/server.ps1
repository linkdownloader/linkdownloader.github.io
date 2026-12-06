# Link Downloader - local server
# Paste a YouTube / Instagram / TikTok / Facebook / Pinterest link, get the file.
# Runs only on this PC (http://localhost:8765). Uses yt-dlp + ffmpeg.

$ErrorActionPreference = 'Stop'
$Port      = 8765
$AppDir    = Split-Path -Parent $MyInvocation.MyCommand.Path
$OutDir    = Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Downloads\LinkDownloader'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

function Find-Tool($name) {
    $cmd = Get-Command $name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $link = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Links\$name.exe"
    if (Test-Path $link) { return $link }
    $local = Join-Path $AppDir "$name.exe"
    if (Test-Path $local) { return $local }
    $pkg = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "$name.exe" -ErrorAction SilentlyContinue |
           Select-Object -First 1
    if ($pkg) { return $pkg.FullName }
    return $null
}

# Prefer yt-dlp as a Python module (works with Windows Smart App Control,
# which blocks the unsigned yt-dlp.exe); fall back to yt-dlp.exe.
$YtDlp = $null; $YtPrefix = @()
$pythons = @(Get-ChildItem "$env:LOCALAPPDATA\Programs\Python\Python3*\python.exe" -ErrorAction SilentlyContinue |
             Sort-Object FullName -Descending | ForEach-Object FullName)
$pyCmd = Get-Command python -ErrorAction SilentlyContinue
if ($pyCmd -and $pyCmd.Source -notmatch 'WindowsApps') { $pythons += $pyCmd.Source }
foreach ($py in $pythons) {
    & $py -c "import yt_dlp" 2>$null
    if ($LASTEXITCODE -eq 0) { $YtDlp = $py; $YtPrefix = @('-m', 'yt_dlp'); break }
}
if (-not $YtDlp) {
    $exe = Find-Tool 'yt-dlp'
    if ($exe) { try { & $exe --version | Out-Null; $YtDlp = $exe } catch {} }
}
if (-not $YtDlp) {
    Write-Host "yt-dlp is not available. Install Python, then run:  python -m pip install -U yt-dlp" -ForegroundColor Red
    Read-Host "Press Enter to exit"; exit 1
}
Write-Host "Using: $YtDlp $YtPrefix"
$Ffmpeg = Find-Tool 'ffmpeg'

$Allowed = 'youtube\.com|youtu\.be|instagram\.com|tiktok\.com|facebook\.com|fb\.watch|fb\.com|pinterest\.[a-z.]+|pin\.it'

function Send-Response($ctx, [int]$code, [string]$type, [byte[]]$bytes) {
    $ctx.Response.StatusCode = $code
    $ctx.Response.ContentType = $type
    $ctx.Response.ContentLength64 = $bytes.Length
    $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $ctx.Response.OutputStream.Close()
}
function Send-Json($ctx, [int]$code, $obj) {
    $json = $obj | ConvertTo-Json -Compress
    Send-Response $ctx $code 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes($json))
}

# Each download runs as its own background process; the page polls /progress.
$Jobs   = @{}
$JobDir = Join-Path $env:TEMP 'LinkDownloader-jobs'
New-Item -ItemType Directory -Force -Path $JobDir | Out-Null

function Read-Shared([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { return '' }
    $fs = New-Object IO.FileStream($path, 'Open', 'Read', 'ReadWrite')
    try { (New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8)).ReadToEnd() } finally { $fs.Close() }
}

function Start-DownloadJob([string]$url, [string]$mode) {
    $id   = [guid]::NewGuid().ToString('N').Substring(0, 12)
    $log  = Join-Path $JobDir "$id.out.txt"
    $err  = Join-Path $JobDir "$id.err.txt"
    $done = Join-Path $JobDir "$id.path.txt"
    $ytArgs = $YtPrefix + @('--no-playlist', '--restrict-filenames', '--newline',
              '--progress-template', 'download:PROG %(progress._percent_str)s|%(progress._speed_str)s|%(progress._eta_str)s|%(progress._downloaded_bytes_str)s|%(progress._total_bytes_str)s|%(progress._total_bytes_estimate_str)s',
              '-o', (Join-Path $OutDir '%(title).80B [%(id)s].%(ext)s'),
              '--print-to-file', 'title', (Join-Path $JobDir "$id.title.txt"),
              '--print-to-file', 'after_move:filepath', $done)
    if ($Ffmpeg) { $ytArgs += @('--ffmpeg-location', $Ffmpeg) }
    if ($mode -eq 'audio') {
        $ytArgs += @('-x', '--audio-format', 'mp3', '--audio-quality', '0')
    } else {
        $ytArgs += @('-f', 'bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/bv*+ba/b', '--merge-output-format', 'mp4', '-N', '4')
    }
    $ytArgs += $url
    $argLine = ($ytArgs | ForEach-Object { '"' + ($_ -replace '"', '\"') + '"' }) -join ' '
    $env:PYTHONIOENCODING = 'utf-8'
    $p = Start-Process -FilePath $YtDlp -ArgumentList $argLine -PassThru -WindowStyle Hidden `
                       -RedirectStandardOutput $log -RedirectStandardError $err
    $null = $p.Handle   # keep a handle so ExitCode is available later
    $Jobs[$id] = @{ proc = $p; log = $log; err = $err; done = $done; mode = $mode; id = $id }
    return $id
}

function Get-JobStatus([string]$id) {
    $j = $Jobs[$id]
    if (-not $j) { return @{ state = 'error'; error = 'Unknown download.' } }
    $out   = Read-Shared $j.log
    $lines = $out -split "`r?`n" | Where-Object { $_.Trim() }
    $titleFile = Join-Path $JobDir "$id.title.txt"
    $title = ((Read-Shared $titleFile) -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1)

    $parts = @($lines | Where-Object { $_ -match '^\[download\] (Destination:|.*has already been downloaded)' }).Count
    $stage = 'Starting…'
    if ($parts -ge 1) {
        if ($j.mode -eq 'audio') { $stage = 'Downloading audio' }
        elseif ($parts -eq 1) { $stage = 'Downloading video' }
        else { $stage = 'Downloading audio' }
    }
    $last = $lines | Select-Object -Last 1
    if ($last -match '^\[Merger\]') { $stage = 'Joining video and audio' }
    elseif ($last -match '^\[ExtractAudio\]') { $stage = 'Converting to MP3' }
    elseif ($last -match 'has already been downloaded') { $stage = 'Already downloaded' }

    $pct = $null; $speed = ''; $eta = ''; $got = ''; $total = ''
    $prog = $lines | Where-Object { $_ -like 'PROG *' } | Select-Object -Last 1
    if ($prog) {
        $f = ($prog.Substring(5)) -split '\|'
        $n = ($f[0] -replace '[^\d.]', '')
        if ($n) { $pct = [math]::Round([double]$n, 1) }
        $speed = $f[1].Trim(); $eta = $f[2].Trim(); $got = $f[3].Trim()
        $total = $f[4].Trim(); if ($total -match '^N/?A$' -and $f.Count -gt 5) { $total = $f[5].Trim() }
        foreach ($v in 'speed','eta','got','total') {
            if ((Get-Variable $v -ValueOnly) -match '^N/?A$|Unknown') { Set-Variable $v '' }
        }
    }

    $status = @{ state = 'running'; stage = $stage; part = $parts; percent = $pct; speed = $speed;
                 eta = $eta; downloaded = $got; total = $total; title = "$title" }
    if ($j.proc.HasExited) {
        $file = ((Read-Shared $j.done) -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 1)
        if ($file) { $file = $file.Trim() }
        if ($j.proc.ExitCode -eq 0 -and $file -and (Test-Path -LiteralPath $file)) {
            $status.state = 'done'; $status.percent = 100; $status.stage = 'Done'
            $status.file = Split-Path -Leaf $file
        } else {
            $msg = ((Read-Shared $j.err) -split "`r?`n" | Where-Object { $_ -match 'ERROR' } | Select-Object -Last 1)
            if (-not $msg) { $msg = 'Download failed.' }
            $status.state = 'error'; $status.error = ($msg -replace '^ERROR:\s*', '')
        }
    }
    return $status
}

function Get-SavedFile($ctx) {
    $name = [IO.Path]::GetFileName("$($ctx.Request.QueryString['name'])")
    if (-not $name) { return $null }
    $full = Join-Path $OutDir $name
    if (Test-Path -LiteralPath $full -PathType Leaf) { return $full }
    return $null
}
function Get-YtVersion { try { (& $YtDlp @YtPrefix --version 2>$null | Select-Object -First 1) } catch { '' } }

$AppMode   = $env:LINKDL_APP -eq '1'      # started from the app shortcut: quit when the window closes
$IdleLimit = 40                            # seconds without a heartbeat before quitting (app mode)
$LastSeen  = Get-Date

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$Port/")
$listener.Start()
Write-Host "Link Downloader running at http://localhost:$Port/" -ForegroundColor Green
Write-Host "Files are saved to: $OutDir"
if (-not $AppMode -and $env:LINKDL_NO_BROWSER -ne '1') { Start-Process "http://localhost:$Port/" }

$pending = $listener.BeginGetContext($null, $null)
while ($listener.IsListening) {
    if (-not $pending.AsyncWaitHandle.WaitOne(1000)) {
        if ($AppMode -and ((Get-Date) - $LastSeen).TotalSeconds -gt $IdleLimit) {
            $busy = @($Jobs.Values | Where-Object { -not $_.proc.HasExited }).Count
            if ($busy -eq 0) { Write-Host 'Window closed - stopping.'; $listener.Stop(); break }
        }
        continue
    }
    $ctx = $listener.EndGetContext($pending)
    $pending = $listener.BeginGetContext($null, $null)
    $LastSeen = Get-Date
    try {
        $path = $ctx.Request.Url.AbsolutePath
        # Only answer this PC's own app page: block other websites and DNS-rebinding tricks.
        $hostOk = $ctx.Request.UserHostName -match '^(localhost|127\.0\.0\.1)(:\d+)?$'
        if (-not $hostOk) { Send-Json $ctx 403 @{ error = 'Forbidden' }; continue }
        if ($path -ne '/' -and $path -ne '/app.ico' -and $ctx.Request.Headers['X-LinkDL'] -ne '1') {
            Send-Json $ctx 403 @{ error = 'Forbidden' }; continue
        }

        if ($path -eq '/' -and $ctx.Request.HttpMethod -eq 'GET') {
            $html = [IO.File]::ReadAllBytes((Join-Path $AppDir 'index.html'))
            Send-Response $ctx 200 'text/html; charset=utf-8' $html
        }
        elseif ($path -eq '/app.ico') {
            $ico = Join-Path $AppDir 'app.ico'
            if (Test-Path $ico) { Send-Response $ctx 200 'image/x-icon' ([IO.File]::ReadAllBytes($ico)) }
            else { Send-Json $ctx 404 @{ error = 'Not found' } }
        }
        elseif ($path -eq '/ping') { Send-Json $ctx 200 @{ ok = $true } }
        elseif ($path -eq '/info') { Send-Json $ctx 200 @{ version = "$(Get-YtVersion)"; folder = $OutDir } }
        elseif ($path -eq '/open' -or $path -eq '/reveal') {
            $full = Get-SavedFile $ctx
            if (-not $full) { Send-Json $ctx 404 @{ error = 'File not found.' }; continue }
            if ($path -eq '/open') { Invoke-Item -LiteralPath $full }
            else { Start-Process explorer.exe "/select,`"$full`"" }
            Send-Json $ctx 200 @{ ok = $true }
        }
        elseif ($path -eq '/update' -and $ctx.Request.HttpMethod -eq 'POST') {
            if (-not $YtPrefix) { Send-Json $ctx 400 @{ error = 'Update works only with the Python version of yt-dlp.' }; continue }
            Write-Host 'Updating yt-dlp...'
            & $YtDlp -m pip install -U --disable-pip-version-check --no-warn-script-location 'yt-dlp[default]' 2>&1 | Out-Null
            Send-Json $ctx 200 @{ version = "$(Get-YtVersion)" }
        }
        elseif ($path -eq '/download' -and $ctx.Request.HttpMethod -eq 'POST') {
            $reader = New-Object IO.StreamReader($ctx.Request.InputStream, [Text.Encoding]::UTF8)
            $body = $reader.ReadToEnd() | ConvertFrom-Json
            $url = "$($body.url)".Trim()
            if ($url -notmatch '^https?://' -or $url -notmatch "^https?://([a-z0-9-]+\.)*($Allowed)(/|$|\?)") {
                Send-Json $ctx 400 @{ error = 'Please paste a YouTube, Instagram, TikTok, Facebook or Pinterest link.' }
                continue
            }
            Write-Host "Downloading ($($body.mode)): $url"
            $id = Start-DownloadJob $url "$($body.mode)"
            Send-Json $ctx 200 @{ id = $id }
        }
        elseif ($path -eq '/progress' -and $ctx.Request.HttpMethod -eq 'GET') {
            $st = Get-JobStatus "$($ctx.Request.QueryString['id'])"
            if ($st.state -eq 'done') { Write-Host "  -> $($st.file)" -ForegroundColor Green }
            Send-Json $ctx 200 $st
        }
        elseif ($path -eq '/open-folder') {
            Start-Process explorer.exe $OutDir
            Send-Json $ctx 200 @{ ok = $true }
        }
        else { Send-Json $ctx 404 @{ error = 'Not found' } }
    }
    catch {
        Write-Host "  Error: $($_.Exception.Message)" -ForegroundColor Red
        try { Send-Json $ctx 500 @{ error = $_.Exception.Message } } catch {}
    }
}
