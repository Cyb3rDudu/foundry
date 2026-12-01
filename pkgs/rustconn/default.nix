{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  cmake,
  clang,
  gettext,
  desktop-file-utils,
  wrapGAppsHook4,
  gtk4,
  libadwaita,
  vte-gtk4,
  webkitgtk_6_0,
  openssl,
  aws-lc,
  dbus,
  alsa-lib,
  glib,
  pango,
  gdk-pixbuf,
  graphene,
  cairo,
}:

# RustConn — GTK4/libadwaita connection manager (SSH/RDP/VNC/SPICE/…).
# Upstream: https://github.com/totoshko88/RustConn
# Mirrors upstream's flake.nix build: GUI with default features (embedded
# clients), CLI separately with --features full; assets from rustconn/assets.
# IronRDP is a git dependency in Cargo.lock, hence importCargoLock instead
# of cargoHash (fetchCargoTarball cannot fetch git sources).
# aws-lc-sys builds its bundled aws-lc: needs cmake + clang.
rustPlatform.buildRustPackage rec {
  pname = "rustconn";
  version = "0.24.10";

  src = fetchFromGitHub {
    owner = "totoshko88";
    repo = "RustConn";
    tag = "v${version}";
    hash = "sha256-AfcGyjuIF+kRjDuhjxWqKa4mUuq1EDLE6apq8oXrou8=";
  };

  cargoDeps = rustPlatform.importCargoLock {
    lockFile = ./Cargo.lock;
  };

  nativeBuildInputs = [
    clang
    cmake
    desktop-file-utils
    gettext
    pkg-config
    wrapGAppsHook4
  ];

  buildInputs = [
    alsa-lib
    cairo
    dbus
    gdk-pixbuf
    glib
    graphene
    gtk4
    libadwaita
    openssl
    # nixpkgs' cargo-setup-hook exports AWS_LC_SYS_USE_SYSTEM=1 for all
    # rust builds; aws-lc-sys (via rustls) needs the system lib present
    # or it panics. importCargoLock builds cannot use default-crate-
    # overrides, so provide aws-lc directly.
    aws-lc
    pango
    vte-gtk4
    webkitgtk_6_0
  ];

  # GUI: default features (all embedded clients);
  # CLI: --features full (connect, secret-management, SFTP commands).
  buildPhase = ''
    runHook preBuild
    cargo build --release --frozen --offline -p rustconn
    cargo build --release --frozen --offline -p rustconn-cli --features full
    runHook postBuild
  '';

  # The GUI crate compiles its .po catalogues at build time.
  RUSTCONN_SKIP_LOCALE_BUILD = "0";

  doCheck = false; # argon2 property tests, ~2 min, not meaningful for installs

  installPhase = ''
    runHook preInstall
    install -Dm755 target/release/rustconn $out/bin/rustconn
    install -Dm755 target/release/rustconn-cli $out/bin/rustconn-cli
    install -Dm644 rustconn/assets/io.github.totoshko88.RustConn.desktop \
      $out/share/applications/io.github.totoshko88.RustConn.desktop
    install -Dm644 rustconn/assets/icons/hicolor/scalable/apps/io.github.totoshko88.RustConn.svg \
      $out/share/icons/hicolor/scalable/apps/io.github.totoshko88.RustConn.svg
    install -Dm644 rustconn/assets/io.github.totoshko88.RustConn.metainfo.xml \
      $out/share/metainfo/io.github.totoshko88.RustConn.metainfo.xml
    runHook postInstall
  '';

  meta = {
    description = "GTK4/libadwaita connection manager for SSH, RDP, VNC, SPICE, Telnet, Serial, Kubernetes";
    homepage = "https://github.com/totoshko88/RustConn";
    license = lib.licenses.gpl3Plus;
    platforms = lib.platforms.linux;
    mainProgram = "rustconn";
  };
}
