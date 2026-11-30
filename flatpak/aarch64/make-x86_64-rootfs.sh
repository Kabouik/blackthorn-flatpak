#!/usr/bin/env bash
# aarch64 CI only; runs on the build host, not inside the Flatpak sandbox.
#
# Build the x86-64 library root that FEX uses to run upstream's linux-x64 CEF
# runtime (btui_cef_host) inside the aarch64 Flatpak. The root is the x86_64
# org.freedesktop.Platform 24.08 runtime, the same release as the aarch64
# runtime the app runs on, minus what a Chromium/CEF binary cannot use (Mesa
# drivers and LLVM, GStreamer, PipeWire, FFmpeg, Python, programs, docs).
# Anything FEX does not find in this root it reads from the sandbox itself:
# fonts, /etc, shared data. The result is a plain tree (FEX re-roots absolute
# symlinks that leave the root badly), with /lib and /lib64 as relative
# symlinks into usr/, like the runtime's own layout.
#
# Usage: make-x86_64-rootfs.sh <runtime files dir> <output .tar.gz>
#   e.g. /var/lib/flatpak/runtime/org.freedesktop.Platform/x86_64/24.08/active/files
# The tarball is reproducible for a given runtime commit so flatpak-builder can
# cache the module that unpacks it.
set -euo pipefail

files=$1
out=$2
test -d "$files/lib/x86_64-linux-gnu" || { echo "$files is not an x86_64 runtime" >&2; exit 1; }

# Paths are relative to the runtime's files/ directory (mounted at /usr).
excludes=(
  ./bin ./sbin ./libexec ./include ./src
  ./lib/debug ./lib/cmake ./lib/pkgconfig './lib/python3*'
  ./lib/x86_64-linux-gnu/cmake ./lib/x86_64-linux-gnu/pkgconfig
  ./lib/x86_64-linux-gnu/dri ./lib/x86_64-linux-gnu/gallium-pipe ./lib/x86_64-linux-gnu/vdpau
  ./lib/x86_64-linux-gnu/GL ./lib/x86_64-linux-gnu/gstreamer-1.0
  ./lib/x86_64-linux-gnu/pipewire-0.3 ./lib/x86_64-linux-gnu/spa-0.2
  ./lib/x86_64-linux-gnu/girepository-1.0 ./lib/x86_64-linux-gnu/gtk-4.0
  './lib/x86_64-linux-gnu/libLLVM*' './lib/x86_64-linux-gnu/libclang*' './lib/x86_64-linux-gnu/libLTO*'
  './lib/x86_64-linux-gnu/libgallium*' './lib/x86_64-linux-gnu/libgst*'
  './lib/x86_64-linux-gnu/libpipewire*' './lib/x86_64-linux-gnu/libspa*'
  './lib/x86_64-linux-gnu/libvdpau*' './lib/x86_64-linux-gnu/libva.so*' './lib/x86_64-linux-gnu/libva-*'
  './lib/x86_64-linux-gnu/libvulkan*' './lib/x86_64-linux-gnu/libVk*'
  './lib/x86_64-linux-gnu/libavcodec*' './lib/x86_64-linux-gnu/libavformat*' './lib/x86_64-linux-gnu/libavutil*'
  './lib/x86_64-linux-gnu/libavfilter*' './lib/x86_64-linux-gnu/libavdevice*'
  './lib/x86_64-linux-gnu/libswscale*' './lib/x86_64-linux-gnu/libswresample*' './lib/x86_64-linux-gnu/libpostproc*'
  './lib/x86_64-linux-gnu/libpython*' './lib/x86_64-linux-gnu/libgtk-4*'
  '*.a' '*.la'
  ./share/doc ./share/man ./share/info ./share/locale ./share/gtk-doc ./share/icons ./share/themes
  ./share/mime ./share/glib-2.0 ./share/gir-1.0 ./share/vala ./share/aclocal ./share/pkgconfig
  ./share/bash-completion ./share/zsh ./share/fish ./share/cmake ./share/gdb ./share/applications
  ./share/dbus-1 ./share/vulkan ./share/pipewire ./share/wireplumber ./share/gstreamer-1.0
  './share/python3*' ./share/gettext './share/gettext-*' ./share/licenses ./share/metainfo ./share/xml
  ./share/thumbnailers ./share/gtk-4.0 ./share/drirc.d ./share/vdpau ./share/libdrm ./share/i18n
  ./share/pixmaps ./share/gnome ./share/sounds ./share/polkit-1 ./share/dconf ./share/emacs
  ./share/nano ./share/vim ./share/readline ./share/tabset ./share/mythes ./share/hunspell ./share/hyphen
)

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/usr"
exclude_args=()
for e in "${excludes[@]}"; do exclude_args+=(--exclude="$e"); done
tar -C "$files" "${exclude_args[@]}" -cf - . | tar -C "$tmp/usr" -xf -

ln -s usr/lib "$tmp/lib"
if [ -e "$tmp/usr/lib64" ]; then
  ln -s usr/lib64 "$tmp/lib64"
else
  ln -s usr/lib/x86_64-linux-gnu "$tmp/lib64"
fi
test -e "$tmp/lib64/ld-linux-x86-64.so.2" || { echo "no x86-64 dynamic loader in the root" >&2; exit 1; }

tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -C "$tmp" -cf - . | gzip -n -1 > "$out"

echo "x86-64 root: $(du -sh "$tmp" | cut -f1) unpacked, $(du -h "$out" | cut -f1) packed"
echo "largest files:"
# No pipe into head: with pipefail, sort would die of SIGPIPE and fail the script.
find "$tmp" -type f -printf '%s %P\n' | sort -rn | awk 'NR <= 25 {printf "  %6.1f MB  %s\n", $1/1048576, $2}'
