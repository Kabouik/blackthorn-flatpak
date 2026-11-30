#!/bin/sh
# --version: the upstream launcher version, the Flatpak release and its commit.
for arg; do
  [ "$arg" = --version ] && { cat /app/share/blackthorn/version; exit 0; }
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
n=$#
while [ "$n" -gt 0 ]; do
  arg=$1; shift; n=$((n - 1))
  case $arg in
    --scale=*) scale=${arg#--scale=} ;;
    --scale) if [ "$n" -gt 0 ]; then scale=$1; shift; n=$((n - 1)); fi ;;
    *) set -- "$@" "$arg" ;;
  esac
done
[ -n "$scale" ] && set -- --force-device-scale-factor="$scale" "$@"

exec zypak-wrapper /app/lib/launcher/blackthorn-launcher "$@" \
  >>"$LOG_DIR/launcher.log" 2>&1
