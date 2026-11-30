#!/usr/bin/env python3
"""aarch64 build only: assemble our linux-arm64 in-game UI runtime archive.

Usage: make-cef-arm64-runtime.py <bin dir> <x64 archive> <protocol.h> <out dir>

<bin dir> is native/btui-ingame's build output: btui_cef_host,
btui_window_control and the other btui tools, plus the CEF Release/ and
Resources/ files that the build copies next to them. The archive mirrors
upstream's btui-cef-linux-x64-<version>.zip (scripts/create-cef-linux-runtime-
package.ps1): every file of the build output, plus the files of the x64
archive that are not ELF (btui_game_launcher.exe, a Windows PE the game is
started through under Wine) and not already present. The version is the x64
archive's; protocolVersion and registryVersion come from protocol.h like
upstream's script does.

btui_cef_host becomes a small sh wrapper that pins the native binary
(btui_cef_host.bin) to the slower cores of a big.LITTLE device, see
/app/bin/blackthorn-cpus; Chromium starts its child processes through
/proc/self/exe, so they inherit the affinity and never run the wrapper.

Every NEEDED library of the host, window control and libcef.so must resolve in
the aarch64 runtime or next to them. <out dir> receives the archive and a
manifest.json with architecture "arm64"; the launcher module embeds both.
Remove this once upstream publishes a linux-arm64 runtime.
"""

import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import zipfile

HOST = "btui_cef_host"
CHECKED = ("btui_cef_host.bin", "btui_window_control", "libcef.so")
RUNTIME_LIB_DIRS = ("/usr/lib/aarch64-linux-gnu", "/usr/lib", "/app/lib")

WRAPPER = """#!/bin/sh
# Installed by the Blackthorn Flatpak on aarch64
# (flatpak/aarch64/make-cef-arm64-runtime.py). On a big.LITTLE device the
# in-game UI host runs on the slower cores, leaving the fastest ones to the game
# (/app/wine/bin/wine). BLACKTHORN_UI_CPUS overrides it: a taskset list, or
# "all". Chromium starts its child processes through /proc/self/exe, so they
# inherit the affinity without passing through this script.
here=${0%/*}
[ "$here" != "$0" ] || here=.
case $here in /*) ;; *) here=$PWD/$here ;; esac
real="$here/btui_cef_host.bin"
# The launcher's zip extraction does not keep file modes.
[ -x "$real" ] || chmod 0755 "$real"
cpus=${BLACKTHORN_UI_CPUS-$(/app/bin/blackthorn-cpus slow 2>/dev/null)}
if [ -n "$cpus" ] && [ "$cpus" != all ] && command -v taskset >/dev/null; then
  exec taskset -c "$cpus" "$real" "$@"
fi
exec "$real" "$@"
"""


def fail(message):
    print(f"make-cef-arm64-runtime: {message}", file=sys.stderr)
    sys.exit(1)


def objdump(args):
    run = subprocess.run(["objdump", *args], capture_output=True, text=True)
    if run.returncode != 0:
        fail(f"objdump {' '.join(args)}: {run.stderr.strip()}")
    return run.stdout


def check_elf(staging):
    unresolved = []
    seen = set()
    queue = [os.path.join(staging, name) for name in CHECKED]
    for path in queue:
        if "aarch64" not in objdump(["-f", path]):
            fail(f"{os.path.basename(path)} is not an aarch64 ELF file")
    while queue:
        elf = queue.pop()
        for lib in re.findall(r"^\s*NEEDED\s+(\S+)", objdump(["-p", elf]), re.M):
            if lib in seen:
                continue
            seen.add(lib)
            found = next(
                (os.path.join(d, lib) for d in (staging, *RUNTIME_LIB_DIRS)
                 if os.path.exists(os.path.join(d, lib))),
                None,
            )
            if found is None:
                unresolved.append(f"{os.path.basename(elf)} -> {lib}")
            elif found.startswith(staging):
                queue.append(found)
    print(f"make-cef-arm64-runtime: {len(seen)} libraries resolved")
    if unresolved:
        fail("unresolved libraries:\n  " + "\n  ".join(unresolved))


