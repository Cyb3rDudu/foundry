{ lib
, buildDotnetModule
, fetchFromGitHub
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

buildDotnetModule rec {
  pname = "vesper";
  version = "0.2.4";

  src = fetchFromGitHub {
    owner = "Totaie";
    repo = "Vesper";
    rev = "v${version}";
    hash = "sha256-klpW8GOmn+MHz5gLZBmeF/XL+Abn9srBe/rCkcXltXE=";
  };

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
