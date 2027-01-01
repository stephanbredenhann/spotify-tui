#!/usr/bin/env python3
"""Is a Spotify track in the user's Liked Songs?

Spotify's Linux desktop app mirrors the user's collection into its local
cache (a LevelDB database under ~/.cache/spotify/Users/<user>-user/primary.ldb).
This reads that database read-only to answer for one track:

    liked.py spotify:track:<id>   -> prints "1", "0", or "unknown"

Only each table's index and the one block that can hold the track are read, so
it takes a few milliseconds on top of starting Python, however big the cache.
It runs often: keep imports light (no re or glob, ctypes only when needed). No network access, no Spotify credentials.
"""

import os
import struct
import sys

_snappy = None
MAX_BYTES = 64 * 1024 * 1024   # for a log file or an unpacked block; real ones are a few MB


def load_snappy():
    """libsnappy is usually present on Arch/Omarchy (libsnappy.so.1). False
    when it isn't, and a small pure-Python decompressor takes over."""
    global _snappy
    if _snappy is None:
        try:
            import ctypes
            lib = ctypes.CDLL("libsnappy.so.1")
            size_p = ctypes.POINTER(ctypes.c_size_t)
            lib.snappy_uncompress.argtypes = [
                ctypes.c_char_p, ctypes.c_size_t, ctypes.c_char_p, size_p]
            lib.snappy_uncompressed_length.argtypes = [
                ctypes.c_char_p, ctypes.c_size_t, size_p]
            _snappy = (ctypes, lib)
        except Exception:
            _snappy = False
    return _snappy


def varint(buf, pos):
    result = 0
    shift = 0
    while True:
        b = buf[pos]
        pos += 1
        result |= (b & 0x7f) << shift
        if not (b & 0x80):
            break
        shift += 7
    return result, pos


def snappy_py(buf):
    pos = 0
    ulen, pos = varint(buf, pos)
    if ulen > MAX_BYTES:
        raise ValueError("block too large")
    out = bytearray()
    while pos < len(buf):
        tag = buf[pos]
        pos += 1
        typ = tag & 3
        if typ == 0:
            length = tag >> 2
            if length < 60:
                length += 1
            else:
                n = length - 59
                length = int.from_bytes(buf[pos:pos + n], "little") + 1
                pos += n
            out += buf[pos:pos + length]
            pos += length
        else:
            if typ == 1:
                length = 4 + ((tag >> 2) & 7)
                offset = ((tag & 0xe0) << 3) | buf[pos]
                pos += 1
            elif typ == 2:
                length = 1 + (tag >> 2)
                offset = int.from_bytes(buf[pos:pos + 2], "little")
                pos += 2
            else:
                length = 1 + (tag >> 2)
                offset = int.from_bytes(buf[pos:pos + 4], "little")
                pos += 4
            if offset == 0 or offset > len(out):
                raise ValueError("bad snappy offset")
            for _ in range(length):
                out.append(out[-offset])
    if len(out) != ulen:
        raise ValueError("bad snappy length")
    return bytes(out)


def uncompress_block(raw):
    # Small blocks aren't worth loading ctypes for.
    if len(raw) > 512 and load_snappy():
        ctypes, lib = _snappy
        n = ctypes.c_size_t(0)
        if lib.snappy_uncompressed_length(raw, len(raw), ctypes.byref(n)) == 0 and n.value <= MAX_BYTES:
            out = ctypes.create_string_buffer(n.value)
            if lib.snappy_uncompress(raw, len(raw), out, ctypes.byref(n)) == 0:
                return out.raw[:n.value]
    return snappy_py(raw)


def read_block(f, off, size):
    f.seek(off)
    raw = f.read(size + 1)
    if len(raw) != size + 1:
        raise ValueError("truncated block")
    if raw[size] == 0:
        return raw[:size]
    if raw[size] == 1:
        return uncompress_block(raw[:size])
    raise ValueError("unsupported block compression")


