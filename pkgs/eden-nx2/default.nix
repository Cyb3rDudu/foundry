# Eden NX2 — Switch 2 emulator: Takoroka's experimental nx2 branch of Eden
# (Yuzu lineage). Source build per upstream's packaging path for sandboxes
# (docs/CPMUtil.md "Network Sandbox"): CPMUTIL_FORCE_SYSTEM resolves every
# CPM dependency against nixpkgs, and the few without a nixpkgs counterpart
# are prefetched and pointed at via <name>_CUSTOM_DIR.
#
# Coexists with nixpkgs' eden by design (separate eden-nx2 XDG data dirs);
# the launchers are renamed eden-nx2/eden-nx2-cmd so both packages can share
# one profile without a bin/ collision.
{ lib
, stdenv
, callPackage
, cmake
, ninja
, pkg-config
, python3
, glslang
, fetchFromGitHub
, fetchFromGitea
, sdl3
, boost
, cpp-jwt
, cubeb
, enet
, ffmpeg-headless
, fmt
, frozen-containers
, gamemode
, kdePackages
, libopus
, libusb1
, lz4
, nlohmann_json
, openssl
, pipewire
, qt6
, simpleini
, sirit
, spirv-headers
, tzdata
, vulkan-headers
, vulkan-loader
, vulkan-memory-allocator
, vulkan-utility-libraries
, xbyak
, zlib
}:

let
  sources = callPackage ../../_sources/generated.nix { };
  src = sources.eden-nx2.src;

  # nx2 pins SDL3 release-3.4.20 with four patches (libusb linkage, Switch 2
  # sensor semantics, export hygiene). nixpkgs ships the same version with
  # libusb support on by default — apply the patches on top.
  sdl3Patched = sdl3.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      "${src}/.patch/sdl3/0001-use-parent-libusb.patch"
      "${src}/.patch/sdl3/0002-switch2-sensor-counter-wrap.patch"
      "${src}/.patch/sdl3/0003-switch2-sensor-enabled.patch"
      "${src}/.patch/sdl3/0004-no-static-export-without-install.patch"
    ];
  });

  # --- CPM CUSTOM_DIR sources: deps without a nixpkgs counterpart ---

  # zbic: the NX2 module decompressor (headers-only, kinnay/zbic)
  zbic = fetchFromGitHub {
    owner = "kinnay";
    repo = "zbic";
    rev = "11b08f2712264bbed731545085cbd9702096ceb7";
    hash = "sha256-pHvxa1gkUvQo6mUgmLWtj1kcu01BLdGmttZyb8ZAj/o=";
  };

  # reshadefx: the ReShade FX shader compiler sources, with upstream's
  # from_chars fallback patch pre-applied (CPM would patch at fetch time)
  reshade = stdenv.mkDerivation {
    pname = "reshadefx-src";
    version = "6.8.0";
    src = fetchFromGitHub {
      owner = "crosire";
      repo = "reshade";
      rev = "v6.8.0";
      hash = "sha256-K6QC7CLqy8M318n9WbuqGvcRF9g9abvDD/xbr7T+nXo=";
    };
    patches = [ "${src}/.patch/reshade/0001-from-chars-fallback.patch" ];
    dontBuild = true;
    installPhase = ''
      cp -r . $out
    '';
  };

  # httplib: nixpkgs carries 0.66; nx2 tests against v0.46.0 — headers-only,
  # pinned like upstream instead of gambling on a newer one
  httplib = fetchFromGitHub {
    owner = "yhirose";
    repo = "cpp-httplib";
    rev = "v0.46.0";
    hash = "sha256-Vzr51oo344jFNwmqdtLWxClJpuCTzmnMqXyLCz8UZj4=";
  };

  # xxHash: headers-only, no CMake config in nixpkgs
  xxhash = fetchFromGitHub {
    owner = "Cyan4973";
    repo = "xxHash";
    rev = "v0.8.3";
    hash = "sha256-h6kohM+NxvQ89R9NEXZcYBG2wPOuB4mcyPfofKrx9wQ=";
  };

  # zstd: upstream force-bundles it on every platform — NUP archives must
  # compress byte-identically across builds, which pins one exact version
  # (CMakeLists.txt: "Always bundled"). Pin the same rev in the store.
  zstdPinned = fetchFromGitHub {
    owner = "facebook";
    repo = "zstd";
    rev = "33618c8";
    hash = "sha256-UP99PUq8N+fmU972Jxim4f9u//T+4hRW+wuTZzWg3uI=";
  };

  # Nintendo Switch timezone database: the tzdb_to_nx converter run over
  # nixpkgs tzdata (mirrors the nixpkgs eden nx_tzdb derivation, same rev —
  # the emulator expects compiled zoneinfo files, not the raw repo)
  nxTzdb = stdenv.mkDerivation {
    pname = "tzdb_to_nx";
    version = "230326";
    src = fetchFromGitea {
      domain = "git.eden-emu.dev";
      owner = "eden-emu";
      repo = "tzdb_to_nx";
      tag = "230326";
      hash = "sha256-koz7C63oHVfrhrf9lfdUqw6idJWi21XRKQnb5PdoEb4=";
    };
    nativeBuildInputs = [ cmake ninja ];
    cmakeFlags = [
      (lib.cmakeFeature "TZDB2NX_ZONEINFO_DIR" "${tzdata}/share/zoneinfo")
      (lib.cmakeFeature "TZDB2NX_VERSION" tzdata.version)
    ];
    ninjaFlags = [ "x80e" ];
    installPhase = ''
      runHook preInstall
      cp -r src/tzdb/nx $out
      runHook postInstall
    '';
  };
