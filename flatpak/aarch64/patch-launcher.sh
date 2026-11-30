#!/bin/sh
# aarch64 build only; run from the launcher source tree inside the Flatpak build.
#
# The launcher's CEF target table knows linux/x64 and win32/x86; on linux/arm64
# cefRuntimeTarget() throws "BTUI CEF is unsupported" at start-up, and the
# runtime manifest check wants architecture "x64" for the linux target. The
# aarch64 package embeds our own linux-arm64 runtime (module btui-cef-arm64,
# manifest architecture "arm64"), so arm64 is mapped onto the linux-x64 target
# (same files, same launch path) and the architecture check accepts "arm64" on
# an arm64 launcher. Remove this once upstream ships a linux-arm64 runtime and
# target; each replacement must match exactly once, so an upstream change here
# fails the build loudly instead of silently.
set -eu

python3 - node-src/services/cef-coordinator.ts <<'PY'
import sys
path = sys.argv[1]
edits = [
    ('if (platform === "linux" && architecture === "x64") return "linux-x64";',
     'if (platform === "linux" && (architecture === "x64" || architecture === "arm64")) return "linux-x64";'),
    ('      manifest.architecture !== expectedArchitecture\n',
     '      manifest.architecture !==\n'
     '        (expectedPlatform === "linux" && process.arch === "arm64"\n'
     '          ? "arm64"\n'
     '          : expectedArchitecture)\n'),
]
text = open(path).read()
for old, new in edits:
    if text.count(old) != 1:
        sys.exit(f"patch-launcher: expected exactly one match in {path}, found {text.count(old)} for:\n{old}"
                 "\nupstream changed, update this script")
    text = text.replace(old, new)
open(path, "w").write(text)
print(f"patch-launcher: linux/arm64 accepted with an arm64 CEF runtime in {path}")
PY
