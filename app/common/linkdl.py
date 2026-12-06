#!/usr/bin/env python3
"""Link Downloader - local server for Windows and macOS.

Runs on http://127.0.0.1:8765 and downloads YouTube, Instagram, TikTok,
Facebook and Pinterest links with yt-dlp (+ FFmpeg). It serves the app's own
window, and also accepts links from the official website
(https://linkdownloader.github.io) so its paste box can hand links to the app.

    python linkdl.py          run until stopped
    python linkdl.py --app    quit about 40 s after the app window closes
"""
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

VERSION = '1.1.0'
PORT = 8765
APP_DIR = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(os.path.expanduser('~'), 'Downloads', 'LinkDownloader')
JOB_DIR = os.path.join(tempfile.gettempdir(), 'LinkDownloader-jobs')
IS_WIN = os.name == 'nt'
IS_MAC = sys.platform == 'darwin'
APP_MODE = '--app' in sys.argv
IDLE_LIMIT = 40  # seconds without the app window's heartbeat before quitting (app mode)

# The website may use only these endpoints, and only from its own address.
SITE_ORIGINS = {'https://linkdownloader.github.io'}
SITE_PATHS = {'/ping', '/download', '/progress'}
SITES = re.compile(r'^https?://([a-z0-9-]+\.)*(youtube\.com|youtu\.be|instagram\.com|tiktok\.com|facebook\.com|'
                   r'fb\.watch|fb\.com|pinterest\.[a-z.]+|pin\.it)(/|$|\?)', re.I)
HOST_OK = re.compile(r'^(localhost|127\.0\.0\.1)(:\d+)?$', re.I)

if IS_MAC:  # an app started from Finder gets a bare PATH
    os.environ['PATH'] = '/opt/homebrew/bin:/usr/local/bin:' + os.environ.get('PATH', '')
NO_WINDOW = 0x08000000 if IS_WIN else 0  # CREATE_NO_WINDOW


def console_python():
    """python.exe rather than pythonw.exe, so a child's output can be read."""
    exe = sys.executable
    if IS_WIN and exe.lower().endswith('pythonw.exe'):
        alt = exe[:-len('pythonw.exe')] + 'python.exe'
        if os.path.exists(alt):
            return alt
    return exe


def find_ytdlp():
    try:
        import yt_dlp  # noqa: F401  (Windows: runs through Python because Smart App Control blocks yt-dlp.exe)
        return [console_python(), '-m', 'yt_dlp'], 'pip'
    except ImportError:
        pass
    exe = shutil.which('yt-dlp')
    if exe:
        return [exe], ('brew' if IS_MAC and ('/homebrew/' in exe or exe.startswith('/usr/local/')) else 'exe')
    return None, None


def find_ffmpeg():
    exe = shutil.which('ffmpeg')
    if exe:
        return exe
    if IS_WIN:
        base = os.path.join(os.environ.get('LOCALAPPDATA', ''), 'Microsoft', 'WinGet', 'Packages')
        hits = glob.glob(os.path.join(base, 'Gyan.FFmpeg*', '*', 'bin', 'ffmpeg.exe'))
        if hits:
            return hits[0]
    for p in ('/opt/homebrew/bin/ffmpeg', '/usr/local/bin/ffmpeg'):
        if os.path.exists(p):
            return p
    return None


YTDLP, YTDLP_KIND = find_ytdlp()
FFMPEG = find_ffmpeg()


def ytdlp_version():
    if not YTDLP:
        return ''
    try:
        r = subprocess.run(YTDLP + ['--version'], capture_output=True, text=True, timeout=60, creationflags=NO_WINDOW)
        return r.stdout.strip().splitlines()[0] if r.stdout.strip() else ''
    except Exception:
        return ''


def clean(v):
    v = (v or '').strip()
    return '' if not v or re.match(r'^(N/?A|Unknown)', v, re.I) else v


