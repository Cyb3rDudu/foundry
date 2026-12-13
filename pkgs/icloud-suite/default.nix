{ lib
, rustPlatform
, fetchFromGitHub
, pkg-config
, wrapGAppsHook4
, gtk4
, libshumate
, dbus
, glib
, pango
, gdk-pixbuf
, graphene
, sqlite
, webkitgtk_6_0
, runCommand
}:

let
  version = "0.19.0";

  src = fetchFromGitHub {
    owner = "ferdousbhai";
    repo = "icloud-for-omarchy";
    rev = "v${version}";
    hash = "sha256-xxkmXqG5fEuGOkuuwAtKr6UXgSjnMLBcRtUBbVBClhY=";
  };

  workspace = rustPlatform.buildRustPackage {
    pname = "icloud-for-omarchy-workspace";
    inherit version src;

    cargoHash = "sha256-59ZaoojOHH55byUP9s1mM0h0m8PzTahyDu9qn4P1SVo=";

    nativeBuildInputs = [ pkg-config wrapGAppsHook4 ];
    buildInputs = [ gtk4 libshumate dbus glib pango gdk-pixbuf graphene sqlite webkitgtk_6_0 ];
    buildFlags = [ "--workspace" "--bins" ];
    doCheck = false;

    postInstall = ''
      mkdir -p $out/share/applications $out/share/icons/hicolor/scalable/apps
      for app in notes photos findmy reminders; do
        for f in ${src}/$app/data/*.desktop; do
          install -Dm644 "$f" "$out/share/applications/$(basename "$f")"
        done
        for f in ${src}/$app/data/*.svg; do
          install -Dm644 "$f" "$out/share/icons/hicolor/scalable/apps/$(basename "$f")"
        done
      done
    '';

    meta = {
      description = "iCloud apps (Notes, Photos, Find My, Reminders)";
      homepage = "https://github.com/ferdousbhai/icloud-for-omarchy";
      license = lib.licenses.mit;
      platforms = lib.platforms.linux;
    };
  };

  app = name: bins: desktopBin: runCommand "icloud-${name}-${version}" { } (''
    mkdir -p "$out/bin"
    for bin in ${lib.escapeShellArgs bins}; do
      test -x "${workspace}/bin/$bin"
      ln -s "${workspace}/bin/$bin" "$out/bin/$bin"
    done
  '' + lib.optionalString (desktopBin != null) ''
    entry="icloud-${name}.desktop"
    install -Dm644 "${workspace}/share/applications/$entry" "$out/share/applications/$entry"
    sed -i 's|^Exec=.*|Exec=${workspace}/bin/${desktopBin}|' "$out/share/applications/$entry"
    icon="hicolor/scalable/apps/icloud-${name}.svg"
    install -Dm644 "${workspace}/share/icons/$icon" "$out/share/icons/$icon"
  '');

in
{
  icloud = app "cli" [ "icloud" "icloud-sessiond" ] null;
  icloud-photos = app "photos" [ "icloud-photos-app" ] "icloud-photos-app";
  icloud-findmy = app "findmy" [ "icloud-findmy-app" ] "icloud-findmy-app";
  icloud-notes = app "notes" [ "icloud-notes-app" "icloud-notes-sync" ] "icloud-notes-app";
  icloud-reminders = app "reminders" [ "icloud-reminders-app" ] "icloud-reminders-app";
  icloud-drive = app "drive" [ "icloud-sessiond" ] null;
  icloud-suite = workspace;
}
