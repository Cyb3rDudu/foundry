{ lib
, buildNpmPackage
, fetchFromGitHub
, fetchurl
, nodejs_22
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
  electronVersion = "45.4.1";

  # Official upstream electron, one release for runtime AND headers: nixpkgs'
  # electron deviates (custom NODE_MODULE_VERSION 150 and a V8 symbol set
  # that modules built against its own headers cannot link to at load). The
  # official 45 line is Signal's chromium generation — current on this kernel.
  electron-dist = fetchurl {
    url = "https://github.com/electron/electron/releases/download/v${electronVersion}/electron-v${electronVersion}-linux-x64.zip";
    hash = "sha256-4dB3x6CH1+NENQ6gxc0rfcWvPZv3l5R0844PwaVguHU=";
  };

  node-headers = fetchurl {
    url = "https://electronjs.org/headers/v${electronVersion}/node-v${electronVersion}-headers.tar.gz";
    hash = "sha256-nre6q12L7lTKXIr3oSKVqwGcQS5JRXoH7Sf6tskkR/U=";
  };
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
      --replace-fail "titleBarStyle: 'hiddenInset'," "titleBarStyle: 'hidden', titleBarOverlay: { color: '#FFF8E7', symbolColor: '#5b5040', height: 56 },"
    # The WCO overlay (min/max/close) sits top-right; the app's top bar
    # was designed for macOS traffic lights (left). Reserve the overlay's
    # width so theme/settings icons don't sit under the window buttons.
    substituteInPlace src/renderer/src/shell/TopBar.tsx \
      --replace-fail "paddingInlineStart: 88, paddingInlineEnd: 16," "paddingInlineStart: 16, paddingInlineEnd: 158,"
    # Upstream ships codex/gemini fully wired but disabled (BUILD_ENGINES
    # lists only claude); the presets are complete, the flag is the gate.
    substituteInPlace src/shared/agentProvider.ts \
      --replace-fail "BUILD_ENGINES: readonly AgentProvider[] = ['claude'];" "BUILD_ENGINES: readonly AgentProvider[] = ['claude', 'codex', 'gemini'];"
    # Router setups (ANTHROPIC_BASE_URL/AUTH_TOKEN via shell functions) are
    # invisible to the direct spawn the auth check uses, while the agent PTYs
    # run the same interactive shell and work. Route the check through bash -ic
    # so `claude auth status` sees the router login the agents actually use.
    substituteInPlace src/main/engineSetup.ts \
      --replace-fail "return { file: path, args: ['auth', 'status', '--json'], verbatim: false };" "return { file: 'bash', args: ['-ic', '\"' + path + '\" auth status --json'], verbatim: false };"
    # Follow the app theme: recolor the WCO overlay when the theme flips
    # (config:update carries terminalTheme) and when a window is created.
    substituteInPlace src/main/index.ts \
      --replace-fail "function createWindow(): BrowserWindow {" "const titleBarTheme = (t: unknown) => (t === 'dark' ? { color: '#1B1A26', symbolColor: '#E8E6F0' } : { color: '#FFF8E7', symbolColor: '#5b5040' });
function createWindow(): BrowserWindow {" \
      --replace-fail "win.on('focus', () => { mainWindow = win; });" "win.on('focus', () => { mainWindow = win; });
  try { win.setTitleBarOverlay(titleBarTheme(readConfig().terminalTheme)); } catch { /* not WCO */ }" \
      --replace-fail "if (patch && typeof patch === 'object' && 'embeddingModel' in patch" "if (patch && typeof patch === 'object' && 'terminalTheme' in patch) { for (const w of allWindows) { try { w.setTitleBarOverlay(titleBarTheme(patch.terminalTheme)); } catch { /* not WCO */ } } }
  if (patch && typeof patch === 'object' && 'embeddingModel' in patch"
  '';

  nativeBuildInputs = [
    unzip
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
      ( cd node_modules/$m && ../../.bin/node-gyp rebuild --tarball ${node-headers} --release ) || \
      ( cd node_modules/$m && node-gyp rebuild --tarball ${node-headers} --release )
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
    cp -r out resources package.json node_modules $out/lib/dontbemichael/
    # MIT: the notice ships with every copy (electron-builder.yml puts it in
    # Resources; the dev-path resolution reads it from the app dir).
    cp LICENSE $out/lib/dontbemichael/LICENSE

    mkdir -p $out/lib/dontbemichael-electron
    unzip -q ${electron-dist} -d $out/lib/dontbemichael-electron
    chmod +x $out/lib/dontbemichael-electron/electron

    mkdir -p $out/bin
    makeWrapper $out/lib/dontbemichael-electron/electron $out/bin/dontbemichael \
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