class Job:
    def __init__(self, url, mode):
        self.id = uuid.uuid4().hex[:12]
        self.url, self.mode = url, mode
        self.title, self.stage, self.parts = '', 'Starting…', 0
        self.percent = None
        self.speed = self.eta = self.downloaded = self.total = ''
        self.state, self.file, self.error = 'running', '', ''
        self.errors = []
        self.path_file = os.path.join(JOB_DIR, self.id + '.path.txt')
        self.title_file = os.path.join(JOB_DIR, self.id + '.title.txt')

    def command(self):
        args = YTDLP + ['--no-playlist', '--restrict-filenames', '--newline',
                        '--progress-template',
                        'download:PROG %(progress._percent_str)s|%(progress._speed_str)s|%(progress._eta_str)s|'
                        '%(progress._downloaded_bytes_str)s|%(progress._total_bytes_str)s|%(progress._total_bytes_estimate_str)s',
                        '-o', os.path.join(OUT_DIR, '%(title).80B [%(id)s].%(ext)s'),
                        '--print-to-file', 'title', self.title_file,
                        '--print-to-file', 'after_move:filepath', self.path_file]
        if FFMPEG:
            args += ['--ffmpeg-location', FFMPEG]
        if self.mode == 'audio':
            args += ['-x', '--audio-format', 'mp3', '--audio-quality', '0']
        else:
            args += ['-f', 'bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/bv*+ba/b', '--merge-output-format', 'mp4', '-N', '4']
        return args + [self.url]

    def read_line(self, line):
        if line.startswith('PROG '):
            f = (line[5:].split('|') + [''] * 6)[:6]
            m = re.search(r'[\d.]+', f[0])
            if m:
                self.percent = round(float(m.group()), 1)
            self.speed, self.eta, self.downloaded = clean(f[1]), clean(f[2]), clean(f[3])
            self.total = clean(f[4]) or clean(f[5])
        elif re.match(r'^\[download\] (Destination:|.*has already been downloaded)', line):
            self.parts += 1
            self.percent = None
            if self.mode == 'audio' or self.parts > 1:
                self.stage = 'Downloading audio'
            else:
                self.stage = 'Downloading video'
        elif line.startswith('[Merger]'):
            self.stage, self.percent = 'Joining video and audio', None
        elif line.startswith('[ExtractAudio]'):
            self.stage, self.percent = 'Converting to MP3', None
        if not self.title and os.path.exists(self.title_file):
            try:
                with open(self.title_file, encoding='utf-8', errors='replace') as fh:
                    self.title = fh.read().strip().splitlines()[0]
            except (OSError, IndexError):
                pass

    def run(self):
        env = dict(os.environ, PYTHONIOENCODING='utf-8')
        try:
            p = subprocess.Popen(self.command(), stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env,
                                 creationflags=NO_WINDOW)
        except OSError as e:
            self.state, self.error = 'error', f'Could not start yt-dlp: {e}'
            return

        def read_err():
            for raw in p.stderr:
                text = raw.decode('utf-8', 'replace').strip()
                if text.startswith('ERROR'):
                    self.errors.append(re.sub(r'^ERROR:\s*', '', text))
        t = threading.Thread(target=read_err, daemon=True)
        t.start()
        for raw in p.stdout:
            self.read_line(raw.decode('utf-8', 'replace').strip())
        code = p.wait()
        t.join(timeout=5)
        path = ''
        if os.path.exists(self.path_file):
            with open(self.path_file, encoding='utf-8', errors='replace') as fh:
                lines = [x.strip() for x in fh if x.strip()]
            path = lines[-1] if lines else ''
        if code == 0 and path and os.path.exists(path):
            self.state, self.stage, self.percent = 'done', 'Done', 100
            self.file = os.path.basename(path)
        else:
            self.state = 'error'
            self.error = self.errors[-1] if self.errors else 'Download failed.'
        for f in (self.path_file, self.title_file):
            try:
                os.remove(f)
            except OSError:
                pass

    def status(self):
        s = {k: getattr(self, k) for k in ('state', 'stage', 'part', 'percent', 'speed', 'eta', 'downloaded',
                                           'total', 'title', 'file', 'error', 'mode') if hasattr(self, k)}
        s['part'] = self.parts
        return s


JOBS = {}
LAST_SEEN = [time.time()]


def open_path(path, reveal=False):
    if IS_WIN:
        if reveal:
            subprocess.Popen(f'explorer.exe /select,"{path}"')
        else:
            os.startfile(path)  # noqa: S606
    elif IS_MAC:
        subprocess.Popen(['open', '-R', path] if reveal else ['open', path])
    else:
        subprocess.Popen(['xdg-open', os.path.dirname(path) if reveal else path])


def saved_file(qs):
    name = os.path.basename((qs.get('name') or [''])[0])
    full = os.path.join(OUT_DIR, name)
    return full if name and os.path.isfile(full) else None


