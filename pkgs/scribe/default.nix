# Scribe — native GNOME Markdown editor with live WYSIWYG rendering on the
# editing buffer (Rust + GTK4 + libadwaita + GtkSourceView 5). Not in nixpkgs;
# apostrophe (the closest packaged GTK editor) is a split source/preview app,
# while Scribe renders in place, which is the point.
#
# The lockfile ships in the git-archive source that nvfetcher fetches, so it
# is referenced from src, not vendored here. Version and source are tracked
# by nvfetcher (nvfetcher.toml).
{ lib
, rustPlatform
, callPackage
, pkg-config
, wrapGAppsHook4
, glib
, gettext
, gtk4
, libadwaita
, gtksourceview5
, enchant
}:

let
  sources = callPackage ../../_sources/generated.nix { };
  src = sources.scribe.src;
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "scribe";
  version = lib.removePrefix "v" sources.scribe.version;

  inherit src;

  cargoLock.lockFile = "${src}/Cargo.lock";

  # build.rs runs glib-compile-resources over data/icons (glib); gettext for
  # gettext-rs (gettext-system); wrapGAppsHook4 for GSettings/theming env.
  nativeBuildInputs = [ pkg-config wrapGAppsHook4 glib gettext ];
  buildInputs = [ gtk4 libadwaita gtksourceview5 enchant ];

  postInstall = ''
    install -Dm644 data/io.github.gnacho.Scribe.desktop \
      $out/share/applications/io.github.gnacho.Scribe.desktop
    install -Dm644 data/io.github.gnacho.Scribe.metainfo.xml \
      $out/share/metainfo/io.github.gnacho.Scribe.metainfo.xml
    install -Dm644 data/io.github.gnacho.Scribe.gschema.xml \
      $out/share/glib-2.0/schemas/io.github.gnacho.Scribe.gschema.xml
    glib-compile-schemas $out/share/glib-2.0/schemas

    install -Dm644 data/icons/hicolor/scalable/apps/io.github.gnacho.Scribe.svg \
      $out/share/icons/hicolor/scalable/apps/io.github.gnacho.Scribe.svg
    install -Dm644 data/icons/hicolor/scalable/actions/io.github.gnacho.Scribe-preview-on-symbolic.svg \
      $out/share/icons/hicolor/scalable/actions/io.github.gnacho.Scribe-preview-on-symbolic.svg
    install -Dm644 data/icons/hicolor/scalable/actions/io.github.gnacho.Scribe-preview-off-symbolic.svg \
      $out/share/icons/hicolor/scalable/actions/io.github.gnacho.Scribe-preview-off-symbolic.svg

    # Spanish UI translation; the binary locates ../share/locale relative to
    # itself, so $out/share/locale is found automatically.
    mkdir -p $out/share/locale/es/LC_MESSAGES
    msgfmt --check -o $out/share/locale/es/LC_MESSAGES/scribe.mo po/es.po
  '';

  meta = {
    description = "Native GNOME Markdown editor with live WYSIWYG rendering";
    homepage = "https://github.com/gnacho/scribe";
    license = lib.licenses.agpl3Plus;
    mainProgram = "scribe";
    platforms = lib.platforms.linux;
  };
})
