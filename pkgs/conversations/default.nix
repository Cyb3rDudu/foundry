{ lib
, stdenv
, fetchFromGitHub
, meson
, ninja
, pkg-config
, rustPlatform
, rustc
, cargo
, cmake
, wrapGAppsHook4
, blueprint-compiler
, desktop-file-utils
, gettext
, glib
, gtk4
, libadwaita
, gst_all_1
, alsa-lib
, pipewire
, sqlcipher
}:

# Conversations is a GNOME-style Meson build: blueprint UI files, a gresource,
# i18n-merged desktop/metainfo files, a GSettings schema, a search provider,
# sounds and a D-Bus activation service, with the Rust binary built by a
# custom_target that shells out to cargo.
stdenv.mkDerivation (finalAttrs: {
  pname = "conversations";
  version = "0.1.0";

  src = fetchFromGitHub {
    owner = "riyaniii";
    repo = "Conversations";
    tag = "v${finalAttrs.version}";
    hash = "sha256-ib9+Kht2L0hj0vHrj19yso5Ltz9DFIFb6furZBJy8H8=";
  };

  cargoDeps = rustPlatform.fetchCargoVendor {
    inherit (finalAttrs) pname version src;
    hash = "sha256-vZL/NrJHlh7HzH8MvDfG0aZbfhJnyZsYG7HIevp7/AM=";
  };

  nativeBuildInputs = [
    meson
    ninja
    pkg-config
    rustPlatform.cargoSetupHook
    rustc
    cargo
    wrapGAppsHook4
    blueprint-compiler
    cmake
    rustPlatform.bindgenHook
    desktop-file-utils
    gettext
    glib
  ];

  buildInputs = [
    glib
    gtk4
    libadwaita
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gst_all_1.gst-plugins-bad
    alsa-lib
    pipewire
    sqlcipher
  ];

  # The build pins CARGO_HOME to <buildroot>/cargo-home, which would bypass
  # the vendored sources; point it at a cargo home inside the source tree
  # whose config redirects crates.io to the vendor directory.
  postPatch = ''
    substituteInPlace src/meson.build \
      --replace-fail "meson.project_build_root()  / 'cargo-home'" "meson.project_source_root() / '.cargo-home'"
  '';

  mesonBuildType = "release";

  preBuild = ''
    mkdir -p .cargo-home
    printf '[source]\nsource-crates-io = { replace-with = "vendored-sources" }\nvendored-sources = { directory = "%s/vendor" }\n' "$cargoDepsCopy" > .cargo-home/config.toml
  '';

  postInstall = ''
    # Drop the desktop entry's DBusActivatable flag: launchers would activate
    # the app over the session bus, whose service-dir scan never sees a Home
    # Manager generation flip, so activation silently fails after every
    # switch. The name-based Exec resolves over PATH instead and survives
    # switches untouched; the running app still owns its bus name.
    sed -i '/^DBusActivatable=/d' "$out/share/applications/io.github.riyaniii.Conversations.desktop"
  '';

  meta = {
    description = "Unofficial WhatsApp client for GNOME";
    homepage = "https://github.com/riyaniii/Conversations";
    license = lib.licenses.gpl3Plus;
    platforms = lib.platforms.linux;
    mainProgram = "conversations";
  };
})