def is_elf(path):
    with open(path, "rb") as f:
        return f.read(4) == b"\x7fELF"


def protocol_constants(header_path):
    header = open(header_path).read()
    values = {}
    for name in ("kVersion", "kRegistryVersion"):
        m = re.search(r"constexpr\s+std::uint32_t\s+" + name + r"\s*=\s*(\d+)\s*;", header)
        if not m or int(m.group(1)) <= 0:
            fail(f"could not resolve {name} from {header_path}")
        values[name] = int(m.group(1))
    return values["kVersion"], values["kRegistryVersion"]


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
    if len(sys.argv) != 5:
        fail(__doc__.split("\n")[2])
    bin_dir, x64_zip, protocol_h, out_dir = map(os.path.abspath, sys.argv[1:])
    m = re.fullmatch(r"btui-cef-linux-x64-([A-Za-z0-9._-]{1,80})\.zip", os.path.basename(x64_zip))
    if not m:
        fail(f"cannot read the runtime version from {x64_zip}")
    version = m.group(1)
    protocol_version, registry_version = protocol_constants(protocol_h)

    staging = os.path.join(os.getcwd(), "runtime-staging")
    shutil.rmtree(staging, ignore_errors=True)
    shutil.copytree(bin_dir, staging, symlinks=False,
                    ignore=shutil.ignore_patterns("*.a", "*.o", "CMakeFiles", "*.cmake"))
    for name in (HOST, "btui_window_control", "libcef.so", "resources.pak"):
        if not os.path.isfile(os.path.join(staging, name)):
            fail(f"build output is missing {name}")
    if not os.path.isdir(os.path.join(staging, "locales")):
        fail("build output is missing the locales directory")

    # Architecture-independent files of upstream's x64 archive (the Windows
    # helper the game is launched through); never its x86-64 ELF files.
    added = []
    with zipfile.ZipFile(x64_zip) as zf:
        for info in zf.infolist():
            name = info.filename
            if name.endswith("/") or name.startswith("/") or ".." in name.split("/"):
                continue
            target = os.path.join(staging, name)
            if os.path.exists(target):
                continue
            os.makedirs(os.path.dirname(target), exist_ok=True)
            with zf.open(info) as src, open(target, "wb") as out:
                shutil.copyfileobj(src, out, 1 << 20)
            if is_elf(target):
                os.unlink(target)
                continue
            os.chmod(target, 0o644)
            added.append(name)
    if "btui_game_launcher.exe" not in added:
        fail("btui_game_launcher.exe not taken from the x64 archive")
    print(f"make-cef-arm64-runtime: {len(added)} files taken from the x64 archive: "
          + ", ".join(a for a in added if not a.startswith("locales/")))

    host = os.path.join(staging, HOST)
    os.rename(host, host + ".bin")
    os.chmod(host + ".bin", 0o755)
    with open(host, "w") as f:
        f.write(WRAPPER)
    os.chmod(host, 0o755)
    os.chmod(os.path.join(staging, "btui_window_control"), 0o755)
    check_elf(staging)

    archive_name = f"btui-cef-linux-arm64-{version}.zip"
    os.makedirs(out_dir, exist_ok=True)
    archive = os.path.join(out_dir, archive_name)
    write_zip(staging, archive)
    shutil.rmtree(staging)
    manifest = {
        "version": version,
        "platform": "linux",
        "architecture": "arm64",
        "protocolVersion": protocol_version,
        "registryVersion": registry_version,
        "archiveUrl": f"https://embedded.invalid/{archive_name}",
        "archiveFile": archive_name,
        "sha256": sha256_file(archive),
    }
    with open(os.path.join(out_dir, "manifest.json"), "w") as f:
        f.write(json.dumps(manifest) + "\n")
    print(f"make-cef-arm64-runtime: {archive_name} ({os.path.getsize(archive)} bytes, "
          f"sha256 {manifest['sha256']}, protocol {protocol_version}, registry {registry_version})")


if __name__ == "__main__":
    main()