def parse_block(block):
    """Yield (key, value) in key order."""
    n = len(block)
    limit = n - 4 - 4 * struct.unpack_from("<I", block, n - 4)[0]
    pos = 0
    key = b""
    while pos < limit:
        shared, pos = varint(block, pos)
        non, pos = varint(block, pos)
        vlen, pos = varint(block, pos)
        key = key[:shared] + block[pos:pos + non]
        pos += non
        yield key, block[pos:pos + vlen]
        pos += vlen


def read_table_key(path, user_key):
    """Return [(seq, value_or_None)] for user_key from one .ldb table."""
    out = []
    with open(path, "rb") as f:
        size = f.seek(0, 2)
        if size < 48:
            raise ValueError("truncated table")
        f.seek(size - 48)
        footer = f.read(48)
        pos = 0
        for _ in range(2):   # metaindex offset and size
            _skip, pos = varint(footer, pos)
        ioff, pos = varint(footer, pos)
        isize, pos = varint(footer, pos)
        if ioff + isize > size:
            raise ValueError("bad index")
        for ik, handle in parse_block(read_block(f, ioff, isize)):
            # Index keys are internal keys (user key + 8-byte trailer), each at
            # or past the last key of its data block.
            last = ik[:-8] if len(ik) >= 8 else ik
            if last < user_key:
                continue
            boff, p = varint(handle, 0)
            bsize, p = varint(handle, p)
            for key, val in parse_block(read_block(f, boff, bsize)):
                if key[:-8] == user_key and len(key) >= 8:
                    meta = struct.unpack_from("<Q", key, len(key) - 8)[0]
                    out.append((meta >> 8, val if meta & 0xff == 1 else None))
            if last > user_key:
                break
    return out


