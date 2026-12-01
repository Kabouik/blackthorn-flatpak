#!/bin/sh
usage() {
  cat <<'EOF'
Usage: flatpak run com.blackthorn.daoc.Launcher [OPTIONS]

  --scale FACTOR   Scale the launcher window alone (e.g. 0.65); the game and
                   the in-game UI keep their size.
  --no-hide        Keep the launcher visible while the game runs.
EOF
  [ "$(uname -m)" = aarch64 ] && cat <<'EOF'
  --box64-fast     Faster Box64 translation for the game; it can hang the
                   game while it loads or freeze its 3D view.
EOF
  cat <<'EOF'
  --version        Print the launcher version, the Flatpak release and its
                   commit, the in-game UI runtime and its registry version,
                   and the Wine build.
  --help           Print this help.

Other Chromium switches are passed to the launcher as given.

Environment (set with flatpak override --user --env=NAME=VALUE):

  BLACKTHORN_SCALE=FACTOR    Default for --scale.
  BT_LAUNCHER_ENABLE_GPU=1   Draw the launcher window on the GPU (software by default).
  BTUI_CEF_MODE=0            Disable the in-game UI.
  BT_LAUNCHER_WINE_BINARY    Wine to run the game with, if none is set in the settings.
  WINEPREFIX                 Wine prefix, if none is set in the settings.
EOF
  [ "$(uname -m)" = aarch64 ] && cat <<'EOF'
  BLACKTHORN_BOX64_FAST=1    Same as --box64-fast.
  BOX64_*                    Box64 settings; they take precedence over --box64-fast.
  BLACKTHORN_DXVK=0|1        The game through wined3d (0) or DXVK (1); by default
                             DXVK when a GPU offers Vulkan 1.3.
  HODLL=DLL                  32-bit x86 backend: wowbox64.dll (Box64, default)
                             or libwow64fex.dll (FEX).
  BLACKTHORN_GAME_CPUS=LIST  CPUs for the game (taskset list, or "all");
                             default: the fastest cores.
  BLACKTHORN_UI_CPUS=LIST    CPUs for the in-game UI host; default: the slowest cores.
  BLACKTHORN_CEF_HOST_ARGS   Extra arguments for the in-game UI host.
EOF
}

for arg; do
  case $arg in
    --version)
      cat /app/share/blackthorn/version
      # The 32-bit x86 backend this run would use (see HODLL below).
      [ "$(uname -m)" != aarch64 ] || echo "x86 backend: ${HODLL:-wowbox64.dll}"
      exit 0 ;;
    --help) usage; exit 0 ;;
  esac
done

export TMPDIR="${XDG_RUNTIME_DIR}/app/${FLATPAK_ID}"
export PATH="/app/wine/bin:$PATH"

# Restore host-style XDG dirs so the app config lands in the expected
# Flatpak data location rather than wherever the sandbox defaults to.
export XDG_CONFIG_HOME="${HOME}/.config"
export XDG_DATA_HOME="${HOME}/.local/share"
export XDG_CACHE_HOME="${HOME}/.cache"

# LANG and LC_* are passed through automatically by Flatpak's locale
# passthrough and must not be overridden here — Wine needs them to select
# the correct keyboard layout DLL and codepage for dead key composition.

# Redirect output to a log file. Writing to a closed Flatpak pipe on exit
# triggers write EIO in Electron's uncaughtException handler, which shows a
# spurious error dialog. A real file is not subject to EIO on shutdown.
mkdir -p "${XDG_CONFIG_HOME}/com.blackthorn"

LOG_DIR="${XDG_CACHE_HOME}/blackthorn"
mkdir -p "$LOG_DIR"

# aarch64: Wine is Hangover (see the hangover module in the manifest); the
# in-game UI host is our native arm64 build (module btui-cef-arm64), pinned to
# the slower cores by a wrapper inside the CEF runtime, which needs nothing
# from here.
if [ "$(uname -m)" = aarch64 ]; then
  # 32-bit x86 backend inside Hangover: wowbox64.dll (Box64, measured faster
  # for this game) or libwow64fex.dll (FEX). A HODLL set by the user wins.
  export HODLL="${HODLL:-wowbox64.dll}"
  # A Hangover prefix is an ARM64 prefix and cannot share a path with an x86-64
  # Wine prefix, so the default lives apart from ~/.wine. A prefix set in the
  # launcher settings (linuxWinePrefix) still takes precedence over WINEPREFIX.
  export WINEPREFIX="${WINEPREFIX:-${XDG_DATA_HOME}/blackthorn/wine-hangover}"
  # Creating the prefix takes longer on a phone than the launcher's 45 s Wine
  # pre-launch check allows, so start it in the background on first run.
  if [ ! -e "${WINEPREFIX}/system.reg" ]; then
    mkdir -p "$WINEPREFIX"
    WINEDEBUG=-all nohup /app/wine/bin/wine wineboot --init \
      >>"$LOG_DIR/wineboot.log" 2>&1 &
  fi
fi

# --scale FACTOR (or --scale=FACTOR): the launcher window alone at that scale,
# e.g. 0.65 when the desktop scale makes it larger than the screen.  The game
# and the in-game UI are not affected.  BLACKTHORN_SCALE sets a default.
scale=${BLACKTHORN_SCALE-}
box64_fast=${BLACKTHORN_BOX64_FAST-}
n=$#
while [ "$n" -gt 0 ]; do
  arg=$1; shift; n=$((n - 1))
  case $arg in
    --scale=*) scale=${arg#--scale=} ;;
    --scale) if [ "$n" -gt 0 ]; then scale=$1; shift; n=$((n - 1)); fi ;;
    --box64-fast) box64_fast=1 ;;
    --box64-safe) ;;  # the default now; accepted for old launchers
    *) set -- "$@" "$arg" ;;
  esac
done
[ -n "$scale" ] && set -- --force-device-scale-factor="$scale" "$@"

# aarch64, --box64-fast: faster Box64 translation for the game.  On a Pro¹x
# (Snapdragon 662), standing still in the world: 19.3 fps median with these,
# 12.7 without.  Both can hang the game while it loads or freeze its 3D view
# (seen in 3 of 6 tries), and each alone was no faster than neither, so they
# are off unless asked for.  BOX64_DYNAREC_WAIT=0 is left out: the game never
# drew a frame with it ("Ask to run at NULL").
if [ "$(uname -m)" = aarch64 ] && [ "${box64_fast:-0}" = 1 ]; then
  export BOX64_DYNAREC_BIGBLOCK="${BOX64_DYNAREC_BIGBLOCK:-2}"
  export BOX64_DYNAREC_CALLRET="${BOX64_DYNAREC_CALLRET:-1}"
fi

exec zypak-wrapper /app/lib/launcher/blackthorn-launcher "$@" \
  >>"$LOG_DIR/launcher.log" 2>&1
