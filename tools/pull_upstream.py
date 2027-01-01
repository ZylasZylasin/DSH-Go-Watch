#!/usr/bin/env python3
"""Pull only the source paths we need from ccch1mneyyy/dsh-Go (main).

codeload does not honour Range, so a single 1.1 GB tarball is fragile here.
Instead we list the git tree once and fetch the handful of directories that
matter over raw.githubusercontent.com (Range-capable, resumable per file).
"""
import json
import os
import sys
import time
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gh  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEST = os.path.join(ROOT, "upstream")
TAG = "v1.9.1"
CDN = (
    "https://cdn.jsdelivr.net/gh/ccch1mneyyy/dsh-Go@%s/" % TAG,
    "https://fastly.jsdelivr.net/gh/ccch1mneyyy/dsh-Go@%s/" % TAG,
    "https://gcore.jsdelivr.net/gh/ccch1mneyyy/dsh-Go@%s/" % TAG,
)
PREFIXES = (
    "packages/dsh_remote/",
    "packages/dsh_client/",
    "app/lib/remote/",
)
# tests and fixtures are not needed to build; skipping them cuts ~300 files
SKIP_PARTS = ("/test/", "/fixtures/", "/tool/", "/bin/")
EXTRA = (
    "app/pubspec.yaml",
    "app/analysis_options.yaml",
    "app/README.md",
    "packages/dsh_remote/pubspec.lock",
    "packages/dsh_remote/pubspec.yaml",
    "packages/dsh_client/pubspec.yaml",
    "packages/dsh_client/pubspec.lock",
    "LICENSE",
)
SKIP_EXT = (".png", ".jpg", ".jpeg", ".gif", ".webp", ".mp4", ".ttf", ".otf", ".zip")


def fetch(path, retries=4):
    out = os.path.join(DEST, path.replace("/", os.sep))
    if os.path.exists(out) and os.path.getsize(out) > 0:
        return "skip"
    last = None
    quoted = urllib.parse.quote(path)
    for i in range(retries):
        for base in CDN:
            try:
                req = urllib.request.Request(base + quoted, headers=gh.UA)
                data = urllib.request.urlopen(req, timeout=25, context=gh.CTX).read()
                os.makedirs(os.path.dirname(out), exist_ok=True)
                with open(out, "wb") as f:
                    f.write(data)
                return "ok"
            except Exception as e:  # noqa: BLE001
                last = e
        time.sleep(0.4 * (i + 1))
    return "FAIL %s: %s" % (path, last)


def main():
    print("listing tree ...", flush=True)
    tree = gh.api("/repos/ccch1mneyyy/dsh-Go/git/trees/main?recursive=1")
    blobs = [x["path"] for x in tree["tree"] if x["type"] == "blob"]
    want = [
        p
        for p in blobs
        if p.startswith(PREFIXES)
        and not p.lower().endswith(SKIP_EXT)
        and not any(s in p for s in SKIP_PARTS)
    ]
    want += [p for p in EXTRA if p in blobs]
    print("files to fetch:", len(want), flush=True)
    ok = skip = bad = 0
    from concurrent.futures import ThreadPoolExecutor

    with ThreadPoolExecutor(max_workers=10) as pool:
        results = list(pool.map(fetch, want))
    for i, r in enumerate(results, 1):
        if r == "ok":
            ok += 1
        elif r == "skip":
            skip += 1
        else:
            bad += 1
            print(r, flush=True)
    total = 0
    for base, _, files in os.walk(DEST):
        for f in files:
            total += os.path.getsize(os.path.join(base, f))
    print("DONE ok=%d skip=%d fail=%d bytes=%d" % (ok, skip, bad, total))


if __name__ == "__main__":
    import urllib.parse  # noqa: F401  (used in fetch)
    main()
