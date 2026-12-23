# icloud-accountd-ui — libadwaita status window + tray for the
# icloud-accountd daemon (gotk4, CGO). Same source pin as the daemon
# recipe; split because the UI needs the GTK toolchain while the
# daemon stays CGO-free and static.
{ lib
, buildGoModule
, gobject-introspection
, pkg-config
, wrapGAppsHook4
, glib
, gtk4
, libadwaita
, src
}:

buildGoModule {
  pname = "icloud-accountd-ui";
  version = "0.1.10";

  inherit src;

  subPackages = [ "cmd/icloud-accountd-ui" ];

  nativeBuildInputs = [
    pkg-config
    gobject-introspection # gotk4 generates bindings via girepository
    wrapGAppsHook4
  ];

  buildInputs = [
    glib
    gtk4
    libadwaita
  ];

  vendorHash = "sha256-Hvb9i1rdjVPeE1ZCkxfdgfw+WQTj7enlvSxTd8FSeQM=";

  # desktop entry + icons ship with the source (assets/): the Exec stays
  # a bare name — it resolves through the profile PATH at launch time,
  # so no store path is baked into the .desktop file. Tray PNGs land in
  # the hicolor sizes the UI requests by icon name.
  postInstall = ''
    install -Dm644 $src/assets/icloud-accountd-ui.desktop $out/share/applications/icloud-accountd-ui.desktop
    mkdir -p $out/share/icons/hicolor/scalable/apps
    install -m644 $src/assets/icons/*.svg $out/share/icons/hicolor/scalable/apps/
    for png in $src/assets/tray/*.png; do
      name=$(basename "$png" .png)         # icloud-accountd-green-16
      size=''${name##*-}                     # 16
      icon=''${name%-*}                      # icloud-accountd-green
      install -Dm644 "$png" $out/share/icons/hicolor/$size/apps/$icon.png
    done
  '';

  doCheck = false;

  meta = with lib; {
    description = "icloud-accountd UI (libadwaita status window + tray)";
    license = licenses.gpl2Only;
    mainProgram = "icloud-accountd-ui";
  };
}
