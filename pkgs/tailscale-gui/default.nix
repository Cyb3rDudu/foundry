# tailscale-gui-linux — system tray and window for Tailscale on Linux
# (GTK 4 / libadwaita / PyGObject), like the Windows client.
#
# Python application with no compiled artifacts: the package wraps the source
# tree and its launcher, plus icons, desktop file and metainfo. Runtime deps
# (gtk4, libadwaita, pygobject) come from the host's graphical session.
{ lib
, stdenv
, python3
, gobject-introspection
, gtk4
, libadwaita
, wrapGAppsHook4
, src
}:

let
  python = python3.withPackages (ps: with ps; [ pygobject3 ]);
in
stdenv.mkDerivation (finalAttrs: {
  pname = "tailscale-gui-linux";
  version = "unstable-${src.shortRev or "main"}";

  inherit src;

  nativeBuildInputs = [
    wrapGAppsHook4
    gobject-introspection
  ];

  buildInputs = [
    gtk4
    libadwaita
  ];

  propagatedBuildInputs = [
    python
  ];

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/bin $out/share/tailscale-gui

    # Python package
    cp -r src/tailscale_gui $out/share/tailscale-gui/tailscale_gui

    # Launcher (adjusts its sys.path to find the installed package)
    install -m 0755 bin/tailscale-gui $out/bin/tailscale-gui
    sed -i "s|here, \"..\", \"share\", \"tailscale-gui\"|here, \"..\", \"share\", \"tailscale-gui\"|" $out/bin/tailscale-gui
    # The launcher looks in ../src and ../share/tailscale-gui relative to itself
    # ../share/tailscale-gui from $out/bin resolves to $out/share/tailscale-gui — correct.

    # Icons
    mkdir -p $out/share/icons/hicolor/scalable/apps
    cp data/icons/hicolor/scalable/apps/*.svg $out/share/icons/hicolor/scalable/apps/

    # Desktop file
    mkdir -p $out/share/applications
    sed 's|@BINDIR@|/usr/bin|' data/io.github.khan_jubayer.TailscaleGui.desktop.in \
      | sed 's|/usr/bin/tailscale-gui|'$out'/bin/tailscale-gui|' \
      > $out/share/applications/io.github.khan_jubayer.TailscaleGui.desktop

    # Metainfo
    mkdir -p $out/share/metainfo
    cp data/io.github.khan_jubayer.TailscaleGui.metainfo.xml $out/share/metainfo/

    runHook postInstall
  '';

  # Wrap with GSettings schemas for the GTK/libadwaita theming
  postFixup = ''
    wrapGApp $out/bin/tailscale-gui \
      --prefix PYTHONPATH : $out/share/tailscale-gui \
      --set TAILSCALE_GUI_LAUNCHER $out/bin/tailscale-gui
  '';

  meta = {
    description = "System tray and window for Tailscale on Linux, like the Windows client (GTK 4 / libadwaita)";
    homepage = "https://github.com/khan-jubayer/tailscale-gui-linux";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "tailscale-gui";
  };
})
