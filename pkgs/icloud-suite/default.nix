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
  '';

in
{
  icloud = app "cli" [ "icloud" "icloud-sessiond" ];
  icloud-photos = app "photos" [ "icloud-photos" ];
  icloud-findmy = app "findmy" [ "icloud-findmy" ];
  icloud-notes = app "notes" [ "icloud-notes" "icloud-notes-app" ];
  icloud-reminders = app "reminders" [ "icloud-reminders" ];
  icloud-drive = app "drive" [ "icloud-drive" ];
  icloud-suite = workspace;
}