class Handler(BaseHTTPRequestHandler):
    server_version = 'LinkDownloader/' + VERSION

    def log_message(self, *args):
        pass

    # --- helpers ---------------------------------------------------------
    def origin(self):
        return self.headers.get('Origin')

    def cors(self):
        o = self.origin()
        if o in SITE_ORIGINS:
            self.send_header('Access-Control-Allow-Origin', o)
            self.send_header('Vary', 'Origin')

    def send_bytes(self, code, body, ctype):
        self.send_response(code)
        self.send_header('Content-Type', ctype)
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Cache-Control', 'no-store')
        self.cors()
        self.end_headers()
        self.wfile.write(body)

    def send_json(self, code, obj):
        self.send_bytes(code, json.dumps(obj).encode('utf-8'), 'application/json; charset=utf-8')

    def allowed(self, path):
        """Only this computer's app window, or the official website's paste box."""
        if not HOST_OK.match(self.headers.get('Host', '')):
            return False
        o = self.origin()
        if o in SITE_ORIGINS:
            return path in SITE_PATHS and self.headers.get('X-LinkDL') == '1'
        if o and o not in (f'http://localhost:{PORT}', f'http://127.0.0.1:{PORT}'):
            return False
        if path in ('/', '/app.ico', '/icon.png'):
            return True
        return self.headers.get('X-LinkDL') == '1'

    # --- verbs -----------------------------------------------------------
    def do_OPTIONS(self):
        path = urlparse(self.path).path
        if not HOST_OK.match(self.headers.get('Host', '')) or self.origin() not in SITE_ORIGINS or path not in SITE_PATHS:
            self.send_response(403)
            self.end_headers()
            return
        self.send_response(204)
        self.cors()
        self.send_header('Access-Control-Allow-Methods', 'GET, POST')
        self.send_header('Access-Control-Allow-Headers', 'Content-Type, X-LinkDL')
        self.send_header('Access-Control-Allow-Private-Network', 'true')
        self.send_header('Access-Control-Max-Age', '600')
        self.end_headers()

    def do_GET(self):
        u = urlparse(self.path)
        path, qs = u.path, parse_qs(u.query)
        if not self.allowed(path):
            return self.send_json(403, {'error': 'Forbidden'})
        LAST_SEEN[0] = time.time()
        if path == '/':
            with open(os.path.join(APP_DIR, 'index.html'), 'rb') as fh:
                return self.send_bytes(200, fh.read(), 'text/html; charset=utf-8')
        if path in ('/app.ico', '/icon.png'):
            f = os.path.join(APP_DIR, path[1:])
            if not os.path.exists(f):
                return self.send_json(404, {'error': 'Not found'})
            with open(f, 'rb') as fh:
                return self.send_bytes(200, fh.read(), 'image/x-icon' if path.endswith('.ico') else 'image/png')
        if path == '/ping':
            return self.send_json(200, {'ok': True, 'version': VERSION, 'ready': bool(YTDLP)})
        if path == '/info':
            return self.send_json(200, {'version': ytdlp_version(), 'app': VERSION, 'folder': OUT_DIR})
        if path == '/progress':
            job = JOBS.get((qs.get('id') or [''])[0])
            return self.send_json(200, job.status() if job else {'state': 'error', 'error': 'Unknown download.'})
        if path in ('/open', '/reveal'):
            full = saved_file(qs)
            if not full:
                return self.send_json(404, {'error': 'File not found.'})
            open_path(full, reveal=(path == '/reveal'))
            return self.send_json(200, {'ok': True})
        if path == '/open-folder':
            open_path(OUT_DIR)
            return self.send_json(200, {'ok': True})
        return self.send_json(404, {'error': 'Not found'})

    def do_POST(self):
        path = urlparse(self.path).path
        if not self.allowed(path):
            return self.send_json(403, {'error': 'Forbidden'})
        LAST_SEEN[0] = time.time()
        length = min(int(self.headers.get('Content-Length') or 0), 65536)
        try:
            body = json.loads(self.rfile.read(length) or b'{}')
        except ValueError:
            body = {}
        if path == '/download':
            url = str(body.get('url', '')).strip()
            if not SITES.match(url):
                return self.send_json(400, {'error': 'Paste a YouTube, Instagram, TikTok, Facebook or Pinterest link.'})
            if not YTDLP:
                return self.send_json(500, {'error': 'yt-dlp is not installed. Run the installer again.'})
            job = Job(url, 'audio' if body.get('mode') == 'audio' else 'video')
            JOBS[job.id] = job
            threading.Thread(target=job.run, daemon=True).start()
            return self.send_json(200, {'id': job.id})
        if path == '/update':
            if YTDLP_KIND == 'pip':
                cmd = [console_python(), '-m', 'pip', 'install', '-U', '--disable-pip-version-check',
                       '--no-warn-script-location', 'yt-dlp[default]']
            elif YTDLP_KIND == 'brew':
                cmd = ['brew', 'upgrade', 'yt-dlp']
            else:
                return self.send_json(400, {'error': 'Update yt-dlp the way it was installed.'})
            subprocess.run(cmd, capture_output=True, timeout=600, creationflags=NO_WINDOW)
            return self.send_json(200, {'version': ytdlp_version()})
        return self.send_json(404, {'error': 'Not found'})


def watch_idle(server):
    while True:
        time.sleep(5)
        busy = any(j.state == 'running' for j in JOBS.values())
        if not busy and time.time() - LAST_SEEN[0] > IDLE_LIMIT:
            server.shutdown()
            return


def say(text):
    if sys.stdout:  # None under pythonw.exe
        print(text, flush=True)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(JOB_DIR, exist_ok=True)
    try:
        server = ThreadingHTTPServer(('127.0.0.1', PORT), Handler)
    except OSError:
        say('Link Downloader is already running.')
        return
    server.daemon_threads = True
    if APP_MODE:
        threading.Thread(target=watch_idle, args=(server,), daemon=True).start()
    say(f'Link Downloader {VERSION} on http://localhost:{PORT}/  (files: {OUT_DIR})')
    if not YTDLP:
        say('Warning: yt-dlp not found.')
    server.serve_forever()


if __name__ == '__main__':
    main()
