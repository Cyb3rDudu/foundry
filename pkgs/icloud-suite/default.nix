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
, aws-lc
, curl
, runCommand
}:

let
  version = "0.25.0";

  src = fetchFromGitHub {
    owner = "ferdousbhai";
    repo = "icloud-for-omarchy";
    rev = "v${version}";
    hash = "sha256-jxnJKGfZ4GnmhyWFg2glUCm51Ip/BrPwmB2dIjHoQj4=";
  };

  # omui (the workspace's UI kit, a cargo git dependency) draws header bars
  # without window buttons: Omarchy's compositor closes and arranges windows.
  # Under GNOME the same CSD windows carry no close or maximize affordance
  # at all. window-buttons.patch turns the buttons on for exactly one header
  # bar per window — the title-bar header of single-pane windows, the content
  # header of split windows — so they sit top-right of the content and
  # nowhere else. The styling comes from omui itself with the 0.7.1 bump this
  # upstream release pins: the theme ships windowcontrols > button rules now,
  # so the old vendored-CSS patch is gone.

  workspace = rustPlatform.buildRustPackage {
    pname = "icloud-for-omarchy-workspace";
    inherit version src;

    patches = [ ./window-buttons.patch ];
    cargoHash = "sha256-zpV4eaMJb1BMTgnrUtYBLzLO0JfHqDHgVwLBOV+4nps=";
    nativeBuildInputs = [ pkg-config wrapGAppsHook4 ];
    buildInputs = [ gtk4 libshumate dbus glib pango gdk-pixbuf graphene sqlite webkitgtk_6_0 aws-lc curl ];
    buildFlags = [ "--workspace" "--bins" ];
    doCheck = false;

    postInstall = ''
      mkdir -p $out/share/applications $out/share/icons/hicolor/scalable/apps
      for app in notes photos findmy reminders calendar contacts mail; do
        for f in ${src}/$app/data/*.desktop; do
          install -Dm644 "$f" "$out/share/applications/$(basename "$f")"
        done
        for f in ${src}/$app/data/*.svg; do
          install -Dm644 "$f" "$out/share/icons/hicolor/scalable/apps/$(basename "$f")"
        done
      done
      # The session daemon's hidden desktop entry and its D-Bus activation
      # file (upstream ships both in the icloud package), with the Exec
      # paths pointed at this output.
      install -Dm644 ${src}/sessiond/data/icloud-session.desktop \
        "$out/share/applications/icloud-session.desktop"
      sed -i 's|^Exec=.*|Exec=$out/bin/icloud auth sign-in|' \
        "$out/share/applications/icloud-session.desktop"
      install -Dm644 ${src}/sessiond/data/io.github.ferdousbhai.ICloudSession.service \
        "$out/share/dbus-1/services/io.github.ferdousbhai.ICloudSession.service"
      sed -i 's|^Exec=.*|Exec=$out/bin/icloud-sessiond|' \
        "$out/share/dbus-1/services/io.github.ferdousbhai.ICloudSession.service"
    '';

    meta = {
      description = "iCloud apps (Notes, Photos, Find My, Reminders, Mail, Calendar, Contacts)";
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
    # Exec stays name-based: resolved through PATH at launch, so a profile
    # switch is picked up immediately. An absolute store path here would be
    # cached by gnome-shell's app info across switches and keep launching
    # the old build.
    sed -i 's|^Exec=.*|Exec=${desktopBin}|' "$out/share/applications/$entry"
    icon="hicolor/scalable/apps/icloud-${name}.svg"
    install -Dm644 "${workspace}/share/icons/$icon" "$out/share/icons/$icon"
  '');

in
{
  icloud = app "cli" [ "icloud" "icloud-sessiond" "icloud-session-signin" ] null;
  icloud-photos = app "photos" [ "icloud-photos-app" ] "icloud-photos-app";
  icloud-findmy = app "findmy" [ "icloud-findmy-app" ] "icloud-findmy-app";
  icloud-notes = app "notes" [ "icloud-notes-app" "icloud-notes-sync" ] "icloud-notes-app";
  icloud-reminders = app "reminders" [ "icloud-reminders-app" ] "icloud-reminders-app";
  icloud-calendar = app "calendar" [ "icloud-calendar-app" ] "icloud-calendar-app";
  icloud-contacts = app "contacts" [ "icloud-contacts-app" ] "icloud-contacts-app";
  icloud-mail = app "mail" [ "icloud-mail-app" ] "icloud-mail-app";
  icloud-drive = app "drive" [ "icloud-sessiond" ] null;
  icloud-suite = workspace;
}
