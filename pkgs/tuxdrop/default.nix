# TuxDrop — AirDrop-compatible file sharing for GNOME, on top of owly
# (https://github.com/antonin-biernacki/tuxdrop). Upstream builds with
# meson driving cargo through build-aux/cargo-build.sh; this recipe builds
# the workspace with cargo directly (rustconn pattern) and installs meson's
# data files by substituting the same @VARS@ data/meson.build sets, so no
# meson run is needed in the sandbox.
#
# owly comes as a git dependency pinned by rev (its crates.io releases are
# older than the daemon needs), hence importCargoLock with a local copy of
# the v0.7.0 Cargo.lock instead of cargoHash — same situation as rustconn.
#
# The GNOME Shell extension follows the halo convention (see earport): it
# is NOT installed into share/gnome-shell/extensions, which would deliver
# it declaratively. It ships under share/tuxdrop/extension for a
# user-local copy in
# ~/.local/share/gnome-shell/extensions/tuxdrop@antonin-biernacki.github.io.
# The same goes for the first-login autostart enabler
# (enable-extension.desktop): enable the extension once with
# gnome-extensions instead. tuxdrop-generator only installs for the /usr
# prefix upstream, so the isolation dropins always apply — fine on NixOS,
# user namespaces are allowed.
{
  lib,
  rustPlatform,
  callPackage,
  gettext,
  glib,
  gtk4,
  libadwaita,
  pkg-config,
  wrapGAppsHook4,
  xdg-dbus-proxy,
}:

let
  sources = callPackage ../../_sources/generated.nix { };
  version = lib.removePrefix "v" sources.tuxdrop.version;

  appId = "io.github.antonin_biernacki.TuxDrop";
  windowId = "${appId}.Send";
  extensionUuid = "tuxdrop@antonin-biernacki.github.io";
  schemaPath = "/" + lib.concatStringsSep "/" (lib.splitString "." appId) + "/";
in

