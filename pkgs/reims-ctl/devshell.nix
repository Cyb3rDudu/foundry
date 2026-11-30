# Dev shell for the reims-vgpu/QEMU Wayland rebuild (stage-2 groundwork).
# Reproduces the Ubuntu/pacman dev package list from scripts/install-ctl.sh
# (apt_pkgs/pacman_pkgs) on NixOS. /tmp/clang-shim (raw clang) must sit in
# PATH BEFORE the wrapped clang — the firmware ROM needs it.
{ pkgs ? import <nixpkgs> { } }:
pkgs.mkShell {
  nativeBuildInputs = with pkgs; [
    cmake
    ninja
    pkg-config
    python3
    flex
    bison
    meson
    clang
    lld
    binutils
    git
    curl
    wayland-scanner
  ];
  buildInputs = with pkgs; [
    glib
    pixman
    libslirp
    zlib
    bzip2
    dtc
    libusb1
    vulkan-loader
    vulkan-headers
    # SDL3 video backends (build-time decision!):
    wayland
    libxkbcommon
    libdecor
    libxcb
    xcb-util-cursor
    libx11
    libxext
    libxrandr
    libxcursor
    libxi
    libxfixes
    libxscrnsaver
    libxtst
    mesa
    libdrm
    dbus
    systemd
    libGL
    # QEMU audio backends (optional, but the installer checks for them):
    pipewire
    libpulseaudio
    alsa-lib
  ];
}
# Note: wayland-scanner is MANDATORY (nativeBuildInputs) — SDL3 generates
# its Wayland protocol C files with it at build time; without it the
# Wayland driver is silently skipped (only dummy/offscreen/x11 remain).
# Likewise: missing libxcb headers → the Vulkan utils fail to compile.
# The build runs with: nix-shell devshell.nix --run 'bash scripts/install-ctl.sh --yes'
# (rustup provides the pinned 1.98.1 from rust-toolchain.toml).