def read_log_key(path, user_key):
    """Return [(seq, value_or_None)] for user_key from one .log file."""
    with open(path, "rb") as f:
        data = f.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise ValueError("log too large")
    blk = 32768
    off = 0
    records = []
    while off + 7 <= len(data):
        if off % blk + 7 > blk:
            off = ((off // blk) + 1) * blk
            continue
        _crc, length, typ = struct.unpack_from("<IHB", data, off)
        if typ == 0 and length == 0:
            off = ((off // blk) + 1) * blk
            continue
        payload = data[off + 7:off + 7 + length]
        if len(payload) < length:
            break
        off += 7 + length
        records.append((typ, payload))
    batches = []
    buf = bytearray()
    for typ, payload in records:
        if typ == 1:
            batches.append(bytes(payload))
            buf = bytearray()
        elif typ == 2:
            buf = bytearray(payload)
        elif typ == 3:
            buf += payload
        elif typ == 4:
            buf += payload
            batches.append(bytes(buf))
            buf = bytearray()
    out = []
    for b in batches:
        if len(b) < 12 or user_key not in b:
            continue
        seq = struct.unpack_from("<Q", b, 0)[0]
        count = struct.unpack_from("<I", b, 8)[0]
        pos = 12
        for i in range(count):
            if pos >= len(b):
                break
            tag = b[pos]
            pos += 1
            klen, pos = varint(b, pos)
            key = b[pos:pos + klen]
            pos += klen
            if tag == 1:
                vlen, pos = varint(b, pos)
                val = b[pos:pos + vlen]
                pos += vlen
                if key == user_key:
                    out.append((seq + i, val))
            elif key == user_key:
                out.append((seq + i, None))
    return out


def snap_dirs():
    base = os.path.join(os.path.expanduser("~"), "snap", "spotify")
    try:
        return [os.path.join(base, d) for d in sorted(os.listdir(base))]
    except OSError:
        return []


def cache_roots():
    home = os.path.expanduser("~")
    roots = []
    xdg_cache = os.environ.get("XDG_CACHE_HOME")
    if xdg_cache:
        roots.append(os.path.join(xdg_cache, "spotify"))
    roots.append(os.path.join(home, ".cache", "spotify"))
    # Flatpak and Snap builds keep their cache elsewhere.
    roots.append(os.path.join(home, ".var", "app", "com.spotify.Client",
                              "cache", "spotify"))
    roots.extend(os.path.join(d, ".cache", "spotify") for d in snap_dirs())
    return [r for r in dict.fromkeys(roots) if os.path.isdir(r)]


def prefs_paths():
    home = os.path.expanduser("~")
    paths = []
    xdg_config = os.environ.get("XDG_CONFIG_HOME")
    if xdg_config:
        paths.append(os.path.join(xdg_config, "spotify", "prefs"))
    paths.append(os.path.join(home, ".config", "spotify", "prefs"))
    paths.append(os.path.join(home, ".var", "app", "com.spotify.Client",
                              "config", "spotify", "prefs"))
    paths.extend(os.path.join(d, ".config", "spotify", "prefs") for d in snap_dirs())
    return paths


def login_name(prefs):
    """The signed-in user from Spotify's prefs file, or None."""
    mark = 'autologin.username="'
    try:
        with open(prefs, "r", errors="ignore") as f:
            for row in f:
                at = row.find(mark)
                if at >= 0:
                    name = row[at + len(mark):].split('"')[0]
                    return name if name.isascii() and name.isalnum() else None
    except OSError:
        pass
    return None


def newest(path):
    return max([e.stat().st_mtime for e in os.scandir(path)] or [0])


def find_db_dir():
    roots = cache_roots()
    for prefs in prefs_paths():
        name = login_name(prefs)
        for root in roots if name else []:
            p = os.path.join(root, "Users", name + "-user", "primary.ldb")
            if os.path.isdir(p):
                return p
    dirs = []
    for root in roots:
        users = os.path.join(root, "Users")
        for d in os.listdir(users) if os.path.isdir(users) else []:
            p = os.path.join(users, d, "primary.ldb")
            if d.endswith("-user") and os.path.isdir(p):
                dirs.append(p)
    if len(dirs) < 2:
        return dirs[0] if dirs else None
    return max(dirs, key=newest)


def scan_db(db, keys):
    """Newest state of any of keys: True, False, or None if it can't be told.

    A file that can't be read may hold the newest entry, so any failure makes
    the answer unknown rather than "not liked".
    """
    paths = [os.path.join(db, n) for n in os.listdir(db) if n.endswith((".ldb", ".log"))]
    if not paths:
        return None
    best_seq = -1
    best_val = None
    for path in paths:
        read_key = read_table_key if path.endswith(".ldb") else read_log_key
        for key in keys:
            try:
                rows = read_key(path, key)
            except FileNotFoundError:
                raise
            except Exception:
                return None
            for seq, val in rows:
                if seq > best_seq:
                    best_seq = seq
                    best_val = val
    return best_val is not None


def is_liked(track_arg):
    parts = str(track_arg or "").strip().split(":")
    if len(parts) == 3 and parts[0] == "spotify" and parts[1] in ("track", "episode"):
        kinds = [parts[1]]
    elif len(parts) == 1:
        kinds = ["track", "episode"]
    else:
        return None
    tid = parts[-1]
    if len(tid) != 22 or not (tid.isascii() and tid.isalnum()):
        return None
    db = find_db_dir()
    if not db:
        return None
    keys = [("!col#col#$spotify:%s:%s#" % (kind, tid)).encode() for kind in kinds]
    # Spotify may compact the database mid-scan, deleting files we just listed.
    # Their entries live on in new files, so list again.
    for _ in range(3):
        try:
            return scan_db(db, keys)
        except FileNotFoundError:
            continue
    return None


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(2)
    result = is_liked(sys.argv[1])
    if result is None:
        print("unknown")
        sys.exit(2)
    print("1" if result else "0")
