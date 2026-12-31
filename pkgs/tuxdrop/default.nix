# TuxDrop uses Meson for desktop integration and Cargo for its binaries.
# Keep the Shell extension in a user-installable archive.
{
  lib,
  stdenv,
  rustPlatform,
  rustc,
  cargo,
  callPackage,
  meson,
  ninja,
  gettext,
  glib,
  gtk4,
  libadwaita,
  pkg-config,
  wrapGAppsHook4,
  xdg-dbus-proxy,
  coreutils,
  runtimeShell,
  zip,
}:

let
  sources = callPackage ../../_sources/generated.nix { };
  appId = "io.github.antonin_biernacki.TuxDrop";
in

stdenv.mkDerivation {
  pname = "tuxdrop";
  version = lib.removePrefix "v" sources.tuxdrop.version;
  src = sources.tuxdrop.src;

  cargoDeps = rustPlatform.importCargoLock {
    lockFile = ./Cargo.lock;
    # The owly crates are git dependencies without lock checksums; hashes
    # over crates/<name> at the pinned rev
    # 9d4b0fe23ba0625922eb500115093a0d738da749.
    outputHashes = {
      "owly-airdrop-0.5.0" = "sha256-8OZvLsMlPrvcNdjzZZDjH9VOWb7DBGUexEAhFhpPN0s=";
      "owly-awdl-0.5.0" = "sha256-ILMMDahsMmEBn1D+rfKQbxy3AnXdtEUCc5N6Y2Odcwc=";
      "owly-radio-0.5.0" = "sha256-57EK2gYH3yoIznDTZRfugTmtsSIBsiM9FIxoXqDxTXE=";
      "owlyd-0.5.0" = "sha256-iIUhWUYN1G6eN50k1BDj8+j66ZFmuNGLahpWJ+nQBUs=";
    };
  };


  nativeBuildInputs = [
    meson
    ninja
    rustPlatform.cargoSetupHook
    rustc
    cargo
    gettext
    glib
    pkg-config
    wrapGAppsHook4
    xdg-dbus-proxy
    zip
  ];

  buildInputs = [
    glib
    gtk4
    libadwaita
  ];

  mesonBuildType = "release";

  postPatch = ''
    patchShebangs build-aux
    substituteInPlace build-aux/cargo-build.sh \
      --replace-fail '"$cargo" build' '"$cargo" build --frozen --offline'

    substituteInPlace shell-extension/meson.build \
      --replace-fail "get_option('datadir') / 'gnome-shell' / 'extensions' / ids['EXTENSION_UUID']" \
        "get_option('datadir') / 'tuxdrop' / 'extension'" \
      --replace-fail "extension_conf.set('DAEMON', get_option('prefix') / get_option('libexecdir') / 'tuxdrop-daemon')" \
        "extension_conf.set('DAEMON', 'tuxdrop-daemon')"

    # The proxy's sandbox permits executables under /usr on conventional
    # distributions. On NixOS the immutable store contains those programs.
    substituteInPlace data/tuxdrop-dbus-proxy.service.d/isolation.conf.in \
      --replace-fail "ExecPaths=/usr" "ExecPaths=/nix/store"
    printf '\nEnvironment="PATH=${coreutils}/bin"\n' >> data/tuxdrop-dbus-proxy.service.d/isolation.conf.in
    substituteInPlace data/tuxdrop-dbus-proxy.service.in \
      --replace-fail "ExecStartPost=/bin/sh" "ExecStartPost=${runtimeShell}"
  '';

  # Upstream's cargo tests require sessions and network namespaces.
  doCheck = false;

  postInstall = ''
    # The daemon is normally D-Bus activated. Preferences use its CLI name
    # for --bookmark, so a user-installed extension survives store GC.
    ln -s ../libexec/tuxdrop-daemon "$out/bin/tuxdrop-daemon"
    rm -f "$out/etc/xdg/autostart/${appId}.Enable.desktop"

    # Package a standalone extension for gnome-extensions install. Its
    # settings schema and translations travel with the user-installed copy.
    extension="$out/share/tuxdrop/extension"
    mkdir -p "$extension/schemas"
    cp "$out/share/glib-2.0/schemas/${appId}.gschema.xml" "$extension/schemas/"
    glib-compile-schemas --strict "$extension/schemas"
    (
      cd "$extension"
      zip -q -r "$out/share/tuxdrop/tuxdrop.shell-extension.zip" .
    )
  '';

  meta = {
    description = "AirDrop-compatible file sharing for Linux, integrated into GNOME, on top of owly";
    homepage = "https://github.com/antonin-biernacki/tuxdrop";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "tuxdrop";
  };
}
