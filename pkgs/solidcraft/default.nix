# SolidCraft (tangency-labs): parametric 3D CAD in pure Rust.
# Binary release build (linux-x86_64 tar.gz) + autoPatchelf. NOT in the
# artcraft-nix flake - different upstream org (tangency-labs, not storytold),
# so this package owns it locally.
#
# Runtime libs winit dlopens by name (see the LD_LIBRARY_PATH bring-up in the
# 2026-11-06 testing session). X11 libs are REQUIRED in practice: with DISPLAY
# set (XWayland under GNOME), winit picks the X11 backend first and crashes
# without them - it does not fall through to Wayland.
{ lib
, stdenv
, makeWrapper
, autoPatchelfHook
, fetchurl
, gcc
, libx11
, libxcursor
, libxrandr
, libxi
, libxrender
, libxkbcommon
, wayland
, libGL
, vulkan-loader
, fontconfig
}:

stdenv.mkDerivation rec {
  pname = "solidcraft";
  version = "0.56.0";

  src = fetchurl {
    url = "https://github.com/tangency-labs/solidcraft/releases/download/v${version}/solidcraft-${version}-linux-x86_64.tar.gz";
    hash = "sha256-1a5z8ydykjca2kcf72sgr6mwc0ahzh5ahcxicifydcvgkaix7kzs";
  };

  # Verify upstream checksums deliberately (release's SHA256SUMS.txt);
  # the fetchurl hash above pins the exact store path already.

  nativeBuildInputs = [ autoPatchelfHook makeWrapper ];

  buildInputs = [
    gcc.cc.lib  # libgcc_s.so.1
    libx11
    libxcursor
    libxrandr
    libxi
    libxrender
    libxkbcommon
    wayland
    libGL
    vulkan-loader
    fontconfig
  ];

  sourceRoot = ".";

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -r solidcraft-${version}-linux-x86_64/bin $out/bin
    cp -r solidcraft-${version}-linux-x86_64/share $out/share
    # winit dlopens X11/Wayland/GL by soname; autoPatchelf only patches
    # DT_NEEDED entries. Hand the libs over via LD_LIBRARY_PATH at runtime.
    for exe in $out/bin/*; do
      wrapProgram "$exe" --set LD_LIBRARY_PATH ${lib.makeLibraryPath buildInputs}
    done
    runHook postInstall
  '';

  meta = with lib; {
    description = "Open-source parametric 3D CAD application in pure Rust";
    homepage = "https://github.com/tangency-labs/solidcraft";
    license = with licenses; [ mit asl20 ];
    mainProgram = "solidcraft";
    platforms = [ "x86_64-linux" ];
  };
}
