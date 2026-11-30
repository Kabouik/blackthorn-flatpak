#!/usr/bin/env python3
"""aarch64 build only: repack the bundled linux-x64 CEF runtime for FEX.

Usage: repack-cef.py <cef-runtime-dir> <fex-rootfs>

<cef-runtime-dir> holds manifest.json and the archive it names (the files
electron-builder copies to resources/cef-runtime). Upstream ships the in-game
UI host for x86-64 only, so in the archive:

  * btui_cef_host and btui_window_control are renamed <name>.x86_64;
  * sh wrappers with the original names exec the real binaries through
    /app/fex/bin/FEX with FEX_ROOTFS set. Chromium spawns its child
    processes through /proc/self/exe, which FEX resolves to the real binary, so
    children never go through the wrapper. The launcher's process scan matches
    on "btui_cef_host" in the command line, which the real binary's path keeps;
  * every NEEDED library of the host, window control and libcef.so (and, in
    turn, of the libraries found in the root) must resolve in <fex-rootfs>;
  * the archive is rewritten deterministically and manifest.json gets its new
    sha256: the launcher copies the embedded archive and checks that hash.

The CDN is never consulted: the launcher reads the embedded manifest whenever
resources/cef-runtime/manifest.json exists. Remove this script, the fex and
fex-rootfs modules and patch-launcher.sh once upstream publishes a linux-arm64
runtime.
"""

import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

WRAPPED = ("btui_cef_host", "btui_window_control")
CHECKED = ("btui_cef_host", "btui_window_control", "libcef.so")

WRAPPER = """#!/bin/sh
# Installed by the Blackthorn Flatpak on aarch64 (flatpak/aarch64/repack-cef.py).
# Upstream ships this program for x86-64 only; it runs through FEX-Emu with the
# x86-64 library root bundled in the Flatpak. Chromium starts its child
# processes through /proc/self/exe, which FEX resolves to the real binary, so
# children do not pass through this script.
here=${0%/*}
[ "$here" != "$0" ] || here=.
case $here in /*) ;; *) here=$PWD/$here ;; esac
real="$here/@NAME@.x86_64"
# The launcher's zip extraction does not keep file modes.
[ -x "$real" ] || chmod 0755 "$real"
export FEX_ROOTFS="${FEX_ROOTFS:-/app/fex/rootfs}"
export PATH="/app/fex/bin:$PATH"
@EXTRA@# On a big.LITTLE device the in-game UI host runs on the slower cores, leaving
# the fastest ones to the game (/app/wine/bin/wine).  BLACKTHORN_UI_CPUS
# overrides it: a taskset list, or "all".
cpus=${BLACKTHORN_UI_CPUS-$(/app/bin/blackthorn-cpus slow 2>/dev/null)}
if [ -n "$cpus" ] && [ "$cpus" != all ] && command -v taskset >/dev/null; then
  exec taskset -c "$cpus" /app/fex/bin/FEX "$real" "$@"
fi
exec /app/fex/bin/FEX "$real" "$@"
"""

# Browser process only (children carry --type=): a hook for trying Chromium
# switches such as --no-zygote without rebuilding, e.g.
#   flatpak run --env=BLACKTHORN_CEF_HOST_ARGS=--no-zygote com.blackthorn.daoc.Launcher
# Unset by default.
EXTRA_HOST = """case " $* " in *" --type="*) ;; *) set -- "$@" ${BLACKTHORN_CEF_HOST_ARGS-} ;; esac
"""


def fail(message):
    print(f"repack-cef: {message}", file=sys.stderr)
    sys.exit(1)


def needed(path):
    run = subprocess.run(["readelf", "-d", path], capture_output=True, text=True)
    if run.returncode != 0:
        print(f"repack-cef: readelf could not read {path}: {run.stderr.strip()}")
        return []
    return re.findall(r"\(NEEDED\)\s+Shared library: \[([^\]]+)\]", run.stdout)


