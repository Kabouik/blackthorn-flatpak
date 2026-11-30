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

- **Wine** — [Kron4ek](https://github.com/Kron4ek/Wine-Builds) WoW64 stable 11.0 so wine does not vary among users
- **CEF runtime** — bundled so the in-game BTUI works without a network fetch on first run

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

## Launcher window scale

`--scale` sets the scale of the launcher window alone, without changing the
game or the in-game UI, e.g. when the desktop scale makes the launcher larger
than the screen:

```sh
flatpak run com.blackthorn.daoc.Launcher --scale 0.65
```

`BLACKTHORN_SCALE` sets a default (`flatpak override --user --env=BLACKTHORN_SCALE=0.65 com.blackthorn.daoc.Launcher`).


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
- The game uses wined3d (OpenGL); DXVK is not bundled.

The published repository carries both architectures, so the install commands above pick the right one.
