# Blackthorn Launcher — Flatpak package

The Flatpak of the [Blackthorn DAOC](https://blackthorn-daoc.com) launcher started here as community packaging. It is now built and published upstream, from [daoc-blackthorn/blackthorn](https://github.com/daoc-blackthorn/blackthorn) (`apps/launcher/flatpak`), and this repository no longer makes releases.

## Install

```sh
flatpak remote-add --user --if-not-exists blackthorn-daoc \
  https://patch.blackthorn-daoc.com/flatpak/blackthorn.flatpakrepo
flatpak install --user blackthorn-daoc com.blackthorn.daoc.Launcher
```

Then `flatpak update` keeps it current. Options: `flatpak run com.blackthorn.daoc.Launcher --help`.

## Already installed from this repository?

Nothing to do: the repository here now redirects to the official one, so your next `flatpak update` switches to it and updates from it.

The redirect also hands Flatpak the official signing key, but a remote added from this repository keeps signature checks off. To turn them on (the remote is `blackthorn` if you added it by hand; `flatpak remotes` lists it):

```sh
flatpak remote-modify --user --gpg-verify blackthorn
```

## aarch64

The official repository has x86_64 builds only for now. An aarch64 install from here keeps working, and gets updates again once upstream publishes aarch64 builds. The aarch64 packaging (Hangover, Box64/FEX, DXVK) is in the git history of this repository.
