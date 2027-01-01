#!/usr/bin/env python3
"""Package the Wear OS build: one source zip (with the APK inside artifacts/).

Usage: python tools/package.py <version-tag e.g. V1-20261214-0430>
"""
import os
import shutil
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROJ = os.path.join(ROOT, "wear_remote")
UPSTREAM = os.path.join(ROOT, "upstream")
STAGE = os.path.join(ROOT, "package_stage")

EXCLUDE_DIRS = {".dart_tool", "build", ".idea", ".gradle", "__pycache__", ".git", "ephemeral"}
EXCLUDE_FILES = {"local.properties", "wear_remote.iml", ".flutter-plugins", ".flutter-plugins-dependencies", "key.properties"}
EXCLUDE_DIRS |= {"keystore"}
EXCLUDE_SUFFIX = (".iml", ".log", ".jks", ".keystore")


def skip(name: str, is_dir: bool) -> bool:
    if is_dir:
        return name in EXCLUDE_DIRS
    return name in EXCLUDE_FILES or name.endswith(EXCLUDE_SUFFIX)


def copy_tree(src: str, dst: str) -> int:
    count = 0
    for base, dirs, files in os.walk(src):
        dirs[:] = [d for d in dirs if not skip(d, True)]
        rel = os.path.relpath(base, src)
        target = dst if rel == "." else os.path.join(dst, rel)
        os.makedirs(target, exist_ok=True)
        for f in files:
            if skip(f, False):
                continue
            shutil.copy2(os.path.join(base, f), os.path.join(target, f))
            count += 1
    return count


def main() -> None:
    tag = sys.argv[1] if len(sys.argv) > 1 else "V1"
    ver = tag.split("-")[0]  # e.g. V0.0.25 或 V0.1.0-next.4
    outdir = os.path.join(PROJ, "build", "app", "outputs", "flutter-apk")
    next_proj = os.path.join(ROOT, "wear_remote_next")
    next_outdir = os.path.join(next_proj, "build", "app", "outputs", "flutter-apk")
    is_next = "-next." in ver
    src_dir = next_outdir if is_next else outdir
    apks = []
    for abi, short in (("armeabi-v7a", "armv7"), ("arm64-v8a", "arm64")):
        path = os.path.join(src_dir, "app-%s-release.apk" % abi)
        if os.path.exists(path):
            apks.append((path, "dsh-go-watch-%s-%s.apk" % (ver, short)))
    if not apks:
        raise SystemExit("APK 不存在，先编译: " + src_dir)

    if os.path.exists(STAGE):
        shutil.rmtree(STAGE)
    os.makedirs(STAGE)

    n1 = copy_tree(PROJ, os.path.join(STAGE, "wear_remote"))
    n2 = copy_tree(os.path.join(UPSTREAM, "packages", "dsh_remote"), os.path.join(STAGE, "upstream", "packages", "dsh_remote"))
    n3 = copy_tree(os.path.join(UPSTREAM, "packages", "dsh_client"), os.path.join(STAGE, "upstream", "packages", "dsh_client"))
    n4 = copy_tree(next_proj, os.path.join(STAGE, "wear_remote_next")) if os.path.isdir(next_proj) else 0

    os.makedirs(os.path.join(STAGE, "artifacts"), exist_ok=True)
    for src, dst in apks:
        shutil.copy2(src, os.path.join(STAGE, "artifacts", dst))
    print("APK:", ", ".join(dst for _, dst in apks))

    readme = os.path.join(PROJ, "README-WATCH.md")
    if os.path.exists(readme):
        shutil.copy2(readme, os.path.join(STAGE, "README.md"))
    for extra in ("README.md", "CHANGELOG.md"):
        src = os.path.join(ROOT, extra)
        if os.path.exists(src):
            shutil.copy2(src, os.path.join(STAGE, extra))
    lic = os.path.join(UPSTREAM, "LICENSE")
    if os.path.exists(lic):
        shutil.copy2(lic, os.path.join(STAGE, "LICENSE-upstream"))
    # AGPL-3.0 合规：把工程根的 LICENSE 与 NOTICE 放到源码包顶层
    for extra in ("LICENSE", "NOTICE"):
        src = os.path.join(PROJ, extra)
        if os.path.exists(src):
            shutil.copy2(src, os.path.join(STAGE, extra))

    out = os.path.join(ROOT, tag + ".zip")
    if os.path.exists(out):
        os.remove(out)
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for base, dirs, files in os.walk(STAGE):
            for f in sorted(files):
                full = os.path.join(base, f)
                z.write(full, os.path.relpath(full, STAGE))
    size = os.path.getsize(out)
    print("staged files: wear_remote=%d dsh_remote=%d dsh_client=%d wear_remote_next=%d" % (n1, n2, n3, n4))
    print("zip: %s  %.1f MB" % (out, size / 1048576))


if __name__ == "__main__":
    main()
