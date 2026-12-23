# Executioner — agentic pentesting environment: AI agent teams, visual
# workflows and local tools, 100% local (Electron desktop app).
# Upstream publishes Linux release artifacts instead of consumable source
# builds (Electron, prebuilt runtime); this repackages the .deb, which
# carries the binary, the bundled runtime, the desktop file and the icon.
{ lib
, stdenv
, callPackage
, autoAddDriverRunpath
, autoPatchelfHook
, dpkg
, imagemagick
, alsa-lib
, atk
, at-spi2-atk
, at-spi2-core
, cairo
, cups
, dbus
, expat
, glib
, gtk3
, libdrm
, libglvnd
, libxkbcommon
, mesa
, nspr
, nss
, pango
, systemd
, libx11
, libxcomposite
, libxdamage
, libxext
, libxfixes
, libxrandr
, libxcb
}:

let
  sources = callPackage ../../_sources/generated.nix { };
in
stdenv.mkDerivation (finalAttrs: {
  pname = "executioner";
  version = sources.executioner.version;

  src = sources.executioner.src;

  # autoPatchelf must run first: it replaces the RUNPATH wholesale, which
  # would drop the driver link. With autoAddDriverRunpath sourced after it,
  # addDriverRunpath runs last in postFixup and prepends
  # /run/opengl-driver/lib, so Electron's runtime dlopen of libEGL.so.1
  # finds the host driver (AMD on halo, NVIDIA on carrier).
  nativeBuildInputs = [ autoPatchelfHook autoAddDriverRunpath dpkg imagemagick ];
  buildInputs = [
    alsa-lib
    atk
    at-spi2-atk
    at-spi2-core
    cairo
    cups
    dbus
    expat
    glib
    gtk3
    libdrm
    libxkbcommon
    mesa
    nspr
    nss
    pango
    systemd
    libglvnd
    libx11
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxrandr
    libxcb
  ];

  dontConfigure = true;
  dontBuild = true;

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb -x $src .
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    install -Dm755 opt/Executioner/executioner $out/libexec/executioner/executioner
    cp -r opt/Executioner/. $out/libexec/executioner/
    # The store cannot host the setuid chrome-sandbox helper; without the
    # setuid bit Chromium refuses to start. Removing it makes the sandbox
    # fall back to unprivileged user namespaces, which NixOS allows.
    rm $out/libexec/executioner/chrome-sandbox
    # better-sqlite3 ships glibc and musl prebuilds; the musl variant cannot
    # link on NixOS (glibc) and is never selected at runtime — drop it so
    # autoPatchelf has no unsatisfiable dependency.
    rm $out/libexec/executioner/resources/app/node_modules/better-sqlite3/prebuilds/linuxmusl-*.node
    mkdir -p $out/bin
    ln -s $out/libexec/executioner/executioner $out/bin/executioner

    install -Dm644 usr/share/applications/executioner.desktop \
      $out/share/applications/executioner.desktop
    # The upstream desktop file declares StartupWMClass=Executioner, but
    # Electron derives the X11 class and the Wayland app_id from the
    # workspace name (@exe/desktop) and reports "exe-desktop". With the
    # wrong class the window tracker never matches running windows to
    # this launcher and the dash falls back to the generic symbol.
    substituteInPlace $out/share/applications/executioner.desktop \
      --replace-fail "Exec=/opt/Executioner/executioner" "Exec=$out/bin/executioner" \
      --replace-fail "StartupWMClass=Executioner" "StartupWMClass=exe-desktop"
    install -Dm644 usr/share/icons/hicolor/1024x1024/apps/executioner.png \
      $out/share/icons/hicolor/1024x1024/apps/executioner.png
    # The upstream deb ships the icon only at 1024x1024, which the stock
    # hicolor index.theme does not declare (max 512x512): icon lookups ignore
    # unindexed directories and GNOME falls back to the generic symbol.
    # Derive the standard indexed sizes from the shipped PNG.
    for size in 512 256 128 64 48 32 16; do
      mkdir -p $out/share/icons/hicolor/''${size}x''${size}/apps
      magick usr/share/icons/hicolor/1024x1024/apps/executioner.png \
        -resize ''${size}x''${size} \
        $out/share/icons/hicolor/''${size}x''${size}/apps/executioner.png
    done

    runHook postInstall
  '';

  # Electron dlopens libEGL.so.1/libGL.so.1 instead of DT_NEEDED-ing
  # them, so autoPatchelf leaves libglvnd out of the RUNPATH, and both
  # fixup hooks replace RUNPATHs wholesale. A postPhases entry runs after
  # every fixup hook: append libglvnd last so the runtime dlopen resolves
  # through glvnd, which dispatches to the vendor driver under
  # /run/opengl-driver/lib.
  postPhases = [ "glRunpathPhase" ];
  glRunpathPhase = ''
    patchelf --add-rpath ${libglvnd}/lib $out/libexec/executioner/executioner
  '';

  meta = {
    description = "Agentic pentesting environment: AI agent teams, visual workflows, fully local";
    homepage = "https://github.com/dbx0/executioner";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "executioner";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
