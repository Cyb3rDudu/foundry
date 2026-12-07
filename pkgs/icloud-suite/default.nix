# icloud-for-omarchy — iCloud apps (Notes, Photos, Find My, Reminders).
# One Rust workspace build; per-app wrappers expose individual packages.
# Desktop files and icons come from each app's data/ directory.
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
, runCommand
}:

let
  version = "0.17.0";

  workspace = rustPlatform.buildRustPackage {
    pname = "icloud-for-omarchy-workspace";
    inherit version;

    src = fetchFromGitHub {
      owner = "ferdousbhai";
      repo = "icloud-for-omarchy";
      rev = "v${version}";
      hash = "sha256-wzSSH1jLtLCMOsyF2wPSChvVzW0bB+5lM/2OIWplUEQ=";
    };

    cargoHash = "sha256-fMgXuKGHbyRplw+9ZCTjaXx8EH68ie9Ci6HNQE7DzmU=";

    nativeBuildInputs = [ pkg-config wrapGAppsHook4 ];
    buildInputs = [ gtk4 libshumate dbus glib pango gdk-pixbuf graphene sqlite ];
    buildFlags = [ "--workspace" "--bins" ];
    doCheck = false;

    postInstall = ''
      for desktop in "$sourceRoot"/notes/data/*.desktop "$sourceRoot"/photos/data/*.desktop "$sourceRoot"/findmy/data/*.desktop "$sourceRoot"/reminders/data/*.desktop; do
        if [ -f "$desktop" ]; then
          base="''${desktop##*/}"
          install -Dm644 "$desktop" "$out/share/applications/$base"
        fi
      done
      for dir in notes photos findmy reminders sessiond; do
        if [ -d "$sourceRoot/$dir/data" ]; then
          for svg in "$sourceRoot/$dir/data"/*.svg; do
            if [ -f "$svg" ]; then
              base="''${svg##*/}"
              install -Dm644 "$svg" "$out/share/icons/hicolor/scalable/apps/$base"
            fi
          done
        fi
      done
    '';

    meta = {
      description = "iCloud apps (Notes, Photos, Find My, Reminders)";
      homepage = "https://github.com/ferdousbhai/icloud-for-omarchy";
      license = lib.licenses.mit;
      platforms = lib.platforms.linux;
    };
  };

  app = name: bins: runCommand "icloud-${name}-${version}" { } ''
    mkdir -p $out/bin
    for bin in ${builtins.toString bins}; do
      ln -s "${workspace}/bin/$bin" "$out/bin/$bin"
    done
    ln -s "${workspace}/share" "$out/share"
  '';

in
{
  icloud = app "cli" [ "icloud" "icloud-sessiond" ];
  icloud-photos = app "photos" [ "icloud-photos-app" ];
  icloud-findmy = app "findmy" [ "icloud-findmy-app" ];
  icloud-notes = app "notes" [ "icloud-notes-app" "icloud-notes-sync" ];
  icloud-reminders = app "reminders" [ "icloud-reminders-app" ];
  icloud-drive = app "drive" [ "icloud-sessiond" ];
  icloud-suite = workspace;
}
