"""Builds docs/LinkDownloader-Windows.zip and docs/LinkDownloader-Mac.zip from app/.

Run: python build.py
"""
import os
import zipfile

ROOT = os.path.dirname(os.path.abspath(__file__))
APP = os.path.join(ROOT, 'app')
DOCS = os.path.join(ROOT, 'docs')

WINDOWS = [
    ('windows/Setup.bat', 0o644),
    ('windows/Install.ps1', 0o644),
    ('windows/Launch.ps1', 0o644),
    ('windows/Uninstall.ps1', 0o644),
    ('windows/README.txt', 0o644),
    ('common/linkdl.py', 0o644),
    ('common/index.html', 0o644),
    ('common/app.ico', 0o644),
    ('common/icon.png', 0o644),
]
MAC = [
    ('mac/Install.command', 0o755),
    ('mac/Uninstall.command', 0o755),
    ('mac/README.txt', 0o644),
    ('common/linkdl.py', 0o644),
    ('common/index.html', 0o644),
    ('common/icon.png', 0o644),
]


def read(rel, eol):
    with open(os.path.join(APP, rel), 'rb') as f:
        data = f.read()
    if rel.endswith(('.ico', '.png')):
        return data
    data = data.replace(b'\r\n', b'\n')
    return data.replace(b'\n', b'\r\n') if eol == 'crlf' else data


def build(name, files, unix, eol_for):
    out = os.path.join(DOCS, name)
    with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
        for rel, mode in files:
            info = zipfile.ZipInfo('LinkDownloader/' + os.path.basename(rel), date_time=(2026, 12, 6, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            if unix:
                info.create_system = 3  # Unix, so the permission bits are honoured
                info.external_attr = (0o100000 | mode) << 16
            z.writestr(info, read(rel, eol_for(rel)))
    print(f'{name}: {os.path.getsize(out) // 1024} KB, {len(files)} files')


build('LinkDownloader-Windows.zip', WINDOWS, False,
      lambda r: 'crlf' if r.endswith(('.ps1', '.bat', '.txt')) else 'lf')
build('LinkDownloader-Mac.zip', MAC, True, lambda r: 'lf')
