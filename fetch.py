#!/usr/bin/env python3
"""Everything Service.qml downloads, checked before the shell sees it.

  fetch.py cover <https or file URL> <cache dir>   prints the path of a checked copy
  fetch.py lyrics <lrclib.net URL>                 prints the HTTP status, a newline, the body

Only the hosts below, over HTTPS, without redirects and up to a fixed number of
bytes. Anything else exits 1 and prints nothing.
"""
import hashlib
import os
import re
import struct
import subprocess
import sys
import time
from urllib.parse import unquote

COVER_URL = re.compile(r"https://(?:[a-z0-9-]+\.)*(?:scdn\.co|spotifycdn\.com)/[A-Za-z0-9._/-]+")
LYRICS_URL = re.compile(r"https://lrclib\.net/api/(?:get|search)\?[!-~]+")
COVER_BYTES = 2 * 1024 * 1024
LYRICS_BYTES = 512 * 1024
MAX_SIDE = 2048
CACHE_SECONDS = 7 * 86400


def download(url, limit):
    """(HTTP status, body), or None if it failed or went over the limit."""
    # -q: a ~/.curlrc could turn redirects back on. No -L, so none are followed.
    with subprocess.Popen(
            ["curl", "-q", "-s", "-g", "--proto", "=https", "--max-time", "10",
             "-w", "%{stderr}%{http_code}", "--url", url],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE) as curl:
        body = curl.stdout.read(limit + 1)
        if len(body) > limit:
            curl.kill()
            return None
        status = curl.stderr.read()
    return (int(status), body) if curl.returncode == 0 else None


def image_type(data):
    """"jpg" or "png" if the header is one, with sane dimensions; else None."""
    kind = size = None
    if data[:8] == b"\x89PNG\r\n\x1a\n" and data[12:16] == b"IHDR" and len(data) >= 24:
        kind, size = "png", struct.unpack(">II", data[16:24])
    elif data[:2] == b"\xff\xd8":
        i = 2
        while i + 9 <= len(data) and data[i] == 0xFF:
            marker = data[i + 1]
            if marker == 0xFF:      # padding
                i += 1
                continue
            if 0xC0 <= marker <= 0xCF and marker not in (0xC4, 0xC8, 0xCC):
                kind, size = "jpg", struct.unpack(">HH", data[i + 5:i + 9])
                break
            if marker in (0xD9, 0xDA):      # pixels before any dimensions
                break
            i += 2 + struct.unpack(">H", data[i + 2:i + 4])[0]
    return kind if size and all(1 <= side <= MAX_SIDE for side in size) else None


def cover(url, cache):
    """Path of a checked copy of the cover in the cache, or None."""
    os.makedirs(cache, exist_ok=True)
    for entry in os.scandir(cache):
        if entry.name.endswith((".jpg", ".png")) and entry.stat(follow_symlinks=False).st_mtime < time.time() - CACHE_SECONDS:
            os.unlink(entry.path)

    if url.startswith("file://"):
        path = unquote(url[7:])
        if not os.path.isfile(path):
            return None
        with open(path, "rb") as f:
            data = f.read(COVER_BYTES + 1)
        if len(data) > COVER_BYTES:
            return None
        name = hashlib.sha256(data).hexdigest()
    elif COVER_URL.fullmatch(url):
        name = hashlib.sha256(url.encode()).hexdigest()
        for ext in ("jpg", "png"):
            path = os.path.join(cache, name + "." + ext)
            if os.path.isfile(path):
                return path
        status, data = download(url, COVER_BYTES) or (0, b"")
        if status != 200:
            return None
    else:
        return None

    ext = image_type(data)
    if not ext:
        return None
    path = os.path.join(cache, name + "." + ext)
    partial = "%s.%d" % (path, os.getpid())
    with open(partial, "wb") as f:
        f.write(data)
    os.replace(partial, path)
    return path


def lyrics(url):
    """b"<status>\\n<body>", or None."""
    result = download(url, LYRICS_BYTES) if LYRICS_URL.fullmatch(url) else None
    return result and b"%d\n%s" % (result[0], result[1] if result[0] == 200 else b"")


if __name__ == "__main__":
    what, args = sys.argv[1], sys.argv[2:]
    out = os.fsencode(cover(*args) or "") if what == "cover" else lyrics(*args)
    if not out:
        sys.exit(1)
    sys.stdout.buffer.write(out)
