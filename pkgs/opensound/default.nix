# OpenSound — unofficial Linux app (GTK 4 / libadwaita) to control and
# configure WH-1000XM5 headphones: noise cancelling, EQ, multipoint, battery
# (Rust workspace: opensound-gtk app + opensound-daemon, zbus/BlueZ).
# Tracked on upstream releases since v0.6.0, which carries the i18n
# system-locale support (en/es/de via rust-i18n, embedded at compile
# time).
#
# The lockfile ships in the git-archive source that nvfetcher fetches, so it
# is referenced from src, not vendored here.
{ lib
, rustPlatform
, callPackage
, pkg-config
, wrapGAppsHook4
, dbus
, glib
, gtk4
, libadwaita
}:

let
  sources = callPackage ../../_sources/generated.nix { };
  src = sources.opensound.src;
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "opensound";
  version = lib.removePrefix "v" sources.opensound.version;

  inherit src;

  cargoLock.lockFile = "${src}/Cargo.lock";

  # no build.rs — gresources are not used; rust-i18n embeds locales at
  # compile time from ../../locales. wrapGAppsHook4 for GTK env at runtime.
  nativeBuildInputs = [ pkg-config wrapGAppsHook4 ];
  buildInputs = [ glib gtk4 libadwaita dbus ];

  postInstall = ''
    install -Dm644 data/io.github.cpujp.OpenSound.App.desktop \
      $out/share/applications/io.github.cpujp.OpenSound.App.desktop
    install -Dm644 data/io.github.cpujp.OpenSound.App.metainfo.xml \
      $out/share/metainfo/io.github.cpujp.OpenSound.App.metainfo.xml
    # D-Bus session activation for the daemon (systemd user unit path
    # fixed to the store binary — no /usr/bin sed needed here)
    substituteInPlace data/opensound.service \
      --replace /usr/bin/ $out/bin/
    install -Dm644 data/opensound.service \
      $out/share/systemd/user/opensound.service
    substituteInPlace data/io.github.cpujp.OpenSound.service \
      --replace /usr/bin/ $out/bin/
    install -Dm644 data/io.github.cpujp.OpenSound.service \
      $out/share/dbus-1/services/io.github.cpujp.OpenSound.service
  '';

  meta = {
    description = "GTK 4 app to control Sony WH-1000XM5 headphones (NC, EQ, multipoint, battery)";
    homepage = "https://github.com/CpuJP/OpenSound";
    license = lib.licenses.gpl3Plus;
    mainProgram = "opensound";
    platforms = lib.platforms.linux;
  };
})
