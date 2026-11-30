{
  lib,
  rustPlatform,
  fetchFromGitHub,
  fetchcargoTarball ? null,
  pkg-config,
  blueprint-compiler,
  gettext,
  desktop-file-utils,
  wrapGAppsHook4,
  glib,
  gtk4,
  libadwaita,
  libnotify,
  libappindicator,
  libayatana-appindicator,
  gtk-vnc,
  spice-gtk,
  spice-protocol,
  vte-gtk4,
  gtksourceview5,
  libusb1,
  libvirt,
}:

# Machines — QEMU/KVM manager through libvirt (Rust + GTK4/libadwaita).
# Upstream: https://github.com/sachesi/machines
# The GResource bundle is embedded into the binary by build.rs, so only the
# GSettings schema, desktop entry, icons, translations and the polkit policy
# need installing. The postInstall mirrors upstream's `just install` with
# store paths; the app resolves the pkexec helper via ../libexec relative to
# its own executable (src/hooks.rs), which matches $out/{bin,libexec}.
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "machines";
  version = "0.2.1";

  src = fetchFromGitHub {
    owner = "sachesi";
    repo = "machines";
    tag = "v${finalAttrs.version}";
    hash = "sha256-Ez5aZh7SndAgV+GMw/FSbLe0Nx8wm3DiI5o9touWdi8=";
  };

  cargoHash = "sha256-1KKrq6ceg8hkZ+nFqrsPx6gK6DzKS7VXObutVOXUKzk=";

  # build.rs runs blueprint-compiler and glib-build-tools (gresource embed).
  nativeBuildInputs = [
    blueprint-compiler
    desktop-file-utils
    gettext # msgfmt --desktop/--xml translation merges
    pkg-config
    wrapGAppsHook4
  ];

  buildInputs = [
    glib
    gtk4
    libadwaita
    libnotify
    # tray icon support (needs an AppIndicator shell extension to show)
    libappindicator
    libayatana-appindicator
    # the -sys crates resolve these via pkg-config
    gtk-vnc # gvnc
    spice-gtk # spice-client-glib-2.0
    spice-protocol
    vte-gtk4
    gtksourceview5
    libusb1
    libvirt
  ];

  postInstall = ''
    appId=io.github.sachesi.machines
    datadir=$out/share

    # keep the pkexec-run helper out of the user PATH, like upstream
    install -Dm755 $out/bin/machines-hooks $out/libexec/machines-hooks
    rm $out/bin/machines-hooks

    install -d $out/share/polkit-1/actions
    GETTEXTDATADIRS=data msgfmt --xml --template=data/$appId.policy -d po -o - \
      | sed "s|@LIBEXECDIR@|$out/libexec|" > $out/share/polkit-1/actions/$appId.policy

    install -d $datadir/applications $datadir/metainfo
    msgfmt --desktop --template=data/$appId.desktop -d po -o $datadir/applications/$appId.desktop
    msgfmt --xml --template=data/$appId.metainfo.xml -d po -o $datadir/metainfo/$appId.metainfo.xml

    install -Dm644 data/$appId.gschema.xml $datadir/glib-2.0/schemas/$appId.gschema.xml
    install -Dm644 data/icons/hicolor/scalable/apps/$appId.svg -t $datadir/icons/hicolor/scalable/apps
    install -Dm644 data/icons/hicolor/symbolic/apps/$appId-symbolic.svg -t $datadir/icons/hicolor/symbolic/apps

    for lang in $(cat po/LINGUAS); do
      install -d $datadir/locale/$lang/LC_MESSAGES
      msgfmt -o $datadir/locale/$lang/LC_MESSAGES/machines.mo po/$lang.po
    done

    glib-compile-schemas $datadir/glib-2.0/schemas
  '';

  meta = {
    description = "QEMU/KVM virtual machines through libvirt, in GTK4/libadwaita";
    homepage = "https://github.com/sachesi/machines";
    license = lib.licenses.gpl3Plus;
    mainProgram = "machines";
    platforms = lib.platforms.linux;
  };
})