rustPlatform.buildRustPackage {
  inherit version;
  pname = "tuxdrop";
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

  # Where the binaries find the translations, baked in by common/build.rs.
  TUXDROP_LOCALEDIR = placeholder "out" + "/share/locale";

  nativeBuildInputs = [
    gettext # msgfmt
    glib # glib-compile-schemas
    pkg-config
    wrapGAppsHook4
  ];
  buildInputs = [
    glib # gio crate in the daemon
    gtk4 # window crate (gtk4-rs v4_14)
    libadwaita # window crate (v1_6)
  ];

  buildPhase = ''
    runHook preBuild
    cargo build --release --frozen --offline \
      --bin tuxdrop --bin tuxdrop-daemon --bin tuxdrop-window
    runHook postBuild
  '';

  # Upstream's tests need sessions and network namespaces (see meson.build).
  doCheck = false;

  installPhase = ''
    runHook preInstall

    # Substitutes every template variable meson defines; absent ones are
    # no-ops. HOME_INSTALL stays empty outside home prefixes.
    sub() {
      mkdir -p "$(dirname "$2")"
      substitute "$1" "$2" \
        --replace @APP_ID@ "${appId}" \
        --replace @WINDOW_ID@ "${windowId}" \
        --replace @EXTENSION_UUID@ "${extensionUuid}" \
        --replace @VERSION@ "${version}" \
        --replace @DOWNLOAD_DIR@ "TuxDrop" \
        --replace @GETTEXT_DOMAIN@ "tuxdrop" \
        --replace @SCHEMA_PATH@ "${schemaPath}" \
        --replace @DAEMON@ "$out/libexec/tuxdrop-daemon" \
        --replace @WINDOW@ "$out/libexec/tuxdrop-window" \
        --replace @DBUS_PROXY@ "${xdg-dbus-proxy}/bin/xdg-dbus-proxy" \
        --replace @LOCALEDIR@ "$out/share/locale" \
        --replace @HOME_INSTALL@ ""
    }

    install -Dm755 target/release/tuxdrop        $out/bin/tuxdrop
    install -Dm755 target/release/tuxdrop-daemon $out/libexec/tuxdrop-daemon
    install -Dm755 target/release/tuxdrop-window $out/libexec/tuxdrop-window

    # French is the only catalogue upstream ships.
    mkdir -p $out/share/locale/fr/LC_MESSAGES
    msgfmt -o $out/share/locale/fr/LC_MESSAGES/tuxdrop.mo po/fr.po

    # Session units (meson's non-/usr branch): D-Bus activates the daemon,
    # so the unit carries no [Install]; the isolation dropins always apply.
    unitDir=$out/share/systemd/user
    sub data/tuxdrop-daemon.service.in      $unitDir/tuxdrop-daemon.service
    sub data/tuxdrop-dbus-proxy.service.in  $unitDir/tuxdrop-dbus-proxy.service
    sub data/tuxdrop-prepare.service.in     $unitDir/tuxdrop-prepare.service
    for unit in tuxdrop-daemon tuxdrop-dbus-proxy tuxdrop-prepare; do
      sub data/$unit.service.d/isolation.conf.in \
        $unitDir/$unit.service.d/isolation.conf
    done

    # D-Bus session activation.
    sub data/dbus.service.in $out/share/dbus-1/services/${appId}.service

    # Settings schema, compiled like gnome.post_install does.
    sub data/gschema.xml.in $out/share/glib-2.0/schemas/${appId}.gschema.xml
    glib-compile-schemas $out/share/glib-2.0/schemas

    # Icons: the app logo plus the Quick Settings symbolic states, and the
    # receive folder's icon in Files.
    iconDir=$out/share/icons/hicolor
    install -Dm644 data/icons/tuxdrop.svg \
      $iconDir/scalable/apps/${appId}.svg
    install -Dm644 data/icons/tuxdrop-symbolic.svg \
      $iconDir/symbolic/apps/${appId}-symbolic.svg
    install -Dm644 data/icons/tuxdrop-disabled-symbolic.svg \
      $iconDir/symbolic/apps/${appId}-disabled-symbolic.svg
    install -Dm644 data/icons/tuxdrop-device-symbolic.svg \
      $iconDir/symbolic/apps/${appId}-device-symbolic.svg
    install -Dm644 data/icons/tuxdrop-link-symbolic.svg \
      $iconDir/symbolic/apps/${appId}-link-symbolic.svg
    install -Dm644 data/icons/tuxdrop-folder.svg \
      $iconDir/scalable/places/${appId}-folder.svg

    # The receiver picker, hidden from the app grid (NoDisplay upstream).
    sub data/window.desktop.in $out/share/applications/${windowId}.desktop

    # "Send with TuxDrop" in Files; loaded by nautilus-python at run time.
    sub nautilus/tuxdrop.py.in $out/share/nautilus-python/extensions/tuxdrop.py

    # The shell extension, for the user-local halo install — not in
    # share/gnome-shell/extensions on purpose (see the header comment).
    extDir=$out/share/tuxdrop/extension
    sub shell-extension/metadata.json.in $extDir/metadata.json
    sub shell-extension/config.js.in $extDir/config.js
    install -Dm644 \
      shell-extension/compat.js shell-extension/daemon.js \
      shell-extension/extension.js shell-extension/icons.js \
      shell-extension/logo.js shell-extension/notifications.js \
      shell-extension/prefs.js shell-extension/visibility.js \
      shell-extension/wifiDialog.js \
      -t $extDir
    install -Dm644 \
      data/icons/tuxdrop.svg \
      data/icons/tuxdrop-symbolic.svg \
      data/icons/tuxdrop-disabled-symbolic.svg \
      data/icons/tuxdrop-ten-minutes-symbolic.svg \
      data/icons/tuxdrop-until-off-symbolic.svg \
      data/icons/tuxdrop-dot-symbolic.svg \
      data/icons/tuxdrop-near-arcs-symbolic.svg \
      data/icons/tuxdrop-far-arcs-symbolic.svg \
      -t $extDir/icons

    runHook postInstall
  '';

  meta = {
    description = "AirDrop-compatible file sharing for Linux, integrated into GNOME, on top of owly";
    homepage = "https://github.com/antonin-biernacki/tuxdrop";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "tuxdrop";
  };
}