def check_needed(elfs, cef_dir, rootfs):
    lib_dirs = [
        cef_dir,
        os.path.join(rootfs, "usr/lib/x86_64-linux-gnu"),
        os.path.join(rootfs, "usr/lib"),
        os.path.join(rootfs, "usr/lib64"),
    ]
    seen = {}
    queue = list(elfs)
    unresolved = []
    while queue:
        elf = queue.pop()
        for lib in needed(elf):
            if lib in seen:
                continue
            found = next(
                (os.path.join(d, lib) for d in lib_dirs if os.path.exists(os.path.join(d, lib))),
                None,
            )
            seen[lib] = found
            if found is None:
                unresolved.append(f"{os.path.basename(elf)} -> {lib}")
            elif not found.startswith(cef_dir):
                queue.append(found)
    print(f"repack-cef: {len(seen)} libraries resolved against {rootfs}")
    if unresolved:
        fail("unresolved x86-64 libraries:\n  " + "\n  ".join(unresolved))


def extract(zip_path, dest):
    with zipfile.ZipFile(zip_path) as zf:
        for info in zf.infolist():
            name = info.filename
            if name.startswith("/") or ".." in name.split("/"):
                fail(f"unsafe archive member {name!r}")
            target = os.path.join(dest, name)
            if name.endswith("/"):
                os.makedirs(target, exist_ok=True)
                continue
            os.makedirs(os.path.dirname(target), exist_ok=True)
            with zf.open(info) as src, open(target, "wb") as out:
                shutil.copyfileobj(src, out, 1 << 20)
            mode = (info.external_attr >> 16) & 0o7777
            os.chmod(target, mode or 0o644)


def write_zip(src_dir, zip_path):
    entries = []
    for root, dirs, files in os.walk(src_dir):
        dirs.sort()
        for f in sorted(files):
            full = os.path.join(root, f)
            entries.append((os.path.relpath(full, src_dir), full))
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED, allowZip64=True) as zf:
        for arcname, full in entries:
            st = os.stat(full)
            info = zipfile.ZipInfo(arcname, date_time=(1980, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = (st.st_mode & 0xFFFF) << 16
            info.file_size = st.st_size
            with open(full, "rb") as src, zf.open(info, "w") as out:
                shutil.copyfileobj(src, out, 1 << 20)


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    if len(sys.argv) != 3:
        fail(__doc__.split("\n")[2])
    cef_root, rootfs = map(os.path.abspath, sys.argv[1:])
    manifest_path = os.path.join(cef_root, "manifest.json")
    with open(manifest_path) as f:
        manifest = json.load(f)
    archive = os.path.join(cef_root, manifest["archiveFile"])
    if sha256_file(archive) != manifest["sha256"].lower():
        fail(f"{archive} does not match the sha256 in manifest.json")

    work = tempfile.mkdtemp(prefix="cef-repack-", dir=os.getcwd())
    try:
        extract(archive, work)
        for name in WRAPPED:
            binary = os.path.join(work, name)
            if not os.path.isfile(binary):
                fail(f"{name} missing from {archive}")
            os.rename(binary, binary + ".x86_64")
            os.chmod(binary + ".x86_64", 0o755)
            extra = EXTRA_HOST if name == "btui_cef_host" else ""
            with open(binary, "w") as f:
                f.write(WRAPPER.replace("@NAME@", name).replace("@EXTRA@", extra))
            os.chmod(binary, 0o755)
        elfs = []
        for name in CHECKED:
            path = os.path.join(work, name + (".x86_64" if name in WRAPPED else ""))
            if not os.path.isfile(path):
                fail(f"{name} missing from {archive}")
            elfs.append(path)
        check_needed(elfs, work, rootfs)

        tmp_zip = archive + ".tmp"
        write_zip(work, tmp_zip)
        os.replace(tmp_zip, archive)
    finally:
        shutil.rmtree(work, ignore_errors=True)

    manifest["sha256"] = sha256_file(archive)
    with open(manifest_path, "w") as f:
        f.write(json.dumps(manifest) + "\n")
    print(
        f"repack-cef: {os.path.basename(archive)} repacked for FEX "
        f"({os.path.getsize(archive)} bytes, sha256 {manifest['sha256']})"
    )


if __name__ == "__main__":
    main()
