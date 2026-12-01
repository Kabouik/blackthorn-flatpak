# Blackthorn Launcher — Flatpak package

Community Flatpak packaging for the [Blackthorn DAOC](https://blackthorn-daoc.com) launcher.

## Why Flatpak

- Sandboxed: runs isolated from the system, no risk of polluting your distro, declared permissions
- Self-contained: Wine and the CEF BTUI runtime are bundled — nothing to install separately
- Works on any distribution that supports Flatpak (Debian, Fedora, Arch, NixOS, Guix, Gentoo, openSUSE, SteamOS, Bazzite…)
- `flatpak update` keeps the launcher current easily without manual downloads
- Shared runtimes between all installed Flatpaks, wasting less space than AppImages that each bundle copies of every library
- Desktop integration

## What is bundled

- **Wine** — so Wine does not vary among users:
  - x86_64: [Kron4ek](https://github.com/Kron4ek/Wine-Builds) WoW64 stable 11.0
  - aarch64: [Hangover](https://github.com/AndreRH/hangover) 11.16, an ARM64 Wine running the 32-bit x86 game through Box64 (default) or FEX ([details](#aarch64-arm64-build))
- **CEF runtime** — bundled so the in-game BTUI works without a network fetch on first run (on aarch64, built from upstream's sources for arm64)

## Install

### Option A — via the repository (recommended, enables `flatpak update`)

```sh
flatpak remote-add --user blackthorn \
  https://pub-9e9ee456e8a84ce3a0ce37781fc8d8f3.r2.dev/blackthorn.flatpakrepo
flatpak install --user blackthorn com.blackthorn.daoc.Launcher
```

### Option B — standalone bundle

Download the latest `Blackthorn-Launcher-*.flatpak` from [Releases](../../releases) and install:

```sh
flatpak install --user Blackthorn-Launcher-*.flatpak
```

The bundle embeds and enables the above repository URL so `flatpak update` works after installation.

## Updating

```sh
flatpak update com.blackthorn.daoc.Launcher
```

Or let your distribution update system (e.g., GNOME Software, KDE Discover) handle it automatically.

## Options

```
flatpak run com.blackthorn.daoc.Launcher [OPTIONS]

  --scale FACTOR   Scale the launcher window alone (e.g. 0.65); the game and
                   the in-game UI keep their size.
  --no-hide        Keep the launcher visible while the game runs.
  --box64-fast     (aarch64) Faster Box64 translation for the game; it can
                   hang the game while it loads or freeze its 3D view.
  --version        Print the launcher version, the Flatpak release and its
                   commit, the in-game UI runtime and its registry version,
                   the Wine build and, on aarch64, the x86 backend.
  --help           Print this help.

Other Chromium switches are passed to the launcher as given.

Environment (set with flatpak override --user --env=NAME=VALUE):

  BLACKTHORN_SCALE=FACTOR    Default for --scale.
  BT_LAUNCHER_ENABLE_GPU=1   Draw the launcher window on the GPU (software by default).
  BTUI_CEF_MODE=0            Disable the in-game UI.
  BT_LAUNCHER_WINE_BINARY    Wine to run the game with, if none is set in the settings.
  WINEPREFIX                 Wine prefix, if none is set in the settings.

aarch64 only:

  BLACKTHORN_BOX64_FAST=1    Same as --box64-fast.
  BOX64_*                    Box64 settings; they take precedence over --box64-fast
                             (BOX64_DYNAREC_BIGBLOCK=2, BOX64_DYNAREC_CALLRET=1).
  BLACKTHORN_DXVK=0|1        The game through wined3d (0) or DXVK (1); by default
                             DXVK when a GPU offers Vulkan 1.3.
  HODLL=DLL                  32-bit x86 backend: wowbox64.dll (Box64, default)
                             or libwow64fex.dll (FEX).
  BLACKTHORN_GAME_CPUS=LIST  CPUs for the game (taskset list, or "all");
                             default: the fastest cores.
  BLACKTHORN_UI_CPUS=LIST    CPUs for the in-game UI host; default: the slowest cores.
  BLACKTHORN_CEF_HOST_ARGS   Extra arguments for the in-game UI host.
```


## Building locally

```sh
bash flatpak/setup.sh          # generates flatpak/generated-sources.json
flatpak run org.flatpak.Builder --user --install --force-clean \
  build-flatpak flatpak/com.blackthorn.daoc.Launcher.yml
```

## aarch64 (arm64) build

The same manifest also builds for aarch64. Differences from the x86_64 package:

- **Wine** is [Hangover](https://github.com/AndreRH/hangover) 11.16: an ARM64 Wine with x86 emulation inside Wine. 32-bit x86 programs run through Box64 by default (`HODLL=wowbox64.dll`, measured faster for this game); set `HODLL=libwow64fex.dll` in the environment (`flatpak override --user --env=HODLL=libwow64fex.dll com.blackthorn.daoc.Launcher`) to use FEX instead. The default prefix is `~/.local/share/blackthorn/wine-hangover` and is created in the background on first start; a prefix made by the x86_64 package cannot be reused. A different prefix can be set in the launcher settings.
- **In-game UI (CEF)**: upstream only ships it for x86-64, so this package builds the host (`btui_cef_host`, `btui_window_control`) natively for arm64 from upstream's sources against the official CEF linuxarm64 distribution of the version upstream pins (module `btui-cef-arm64`, `flatpak/aarch64/`). On a big.LITTLE device it runs on the slower cores and the game on the fastest ones (`BLACKTHORN_UI_CPUS`, `BLACKTHORN_GAME_CPUS` override; see `flatpak/aarch64/blackthorn-cpus`). To be replaced by upstream's linux-arm64 runtime when it exists.
- The launcher itself is a native arm64 Electron build.
- The game draws through [DXVK](https://github.com/doitsujin/dxvk) 2.7.1 (Direct3D 9 on Vulkan) when a GPU offers Vulkan 1.3, otherwise through wined3d (OpenGL). DXVK's `d3d9.dll` is copied into the Wine prefix at each start; `BLACKTHORN_DXVK=0` keeps wined3d.

The published repository carries both architectures, so the install commands above pick the right one.
