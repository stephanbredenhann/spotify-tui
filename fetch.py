#!/usr/bin/env python3
"""Everything Service.qml downloads or reads, checked before the shell sees it.

  fetch.py cover <https or file URL> <cache dir>   prints the path of a checked copy
  fetch.py lyrics <lrclib.net URL>                 prints the HTTP status, a newline, the body
  fetch.py read <file>...                          prints "ok", a newline, the first file with text

Only the hosts below, over HTTPS, without redirects. Downloads and files are
read up to a fixed number of bytes. Anything else exits 1 and prints nothing.
"""
import hashlib
import os
import re
import stat
import struct
import subprocess
import sys
import time
from urllib.parse import unquote

COVER_URL = re.compile(r"https://(?:[a-z0-9-]+\.)*(?:scdn\.co|spotifycdn\.com)/[A-Za-z0-9._/-]+")
LYRICS_URL = re.compile(r"https://lrclib\.net/api/(?:get|search)\?[!-~]+")
COVER_BYTES = 2 * 1024 * 1024
LYRICS_BYTES = 512 * 1024
FILE_BYTES = 512 * 1024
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


def read_file(path, limit, flags=0):
    """Contents of a regular file, or None if it's anything else or over the limit."""
    # O_NONBLOCK: opening a FIFO would hang.
    with open(os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC | flags), "rb") as f:
        if not stat.S_ISREG(os.fstat(f.fileno()).st_mode):
            return None
        data = f.read(limit + 1)
    return data if len(data) <= limit else None


def prepare_cache(cache):
    """Make the cache private to this user and drop what's old or not a plain file."""
    os.makedirs(cache, exist_ok=True)
    info = os.lstat(cache)
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid():
        raise OSError("not our cache directory")
    os.chmod(cache, 0o700)   # earlier versions left it, and the files, readable by others
    for entry in os.scandir(cache):
        try:
            info = entry.stat(follow_symlinks=False)
            if stat.S_ISDIR(info.st_mode):
                continue
            if not stat.S_ISREG(info.st_mode) or info.st_mtime < time.time() - CACHE_SECONDS:
                os.unlink(entry.path)
            elif info.st_mode & 0o077:
                os.chmod(entry.path, 0o600)
        except FileNotFoundError:   # another fetch.py got to it first
            pass


def cover(url, cache):
    """Path of a checked copy of the cover in the cache, or None."""
    prepare_cache(cache)
    if url.startswith("file://"):
        data = read_file(unquote(url[7:]), COVER_BYTES)
        if data is None:
            return None
        name = hashlib.sha256(data).hexdigest()
    elif COVER_URL.fullmatch(url):
        name = hashlib.sha256(url.encode()).hexdigest()
        for ext in ("jpg", "png"):
            path = os.path.join(cache, name + "." + ext)
            try:
                if image_type(read_file(path, COVER_BYTES, os.O_NOFOLLOW) or b"") == ext:
                    return path
            except OSError:   # not cached
                pass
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
    with open(os.open(partial, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600), "wb") as f:
        f.write(data)
    os.replace(partial, path)
    return path


def lyrics(url):
    """b"<status>\\n<body>", or None."""
    result = download(url, LYRICS_BYTES) if LYRICS_URL.fullmatch(url) else None
    return result and b"%d\n%s" % (result[0], result[1] if result[0] == 200 else b"")


def read(*paths):
    """b"ok\\n<text>" of the first file that has any, b"ok\\n" if none does.

    None if one can't be read, so the caller doesn't take it for missing and
    write over it.
    """
    for path in paths:
        try:
            data = read_file(path, FILE_BYTES)
        except FileNotFoundError:
            continue
        if data is None:
            return None
        if data.strip():
            return b"ok\n" + data
    return b"ok\n"


if __name__ == "__main__":
    os.umask(0o077)
    what, args = sys.argv[1], sys.argv[2:]
    try:
        out = (os.fsencode(cover(*args) or "") if what == "cover"
               else read(*args) if what == "read" else lyrics(*args))
    except OSError:
        out = None
    if not out:
        sys.exit(1)
    sys.stdout.buffer.write(out)
