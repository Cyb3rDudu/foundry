{ lib
, buildNpmPackage
, fetchFromGitHub
, nodejs_22
, electron
, node-gyp
, python3
, unzip
, makeWrapper
, autoPatchelfHook
, wrapGAppsHook3
, nss
, nspr
, alsa-lib
, gtk3
, libdrm
, mesa
, stdenv
}:

# dontbemichael — Electron multi-agent harness (Michael, an office manager
# running Claude Code agents). Upstream ships mac/win only; this recipe
# builds the Linux target from source. Runtime is nixpkgs' patched
# electron (the raw upstream 32.3.3 binary traps on current kernel/glibc);
# native modules rebuild against the matching electron headers.
let
  # nixpkgs' electron carries its own NODE_MODULE_VERSION (150); upstream
  # header tarballs (137) produce modules the runtime rejects. passthru
  # .headers is always ABI-identical to the electron we ship as runtime.
  node-headers = electron.passthru.headers;
in
buildNpmPackage rec {
  pname = "dontbemichael";
  version = "0.6.0";

  src = fetchFromGitHub {
    owner = "agentvivekkumar";
    repo = "dontbemichael";
    rev = "v${version}";
    hash = "sha256-meZFl5b9W9uErZpx4i1O6dBfS9Tb3s7XVQCASxhrEP0=";
  };

  npmDepsHash = "sha256-J2U1ZGsOewdeixB7wmMxN4ypun1vPBw9Yr+Sq/0ejNI=";

  nodejs = nodejs_22;

  makeCacheWritable = true;
  env.ELECTRON_SKIP_BINARY_DOWNLOAD = "1";
  npmFlags = [ "--ignore-scripts" ];

  # Linux: ChatGPT-style merged titlebar — hide the GTK frame, overlay the
  # system window controls on the app's own drag bar (the app ships macOS
  # hiddenInset styling whose Linux fallback is the plain GTK titlebar).
  postPatch = ''
    substituteInPlace src/main/index.ts \
      --replace-fail "titleBarStyle: 'hiddenInset'," "titleBarStyle: 'hidden', titleBarOverlay: { color: '#FFF8E7', symbolColor: '#5b5040', height: 40 },"
  '';

  nativeBuildInputs = [
    makeWrapper
    autoPatchelfHook
    wrapGAppsHook3
    node-gyp
    python3
  ];

  buildInputs = [
    nss
    nspr
    alsa-lib
    gtk3
    libdrm
    mesa
  ];

  # native modules against the pinned electron headers
  preBuild = ''
    export npm_config_build_from_source=true
    for m in better-sqlite3 node-pty; do
      echo ">>> node-gyp rebuild: $m"
      ( cd node_modules/$m && ../../.bin/node-gyp rebuild --nodedir ${node-headers} --release ) || \
      ( cd node_modules/$m && node-gyp rebuild --nodedir ${node-headers} --release )
    done
  '';

  buildPhase = ''
    runHook preBuild
    npm run build
    runHook postBuild
  '';

  # prune to production modules
  preInstall = ''
    npm prune --omit=dev
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib/dontbemichael
    cp -r out package.json node_modules $out/lib/dontbemichael/

    mkdir -p $out/bin
    makeWrapper ${electron}/bin/electron $out/bin/dontbemichael \
      --add-flags "--no-sandbox" \
      --add-flags "$out/lib/dontbemichael"

    for size in 16 24 32 48 64 96 128 192 256 512 1024; do
      install -Dm644 build/icons/''${size}x''${size}.png \
        $out/share/icons/hicolor/''${size}x''${size}/apps/dontbemichael.png
    done

    install -Dm644 <(cat <<DESKTOP
[Desktop Entry]
Type=Application
Name=Don't Be Michael
GenericName=AI Office
Comment=Michael, your office manager, runs a team of AI agents on your own computer
Exec=dontbemichael
Icon=dontbemichael
Terminal=false
Categories=Development;Office;
StartupWMClass=Dont-Be-Michael
DESKTOP
) $out/share/applications/dontbemichael.desktop

    runHook postInstall
  '';

  # electron's bundled libs are prelinked; autoPatchelf only for the app's natives
  postFixup = ''
    autoPatchelf $out/lib/dontbemichael/node_modules 2>/dev/null || true
  '';

  meta = {
    description = "Local multi-agent harness that runs an office of Claude Code agents";
    homepage = "https://github.com/agentvivekkumar/dontbemichael";
    license = lib.licenses.unfree; # check LICENSE
    platforms = [ "x86_64-linux" ];
    mainProgram = "dontbemichael";
  };
}
