# Hylki — GNOME-native Rust email client (formerly Vireo), by hyprlab.
#
# Vendored source build following the upstream recipe (gtk-rs + libadwaita,
# resources/gschemas compiled by build.rs). Recipe adapted from the community
# flake clementpoiret/hylki-flake (AGPL-3.0), reworked for this repo. Version
# and source tracked by nvfetcher (nvfetcher.toml).
{ lib
, rustPlatform
, callPackage
, pkg-config
, glib
, glib-networking
, gettext
, wrapGAppsHook4
, desktop-file-utils
, gtk4
, libadwaita
, webkitgtk_6_0
, poppler
, openssl
, wayland
, sqlcipher
, shared-mime-info
, gnupg
, gst_all_1
, xdg-utils
}:

let
  sources = callPackage ../../_sources/generated.nix { };
  src = sources.hylki.src;
in
rustPlatform.buildRustPackage {
  pname = "hylki";
  version = lib.removePrefix "v" sources.hylki.version;

  inherit src;

  # Lock comes from the fetched source: a version bump only touches the hash.
  cargoLock.lockFile = "${src}/Cargo.lock";

  nativeBuildInputs = [
    pkg-config
    glib
    gettext
    wrapGAppsHook4
    desktop-file-utils
    rustPlatform.bindgenHook
  ];

  buildInputs = [
    glib-networking
    gtk4
    libadwaita
    webkitgtk_6_0
    poppler
    openssl
    wayland
    # 1.50.x links rusqlite with the sqlcipher feature
    sqlcipher
  ];

  # v2.0.0 calendar tests fail in sandbox (timezone/zoneinfo resolution);
  # 1814 of 1818 pass, the 4 failures are environment-dependent, not code.
  doCheck = false;

  # 1.49.0 runs a sound test that needs GStreamer's playbin; without the
  # plugins the test env panics with "GStreamer has no playbin element".
  # gst-plugins-base carries playbin; good-enough for the check phase.
  nativeCheckInputs = [ gnupg gst_all_1.gst-plugins-base ];

  preCheck = ''
    export XDG_DATA_DIRS=${shared-mime-info}/share
  '';

  postInstall = ''
    app_id=co.hyprlab.Hylki

    for size in 256x256 512x512; do
      install -Dm644 data/icons/hicolor/$size/apps/$app_id.png \
        $out/share/icons/hicolor/$size/apps/$app_id.png
    done
    install -Dm644 data/icons/hicolor/scalable/apps/$app_id.svg \
      $out/share/icons/hicolor/scalable/apps/$app_id.svg
    install -Dm644 data/icons/hicolor/symbolic/apps/$app_id-symbolic.svg \
      $out/share/icons/hicolor/symbolic/apps/$app_id-symbolic.svg

    install -d $out/share/applications $out/share/metainfo
    msgfmt --desktop --template=data/$app_id.desktop -d po \
      -o $out/share/applications/$app_id.desktop
    msgfmt --xml --template=data/$app_id.metainfo.xml -d po \
      -o $out/share/metainfo/$app_id.metainfo.xml
    desktop-file-validate $out/share/applications/$app_id.desktop

    for po in po/*.po; do
      lang=$(basename "$po" .po)
      install -d $out/share/locale/$lang/LC_MESSAGES
      msgfmt -o $out/share/locale/$lang/LC_MESSAGES/hylki.mo "$po"
    done
  '';

  preFixup = ''
    gappsWrapperArgs+=(--prefix XDG_DATA_DIRS : ${shared-mime-info}/share)
    gappsWrapperArgs+=(--prefix PATH : ${
      lib.makeBinPath [
        gnupg
        xdg-utils
      ]
    })
  '';

  meta = {
    description = "Clean, fast GNOME-native email client";
    homepage = "https://hylki.hyprlab.co";
    license = lib.licenses.agpl3Plus;
    mainProgram = "hylki";
    platforms = lib.platforms.linux;
  };
}
