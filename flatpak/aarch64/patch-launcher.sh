#!/bin/sh
# aarch64 build only; run from the launcher source tree inside the Flatpak build.
#
# The launcher's CEF target table knows linux/x64 and win32/x86; on linux/arm64
# cefRuntimeTarget() throws "BTUI CEF is unsupported" at start-up. The aarch64
# package runs upstream's linux-x64 CEF runtime through FEX (see
# repack-cef.py), so arm64 is mapped onto that same target. Nothing else in the
# launcher looks at process.arch for CEF. Remove this once upstream ships a
# linux-arm64 runtime or adds the target itself; the build then fails here
# loudly rather than silently, so the next upstream change is noticed.
set -eu

python3 - node-src/services/cef-coordinator.ts <<'PY'
import sys
path = sys.argv[1]
old = 'if (platform === "linux" && architecture === "x64") return "linux-x64";'
new = 'if (platform === "linux" && (architecture === "x64" || architecture === "arm64")) return "linux-x64";'
text = open(path).read()
if text.count(old) != 1:
    sys.exit(f"patch-launcher: expected exactly one match in {path}, found {text.count(old)}; "
             "upstream changed, update this script")
open(path, "w").write(text.replace(old, new))
print(f"patch-launcher: linux/arm64 mapped to the linux-x64 CEF target in {path}")
PY
