#!/bin/sh
# /app/wine/bin/wine on aarch64: Hangover's wine (wine.hangover).  On a
# big.LITTLE device the game (btui_game_launcher.exe and the game it starts)
# runs on the fastest cores, the in-game UI host on the others (repack-cef.py):
# on a Snapdragon 662 this was the largest frame rate gain measured.
# BLACKTHORN_GAME_CPUS overrides it: a taskset list, or "all".
#
# The game draws through DXVK (Direct3D 9 on Vulkan) when a GPU offers Vulkan
# 1.3 (blackthorn-vulkan13), else through wined3d (OpenGL).  On a Pro¹x
# (Adreno 610), standing still in the world: 14.4 fps with DXVK, about 6 with
# wined3d.  DXVK's d3d9.dll is copied into the prefix, where Wine looks for
# it, and picked with a DLL override.  BLACKTHORN_DXVK=0 keeps wined3d,
# BLACKTHORN_DXVK=1 uses DXVK without the check.
case " $* " in
  *btui_game_launcher.exe*)
    dxvk=${BLACKTHORN_DXVK-}
    if [ -z "$dxvk" ]; then
      if gpu=$(/app/bin/blackthorn-vulkan13 2>/dev/null); then
        dxvk=1; echo "blackthorn: DXVK on $gpu" >&2
      else
        dxvk=0; echo "blackthorn: no GPU with Vulkan 1.3, wined3d" >&2
      fi
    fi
    sys=${WINEPREFIX:-$HOME/.wine}/drive_c/windows/syswow64
    if [ "$dxvk" = 1 ] && [ -d "$sys" ]; then
      cmp -s /app/dxvk/x32/d3d9.dll "$sys/d3d9.dll" ||
        cp -f /app/dxvk/x32/d3d9.dll "$sys/d3d9.dll"
      export WINEDLLOVERRIDES="d3d9=n,b${WINEDLLOVERRIDES:+;$WINEDLLOVERRIDES}"
    else
      # Wine's own d3d9, even with DXVK's copy left in the prefix.
      export WINEDLLOVERRIDES="d3d9=b${WINEDLLOVERRIDES:+;$WINEDLLOVERRIDES}"
    fi
    cpus=${BLACKTHORN_GAME_CPUS-$(/app/bin/blackthorn-cpus fast)}
    if [ -n "$cpus" ] && [ "$cpus" != all ] && command -v taskset >/dev/null; then
      exec taskset -c "$cpus" /app/wine/bin/wine.hangover "$@"
    fi ;;
esac
exec /app/wine/bin/wine.hangover "$@"
