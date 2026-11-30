# Zotero — reference manager.
#
# Packages the official stable Linux tarball; nixpkgs lags behind upstream.
# Version and source are tracked
# by nvfetcher (nvfetcher.toml: github tags of zotero/zotero → release
# tarball URL). The tarball ships the whole XULRunner stack; only the
# executable's ELF interpreter is patched, everything else stays byte-identical
# and system libraries resolve at runtime via LD_LIBRARY_PATH.
#
# autoPatchelfHook MUST NOT touch the bundled libraries: patchelf's RUNPATH
# insertion corrupts Mozilla DSOs with section layouts like libgkcodecs.so —
# dlopen then segfaults because the .init_array entry is never relocated
# (verified: pristine dlopen OK, patched dlopen SIGSEGV at the raw addend).
{ lib
, stdenv
, callPackage
, makeWrapper
, patchelf
, wrapGAppsHook3
, alsa-lib
, at-spi2-atk
, at-spi2-core
, atk
, cairo
, cups
, dbus
, expat
, fontconfig
, freetype
, gdk-pixbuf
, glib
, gtk3
, libdrm
, libGL
, libnotify
, libpulseaudio
, libx11
, libxcb
, libxcomposite
, libxcursor
, libxdamage
, libxext
, libxfixes
, libxi
, libxrandr
, libxrender
, libxt
, pango
}:

let
  sources = callPackage ../../_sources/generated.nix { };

  # Runtime lookup path for the system libraries the bundle links against
  # (GTK/X11/ALSA/…). NSS/NSPR/SQLite ship inside the tarball and are loaded
  # by absolute path from dependentlibs.list, so they are deliberately absent.
  runtimeLibs = [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    atk
    cairo
    cups
    dbus
    expat
    fontconfig
    freetype
    gdk-pixbuf
    glib
    gtk3
    libdrm
    libGL
    libnotify
    libpulseaudio
    libx11
    libxcb
    libxcomposite
    libxcursor # for the bundled glxtest GPU probe
    libxdamage
    libxext
    libxfixes
    libxi
    libxrandr
    libxrender
    libxt
    pango
    stdenv.cc.cc.lib # libstdc++ for zotero-bin/libgkcodecs
  ];
in
stdenv.mkDerivation {
  pname = "zotero";
  version = sources.zotero.version;

  inherit (sources.zotero) src;

  sourceRoot = "Zotero_linux-x86_64";

  nativeBuildInputs = [
    makeWrapper
    patchelf
    wrapGAppsHook3
  ];

  buildInputs = runtimeLibs;

  dontBuild = true;
  dontConfigure = true;
  dontWrapGApps = true; # gappsWrapperArgs is consumed manually below

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib/zotero
    cp -r ./* $out/lib/zotero/
    chmod +x $out/lib/zotero/zotero $out/lib/zotero/zotero-bin

    # Only patch the executable's interpreter (no /lib64 on NixOS). This
    # patchelf mode leaves the load layout intact; bundled DSOs stay pristine.
    patchelf --set-interpreter ${stdenv.cc.bintools.dynamicLinker} \
      $out/lib/zotero/zotero-bin

    for size in 32 64 128; do
      install -Dm644 $out/lib/zotero/icons/icon''${size}.png \
        $out/share/icons/hicolor/''${size}x''${size}/apps/zotero.png
    done
    install -Dm644 $out/lib/zotero/icons/symbolic.svg \
      $out/share/icons/hicolor/symbolic/apps/zotero-symbolic.svg

    mkdir -p $out/share/applications
    cat > $out/share/applications/zotero.desktop <<EOF
    [Desktop Entry]
    Type=Application
    Name=Zotero
    Exec=zotero %U
    Icon=zotero
    Terminal=false
    Categories=Office;Database;
    MimeType=x-scheme-handler/zotero;application/x-research-info-systems;text/x-research-info-systems;text/ris;application/x-endnote-refer;application/x-inst-for-Scientific-info;application/mods+xml;application/rdf+xml;application/x-bibtex;text/x-bibtex;application/marc;application/vnd.citationstyles.style+xml
    StartupWMClass=Zotero
    EOF

    runHook postInstall
  '';

  # Wrap the upstream launcher script; it exports the MOZ_* environment and
  # execs zotero-bin. LD_LIBRARY_PATH resolves the system sonames (the
  # executable has no RPATH, bundled libs load by absolute path).
  # No -datadir: the default data dir is ~/Zotero, which must stay writable
  # (axiom mounts ~/Zotero/storage read-only for its blob lane).
  postFixup = ''
    makeWrapper $out/lib/zotero/zotero $out/bin/zotero \
      "''${gappsWrapperArgs[@]}" \
      --prefix PATH : ${lib.makeBinPath [ glib ]} \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeLibs} \
      --set-default MOZ_ENABLE_WAYLAND 1
  '';

  meta = {
    description = "Collect, organize, cite and share research sources";
    homepage = "https://www.zotero.org";
    license = lib.licenses.agpl3Plus;
    platforms = [ "x86_64-linux" ];
    mainProgram = "zotero";
  };
}
