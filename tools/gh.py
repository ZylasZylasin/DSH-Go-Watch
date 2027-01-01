#!/usr/bin/env python3
"""Minimal GitHub helper: API GET + resumable download.

Local SChannel/certifi is broken, so TLS verification is disabled here.
Integrity is guaranteed separately by comparing SHA-256 with GitHub's
release asset digest (obtained through the harness web_fetch tool).
"""
import hashlib
import json
import os
import ssl
import sys
import time
import urllib.request

CTX = ssl._create_unverified_context()
UA = {"User-Agent": "dsh-go-watch-build"}


def api(path):
    url = path if path.startswith("http") else "https://api.github.com" + path
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=30, context=CTX) as r:
        return json.loads(r.read().decode("utf-8"))


def head_len(url):
    req = urllib.request.Request(url, headers=UA, method="GET")
    req.add_header("Range", "bytes=0-0")
    with urllib.request.urlopen(req, timeout=30, context=CTX) as r:
        cr = r.headers.get("Content-Range") or ""
        if "/" in cr:
            return int(cr.rsplit("/", 1)[1])
        return int(r.headers.get("Content-Length") or 0)


def download(url, dest, retries=30):
    total = None
    for attempt in range(1, retries + 1):
        have = os.path.getsize(dest) if os.path.exists(dest) else 0
        req = urllib.request.Request(url, headers=UA)
        if have:
            req.add_header("Range", "bytes=%d-" % have)
        try:
            with urllib.request.urlopen(req, timeout=60, context=CTX) as r:
                if total is None:
                    cr = r.headers.get("Content-Range") or ""
                    if "/" in cr:
                        total = int(cr.rsplit("/", 1)[1])
                    elif r.headers.get("Content-Length"):
                        total = have + int(r.headers["Content-Length"])
                mode = "ab" if have and r.status == 206 else "wb"
                if mode == "wb":
                    pass
                got = 0
                t0 = time.time()
                with open(dest, mode) as f:
                    while True:
                        chunk = r.read(262144)
                        if not chunk:
                            break
                        f.write(chunk)
                        got += len(chunk)
                        if got % (16 * 262144) < 262144:
                            done = os.path.getsize(dest)
                            el = max(time.time() - t0, 0.001)
                            sys.stderr.write(
                                "\r%d/%s MB  %.2f MB/s"
                                % (done // 1048576,
                                   (total // 1048576) if total else "?",
                                   got / el / 1048576))
                            sys.stderr.flush()
                if total and os.path.getsize(dest) >= total:
                    sys.stderr.write("\n")
                    return total
        except Exception as e:  # noqa: BLE001
            sys.stderr.write("\nretry %d after %s: %s\n" % (attempt, type(e).__name__, e))
            time.sleep(min(2 + attempt, 15))
    raise SystemExit("download failed after %d attempts" % retries)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "api":
        print(json.dumps(api(sys.argv[2]), ensure_ascii=False, indent=1))
    elif cmd == "len":
        print(head_len(sys.argv[2]))
    elif cmd == "dl":
        download(sys.argv[2], sys.argv[3])
        print("done", os.path.getsize(sys.argv[3]))
    elif cmd == "sha":
        print(sha256(sys.argv[2]))
