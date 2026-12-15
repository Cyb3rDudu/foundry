{ lib
, buildDotnetModule
, callPackage
, dotnetCorePackages
, icu
, openssl
, zlib
, fontconfig
, freetype
, libX11
, libICE
, libSM
, libXrandr
, libXi
, libXcursor
, libXext
, libxkbcommon
, dbus
, libsecret
}:

let
  sources = callPackage ../../_sources/generated.nix { };
in

buildDotnetModule rec {
  pname = "vesper";
  version = lib.removePrefix "v" sources.vesper.version;

  src = sources.vesper.src;

  dotnet-sdk = dotnetCorePackages.sdk_10_0_1xx;
  dotnet-runtime = dotnetCorePackages.runtime_10_0;
  nugetDeps = ./deps.json;

  projectFile = "src/Vesper.Linux/Vesper.Linux.csproj";
  executables = [ "vesper" ];
  doCheck = false;

  runtimeDeps = [
    icu
    openssl
    zlib
    fontconfig
    freetype
    libX11
    libICE
    libSM
    libXrandr
    libXi
    libXcursor
    libXext
    libxkbcommon
    dbus
    libsecret
  ];

  postInstall = ''
    install -Dm644 $src/packaging/linux/vesper.desktop $out/share/applications/vesper.desktop
    install -Dm644 $src/src/Vesper.App/Assets/Vesper-256.png $out/share/icons/hicolor/256x256/apps/vesper.png
  '';

  meta = {
    description = "Fast, encrypted Apple Remote Desktop (macOS Screen Sharing) client";
    homepage = "https://github.com/Totaie/Vesper";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "vesper";
  };
}
