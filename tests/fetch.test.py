#!/usr/bin/env python3
"""Tests for fetch.py, offline. Run: python3 tests/fetch.test.py"""
import importlib.util
import os
import struct
import sys
import tempfile
import time

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("fetch", os.path.join(HERE, "..", "fetch.py"))
fetch = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fetch)


def png(w, h):
    return b"\x89PNG\r\n\x1a\n" + struct.pack(">I", 13) + b"IHDR" + struct.pack(">II", w, h) + b"\x08\x02\0\0\0"


def jpg(w, h):
    app0 = b"\xff\xe0" + struct.pack(">H", 16) + b"JFIF\0" + bytes(9)
    return b"\xff\xd8" + app0 + b"\xff\xff\xc0" + struct.pack(">HBHH", 17, 8, h, w) + bytes(10)


# image_type
assert fetch.image_type(png(640, 640)) == "png"
assert fetch.image_type(jpg(640, 300)) == "jpg"
for bad in (b"", b"<svg/>", png(2049, 1), png(0, 5), jpg(1, 2049), jpg(9, 9)[:24],
            b"\xff\xd8\xff\xda" + bytes(20), b"\xff\xd8\xff\xe0\0\0" + bytes(20)):
    assert fetch.image_type(bad) is None, bad

# allowed URLs
ID = "/image/ab67616d0000b273"
for good in ("https://i.scdn.co" + ID, "https://image-cdn-ak.spotifycdn.com" + ID):
    assert fetch.COVER_URL.fullmatch(good), good
for bad in ("http://i.scdn.co" + ID, "https://evil.com" + ID, "https://evilscdn.co" + ID,
            "https://i.scdn.co.evil.com" + ID, "https://i.scdn.co@evil.com" + ID, "https://evil.com/i.scdn.co/x",
            "https://i.scdn.co:8443" + ID, "https://i.scdn.co\\@evil.com" + ID, "https://i.scdn.co" + ID + "\n", "-o/x"):
    assert not fetch.COVER_URL.fullmatch(bad), bad
assert fetch.LYRICS_URL.fullmatch("https://lrclib.net/api/get?track_name=A%20B&artist_name=C")
assert not fetch.LYRICS_URL.fullmatch("https://lrclib.net.evil.com/api/get?a=b")

with tempfile.TemporaryDirectory() as tmp:
    # A fake curl that sends FAKE_BODY, or never stops sending.
    log = os.path.join(tmp, "calls")
    with open(os.path.join(tmp, "curl"), "w") as f:
        f.write('#!/bin/sh\necho "$@" >> "%s"\n[ -n "$FAKE_BODY" ] || exec cat /dev/zero\n'
                'cat "$FAKE_BODY"\nprintf %%s "$FAKE_STATUS" >&2\n' % log)
    os.chmod(os.path.join(tmp, "curl"), 0o755)
    os.environ["PATH"] = tmp + ":" + os.environ["PATH"]
    cache = os.path.join(tmp, "cache")
    url = "https://i.scdn.co" + ID
    api = "https://lrclib.net/api/get?track_name=x"

    def reply(body, status="200"):
        path = os.path.join(tmp, "body")
        with open(path, "wb") as f:
            f.write(body)
        os.environ.update(FAKE_BODY=path, FAKE_STATUS=status)

    # an endless response stops at the limit
    os.environ["FAKE_BODY"] = ""
    start = time.time()
    assert fetch.lyrics(api) is None and fetch.cover(url, cache) is None
    assert time.time() - start < 5

    # exactly at the limit is fine, one more byte isn't
    reply(b"x" * fetch.LYRICS_BYTES)
    assert len(fetch.lyrics(api)) == fetch.LYRICS_BYTES + 4
    reply(b"x" * (fetch.LYRICS_BYTES + 1))
    assert fetch.lyrics(api) is None
    reply(b"not found", "404")
    assert fetch.lyrics(api) == b"404\n"

    # a redirect or a non-image is never saved
    reply(jpg(640, 640), "302")
    assert fetch.cover(url, cache) is None
    reply(b"<html>")
    assert fetch.cover(url, cache) is None and os.listdir(cache) == []

    # a good cover is saved once, then read from the cache
    reply(jpg(640, 640))
    path = fetch.cover(url, cache)
    calls = open(log).read().count("\n")
    assert path.endswith(".jpg") and os.listdir(cache) == [os.path.basename(path)]
    assert fetch.cover(url, cache) == path and open(log).read().count("\n") == calls

    # a cached file is checked like a new one: bad ones are fetched again
    for bad in (b"<html>", jpg(4000, 4000), jpg(9, 9) + bytes(fetch.COVER_BYTES)):
        with open(path, "wb") as f:
            f.write(bad)
        assert fetch.cover(url, cache) == path and open(path, "rb").read() == jpg(640, 640)

    # a link in the cache is never followed, even to a valid image
    outside = os.path.join(tmp, "outside.jpg")
    with open(outside, "wb") as f:
        f.write(jpg(50, 50))
    os.unlink(path)
    os.symlink(outside, path)
    assert fetch.cover(url, cache) == path and not os.path.islink(path)
    assert open(outside, "rb").read() == jpg(50, 50)
    os.unlink(path)
    os.symlink(outside, path)
    try:
        fetch.read_file(path, fetch.COVER_BYTES, os.O_NOFOLLOW)
        raise SystemExit("followed a link")
    except OSError:
        pass

    # the cache is private, also when an earlier version left it open
    fetch.cover(url, cache)
    os.chmod(cache, 0o755)
    os.chmod(path, 0o644)
    old_umask = os.umask(0)
    fetch.cover(url, cache)
    assert os.stat(cache).st_mode & 0o777 == 0o700 and os.stat(path).st_mode & 0o777 == 0o600
    os.unlink(path)
    fetch.cover(url, cache)
    assert os.stat(path).st_mode & 0o777 == 0o600
    os.umask(old_umask)

    # a cache that is itself a link is refused
    os.symlink(tmp, os.path.join(tmp, "linked"))
    try:
        fetch.cover(url, os.path.join(tmp, "linked"))
        raise SystemExit("used a linked cache")
    except OSError:
        pass

    # old covers are pruned
    os.utime(path, (1, 1))
    reply(b"")
    assert fetch.cover(url, cache) is None and os.listdir(cache) == []

    # other hosts never reach curl
    calls = open(log).read().count("\n")
    assert fetch.cover("https://evil.com/x", cache) is None and fetch.lyrics("https://evil.com/x") is None
    assert open(log).read().count("\n") == calls

    # local covers are checked too
    local = os.path.join(tmp, "my cover.png")
    with open(local, "wb") as f:
        f.write(png(100, 100))
    assert fetch.cover("file://" + local.replace(" ", "%20"), cache).endswith(".png")
    assert fetch.cover("file:///dev/zero", cache) is None and fetch.cover("file:///etc/hostname", cache) is None

    # read: the first file with text, missing and unreadable told apart
    a, b, fifo = (os.path.join(tmp, n) for n in ("a.lrc", "b.txt", "fifo"))
    assert fetch.read(a, b) == b"ok\n"
    with open(b, "w") as f:
        f.write("words")
    assert fetch.read(a, b) == b"ok\nwords"
    with open(a, "wb") as f:
        f.write(b"x" * fetch.FILE_BYTES)
    assert len(fetch.read(a, b)) == fetch.FILE_BYTES + 3
    with open(a, "ab") as f:
        f.write(b"x")
    os.mkfifo(fifo)
    assert fetch.read(a, b) is None and fetch.read(fifo) is None and fetch.read("/dev/zero") is None

print("all fetch.py tests passed")
