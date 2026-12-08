# Blackthorn Launcher — Flatpak package

The Flatpak of the [Blackthorn DAOC](https://blackthorn-daoc.com) launcher started here as community packaging. It is now built and published upstream, from [daoc-blackthorn/blackthorn](https://github.com/daoc-blackthorn/blackthorn) (`apps/launcher/flatpak`), for x86_64 and aarch64, and this repository no longer makes releases.

## Install

```sh
# Flathub runtime
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

# Add the Blackthorn repo
flatpak remote-add --user --if-not-exists blackthorn-daoc https://patch.blackthorn-daoc.com/flatpak/blackthorn.flatpakrepo

# Install
flatpak install --user blackthorn-daoc com.blackthorn.daoc.Launcher
```

Then `flatpak update` keeps it current. Options: `flatpak run com.blackthorn.daoc.Launcher --help`.

## Already installed from this repository?

Nothing to do: the repository here now redirects to the official one, so your next `flatpak update` switches to it and updates from it.

The redirect also hands Flatpak the official signing key, but a remote added from this repository keeps signature checks off. To turn them on (the remote is `blackthorn` if you added it by hand; `flatpak remotes` lists it):

```sh
flatpak remote-modify --user --gpg-verify blackthorn
```

## Installed from a .flatpak file?

The [releases](https://github.com/Kabouik/blackthorn-flatpak/releases) here still carry `.flatpak` files of each upstream release, which upstream does not publish. Installing one adds the official repository as its origin (`launcher-origin`), so `flatpak update` keeps it current from there. To turn on signature checks for it:

```sh
flatpak remote-modify --user --gpg-verify --gpg-import=<(curl -fsSL \
  https://patch.blackthorn-daoc.com/flatpak/blackthorn.flatpakrepo | sed -n 's/^GPGKey=//p' | base64 -d) \
  launcher-origin
```
