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
  version = "0.1.0";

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

  vendorHash = "sha256-weJQle6vhWTwmhNHRDRZjv1ZUZEK6VpWvf1Wg5mVBRk=";

  doCheck = false;

  meta = with lib; {
    description = "icloud-accountd UI (libadwaita status window + tray)";
    license = licenses.gpl2Only;
    mainProgram = "icloud-accountd-ui";
  };
}
