#!/bin/sh
# /app/wine/bin/wine on aarch64: Hangover's wine (wine.hangover).  On a
# big.LITTLE device the game (btui_game_launcher.exe and the game it starts)
# runs on the fastest cores, the in-game UI host on the others (repack-cef.py):
# on a Snapdragon 662 this was the largest frame rate gain measured.
# BLACKTHORN_GAME_CPUS overrides it: a taskset list, or "all".
case " $* " in
  *btui_game_launcher.exe*)
    cpus=${BLACKTHORN_GAME_CPUS-$(/app/bin/blackthorn-cpus fast)}
    if [ -n "$cpus" ] && [ "$cpus" != all ] && command -v taskset >/dev/null; then
      exec taskset -c "$cpus" /app/wine/bin/wine.hangover "$@"
    fi ;;
esac
exec /app/wine/bin/wine.hangover "$@"