in
stdenv.mkDerivation (finalAttrs: {
  pname = "eden-nx2";
  version = lib.removePrefix "v" sources.eden-nx2.version;

  inherit src;

  strictDeps = true;

  nativeBuildInputs = [
    cmake
    ninja
    pkg-config
    glslang
    python3
    qt6.qttools
    qt6.wrapQtAppsHook
  ];

  buildInputs = [
    sdl3Patched
    boost
    cpp-jwt
    cubeb
    enet
    ffmpeg-headless
    fmt
    frozen-containers
    gamemode
    kdePackages.quazip
    libopus
    libusb1
    lz4
    nlohmann_json
    openssl
    qt6.qtbase
    qt6.qtmultimedia
    qt6.qtwayland
    qt6.qtcharts
    simpleini
    sirit
    spirv-headers
    vulkan-headers
    vulkan-loader
    vulkan-memory-allocator
    vulkan-utility-libraries
    xbyak
    zlib
  ];

  cmakeFlags = [
    (lib.cmakeFeature "CMAKE_BUILD_TYPE" "Release")
    (lib.cmakeBool "BUILD_TESTING" false)
    (lib.cmakeBool "EDEN_TESTS" false)
    (lib.cmakeBool "DYNARMIC_TESTS" false)

    # no bundled toolchains: everything resolves against nixpkgs
    (lib.cmakeBool "CPMUTIL_FORCE_SYSTEM" true)
    (lib.cmakeFeature "EDEN_TZDB_PATH" "${nxTzdb}")
    (lib.cmakeBool "EDEN_DOWNLOAD_TIME_ZONE_DATA" false)

    # the three CPM deps without a nixpkgs counterpart (the force-bundled
    # per-package switch routes them past the system find into CUSTOM_DIR)
    (lib.cmakeBool "zbic_FORCE_BUNDLED" true)
    (lib.cmakeFeature "zbic_CUSTOM_DIR" "${zbic}")
    (lib.cmakeBool "reshade_FORCE_BUNDLED" true)
    (lib.cmakeFeature "reshade_CUSTOM_DIR" "${reshade}")
    (lib.cmakeBool "xxhash_FORCE_BUNDLED" true)
    (lib.cmakeFeature "xxhash_CUSTOM_DIR" "${xxhash}")
    # zstd: deliberately bundled (NUP byte-identical compression), pinned rev
    (lib.cmakeFeature "zstd_CUSTOM_DIR" "${zstdPinned}")
    # httplib: force the bundled path so the v0.46.0 pin wins over
    # nixpkgs' newer one
    (lib.cmakeBool "httplib_FORCE_BUNDLED" true)
    (lib.cmakeFeature "httplib_CUSTOM_DIR" "${httplib}")

    (lib.cmakeBool "EDEN_USE_BUNDLED_QT" false)
    (lib.cmakeBool "EDEN_USE_QT_MULTIMEDIA" true)
    (lib.cmakeBool "ENABLE_QT_TRANSLATION" true)
    (lib.cmakeBool "EDEN_USE_BUNDLED_SDL3" false)
    (lib.cmakeBool "EDEN_USE_BUNDLED_FFMPEG" false)
    (lib.cmakeBool "EDEN_CMD" true)
    (lib.cmakeBool "EDEN_ROOM" false)
    (lib.cmakeBool "EDEN_ROOM_STANDALONE" false)

    # store build: no self-updater, no presence integration
    (lib.cmakeBool "ENABLE_UPDATE_CHECKER" false)
    (lib.cmakeBool "USE_DISCORD_PRESENCE" false)
    (lib.cmakeBool "ENABLE_WERROR" false)

    (lib.cmakeFeature "EDEN_BUILD_TAG" "v${finalAttrs.version}")
    (lib.cmakeFeature "EDEN_BUILD_PLATFORM" "linux-x86_64")
  ];

  postInstall = ''
    # Coexistence with nixpkgs' eden: rename the launchers so both can live
    # in one profile. The Qt app keeps its identity (desktop file name, XDG
    # dirs); only the executable paths move.
    mv $out/bin/eden $out/bin/eden-nx2
    mv $out/bin/eden-cli $out/bin/eden-nx2-cli
    for f in $out/share/applications/*.desktop; do
      sed -i \
        -e 's/^TryExec=eden$/TryExec=eden-nx2/' \
        -e 's/^Exec=eden /Exec=eden-nx2 /' \
        -e 's/^StartupWMClass=eden$/StartupWMClass=eden-nx2/' \
        "$f"
    done
    install -Dm444 ${src}/dist/72-eden-input.rules \
      $out/lib/udev/rules.d/72-eden-input.rules
  '';

  # cubeb dlopens pipewire/alsa at runtime; the emulator dlopens the vulkan
  # loader — keep both resolvable (same as the nixpkgs eden recipe).
  preFixup = ''
    qtWrapperArgs+=(--prefix LD_LIBRARY_PATH : ${
      lib.makeLibraryPath [ vulkan-loader pipewire ]
    })
  '';

  meta = {
    description = "Switch 2 emulator: Takoroka's nx2 branch of Eden (independent build, not affiliated with Nintendo)";
    homepage = "https://github.com/eden-nx2/eden-nx2";
    license = with lib.licenses; [
      gpl3Plus
      lgpl3Plus
      gpl2Plus
      bsd0
      cc-by-40
      cc-by-sa-30
      cc0
      asl20
      llvm-exception
      lib.licenses.boost
      bsd2
      bsd3
      mit
      mpl20
      wtfpl
    ];
    mainProgram = "eden-nx2";
    platforms = [ "x86_64-linux" ];
  };
})
