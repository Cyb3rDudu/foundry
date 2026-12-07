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
, makeWrapper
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
      for app in notes photos findmy reminders session; do
        if [ -f "''${ cargoDepsCopy:-$NIX_BUILD_TOP }" ]; then :; fi
      done
      # desktop files and icons from the workspace's data/ dirs
      for dir in notes photos findmy reminders sessiond; do
        if [ -d "$sourceRoot/$dir/data" ]; then
          for f in "$sourceRoot/$dir/data"/*.desktop; do
            [ -f "$f" ] && install -Dm644 "$f" "$out/share/applications/$(basename "$f")"
          done
          for f in "$sourceRoot/$dir/data"/*.svg; do
            [ -f "$f" ] && install -Dm644 "$f" "$out/share/icons/hicolor/scalable/apps/$(basename "$f")"
          done
        fi
      done
    '';

    meta = {
      description = "iCloud apps workspace (Notes, Photos, Find My, Reminders, Drive)";
      homepage = "https://github.com/ferdousbhai/icloud-for-omarchy";
      license = lib.licenses.mit;
      platforms = lib.platforms.linux;
    };
  };

  app = name: bins: runCommand "icloud-${name}-${version}" {
    nativeBuildInputs = [ makeWrapper ];
    meta = workspace.meta // { description = "iCloud ${name}"; };
  } ''
    mkdir -p $out/bin
    for bin in ${builtins.toString bins}; do
      if [ -f "${workspace}/bin/$bin" ]; then
        cp -s "${workspace}/bin/$bin" "$out/bin/$bin"
      fi
    done
    # desktop files and icons pass through from the workspace
    for dir in "${workspace}/share/applications" "${workspace}/share/icons"; do
      if [ -d "$dir" ]; then
        mkdir -p "$out/share"
        cp -rs "$dir" "$out/share/"
      fi
    done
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
