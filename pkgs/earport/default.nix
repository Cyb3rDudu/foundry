# EarPort daemon — AirPods integration daemon for GNOME Shell
# (https://github.com/Anoryth/earport). Built from source with the HD
# microphone enabled, which the upstream flake omits: it passes no ffmpeg /
# pipewire deps, so its build resolves meson's `hd_mic: auto` to "disabled"
# and the "(HD)" PipeWire input never appears. Here libavcodec/libavutil and
# libpipewire are present, so the AAC decode path is compiled in.
#
# Only the daemon is packaged. The GNOME Shell extension follows the halo
# convention: a user-local copy in
# ~/.local/share/gnome-shell/extensions/earport@anoryth.github.io,
# installed via `gnome-extensions install` from the release zip — not
# declared (see hosts/halo/earport.nix).
{ lib, stdenv, callPackage, meson, ninja, pkg-config, glib, bluez, ffmpeg, pipewire }:

let
  sources = callPackage ../../_sources/generated.nix { };
in

stdenv.mkDerivation (finalAttrs: {
  pname = "earport-daemon";
  version = lib.removePrefix "v" sources.earport.version;

  src = sources.earport.src;

  nativeBuildInputs = [ meson ninja pkg-config glib ]; # glib: gdbus-codegen
  buildInputs = [ glib bluez ffmpeg pipewire ]; # bluez: l2cap.h header only

  # meson.build lives in daemon/ (mirrors the upstream flake).
  preConfigure = "cd daemon";

  # Force the HD microphone on: FFmpeg's AAC decoder + PipeWire source
  # (libavcodec, libavutil, libpipewire-0.3).
  mesonFlags = [ "-Dhd_mic=enabled" ];

  meta = {
    description = "EarPort AirPods integration daemon (with HD microphone)";
    homepage = "https://github.com/Anoryth/earport";
    license = lib.licenses.gpl3Plus;
    platforms = lib.platforms.linux;
    mainProgram = "earport-daemon";
  };
})
