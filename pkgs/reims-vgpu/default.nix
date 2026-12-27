# reims-vgpu — stage 2: the QEMU fork (apple-gfx device) built declaratively.
#
# Two derivations:
#   1. `dist`: cargo xtask dist --platform vulkan — builds libreims_vgpu.{a,so},
#      the header, the pkg-config file and the EFI option ROM (firmware/, clang+lld).
#   2. `qemu`: steelbrain/qemu-reims-vgpu (submodule pin of the reims rev),
#      static vgpu lib via pkg-config and installs ReimsVgpu.rom alongside.
#
# reims-ctl consumes the result via REIMS_CTL_QEMU=<store>/bin/qemu-system-x86_64
# (see packages/reims-ctl/default.nix).
#
# Build replicates scripts/install-ctl.sh (Linux/x86-64 branch):
#   configure --target-list=x86_64-softmmu --enable-kvm --disable-sdl
#   --disable-gtk --enable-slirp --enable-libusb --enable-reims-vgpu (81886856 renamed it from --enable-pvg)
#   --disable-docs --disable-tests --disable-werror
{ lib
, stdenv, callPackage
, rustc
, cargo
, cmake
, cacert
, git
, llvmPackages
, pkg-config
, python3
, ninja
, meson
, flex
, bison
, perl

, gtk3
, glib
, pixman
, libslirp
, zlib
, bzip2
, dtc
, libusb1
, gnutls
, cairo
, gdk-pixbuf
, libjpeg
, libpng
, libx11
, zstd
, # SDL video backends (BUILD TIME — wayland-scanner is mandatory, otherwise
  # SDL builds silently without the Wayland backend):
  wayland
, wayland-scanner
, libxkbcommon
, libdecor
, libxcb
, libxext
, libxrandr
, libxcursor
, libxi
, libxfixes
, libxrender
, libxshmfence
, libxscrnsaver
, libxtst
, mesa
, libdrm
, libGL
, dbus
, systemd
, vulkan-loader
, vulkan-headers
  # Sources pinned directly (no dedicated flake input per source.
  # Bump: rev + narHash from the respective release/commit, obtainable via
  # `nix flake prefetch github:owner/repo/<rev>`).
, reimsQemuSrc ? builtins.fetchTree {
    type = "github";
    owner = "steelbrain";
    repo = "qemu-reims-vgpu";
    # The submodule pin (vendor/qemu) of the reims source above. The pin is
    # git-tree metadata — not part of the source archive — so it must be
    # set manually per reims bump: query it with
    #   gh api repos/steelbrain/reims-vgpu/contents/vendor/qemu?ref=<reims-rev>
    # and prefetch the narHash alongside (nix flake prefetch).
    rev = "f76b5560a323450d10542bce90a946b2124b59fe";
    narHash = "sha256-MXZtmvMXl2CP0FM3xGpuu1exsBRF2k7M9Q3AZkyI8MU=";
  }
  # Git subproject that QEMU's meson would otherwise git-clone (keycodemapdb.wrap).
  # Upstream lives on GitLab (qemu-project).
, keycodemapdb ? builtins.fetchTree {
    type = "gitlab";
    owner = "qemu-project";
    repo = "keycodemapdb";
    rev = "f5772a62ec52591ff6870b7e8ef32482371f22c6";
    narHash = "sha256-GbZ5mrUYLXMi0IX4IZzles0Oyc095ij2xAsiLNJwfKQ=";
  }
  # metal2vulkan: NO pin here — the rev is derived at eval time from the
  # reims source's own Cargo.toml (the rev it declares for its git dep),
  # so it can never drift from the source pin. Hash-free fetchTree (IFD).
, metal2vulkan ? null
}:
let
  sources = callPackage ../../_sources/generated.nix { };
in

let
  # The metal2vulkan rev the reims source expects, read from its own
  # Cargo.toml — drift between the recipe and the source is impossible.
  cargoLines = lib.splitString "\n" (builtins.readFile (sources.reims.src + "/Cargo.toml"));
  m2vLine = builtins.head (builtins.filter (l: lib.hasInfix "metal2vulkan = { git" l) cargoLines);
  m2vRev = builtins.head (builtins.match ''.*rev = "([0-9a-f]+)".*'' m2vLine);
  m2v = if metal2vulkan != null
    then metal2vulkan
    else builtins.fetchTree {
      type = "github";
      owner = "steelbrain";
      repo = "metal2vulkan";
      rev = m2vRev;
    };
  patchedSrc = stdenv.mkDerivation {
    name = "reims-vgpu-src-8188685";
    src = sources.reims.src;
    dontBuild = true;
    installPhase = ''
      mkdir -p $out
      cp -r . $out/
      # Substitute metal2vulkan (git dep, rev pinned in Cargo.lock) with a
      # path dependency: cargo cannot git-fetch in the sandbox, and source
      # replacement via .cargo/config.toml would break --locked (cargo wants
      # to rewrite the lockfile for it). Path deps + lockfile strip works
      # without re-resolution.
      M2V=${m2v}
      sed -i \
        -e "s|metal2vulkan-runtime = { git = .*$|metal2vulkan-runtime = { path = \"$M2V/crates/metal2vulkan-runtime\" }|" \
        -e "s|metal2vulkan = { git = .*$|metal2vulkan = { path = \"$M2V/crates/metal2vulkan\" }|" \
        $out/Cargo.toml
      # the three lock entries lose their git source (path deps have none)
      sed -i '/source = "git+https:\/\/github.com\/steelbrain\/metal2vulkan/d' $out/Cargo.lock
      # upstream's .cargo/config.toml pins -Zthreads=0 (nightly-only); we
      # build with stable rustc — drop the flag instead of dragging a
      # nightly toolchain in. Parallel codegen loss is negligible here.
      sed -i 's/rustflags = \["-Zthreads=0"\]/rustflags = []/' $out/.cargo/config.toml
    '';
  };

  # FOD: vendors the crates.io dependencies (only those need network; the
  # metal2vulkan git dep is already redirected to a store path).
  cargoDeps = stdenv.mkDerivation {
    name = "reims-vgpu-cargo-vendor-8188685";
    src = patchedSrc;
    nativeBuildInputs = [ rustc cargo cacert ];
    # patchShebangs in the fixup phase would rewrite shebangs of the vendored
    # crate scripts to /nix/store/bash — but FODs must not carry store references.
    dontFixup = true;
    impureEnvVars = lib.fetchers.proxyImpureEnvVars;
    buildPhase = ''
      export CARGO_HOME=$(mktemp -d)
      cargo vendor --locked vendor
    '';
    installPhase = ''
      mkdir -p $out
      cp -r vendor $out/vendor
    '';
    outputHashAlgo = "sha256";
    outputHashMode = "recursive";
    outputHash = "sha256-ZJGPxLul8Lr1FD949y0nRXkWnJ2ya4GhQuaHPgH32Jc=";
  };
in
rec {
  # 1) The vgpu library as a pkg-config tree (dist-vulkan).
  dist = stdenv.mkDerivation {
    name = "reims-vgpu-dist-vulkan-8188685";
    src = patchedSrc;

    nativeBuildInputs = [
      rustc
      cargo
      cmake
      # firmware/ROM: freestanding clang — the nix clang wrapper injects
      # hardening/stdlib flags that break the -nostdlib ROM build.
      llvmPackages.clang-unwrapped
      llvmPackages.lld
      llvmPackages.bintools
      pkg-config
      wayland-scanner
      vulkan-headers
    ];
    buildInputs = [
      wayland
      libxkbcommon
      libdecor
      libx11
      libxcb
      libxext
      libxrandr
      libxcursor
      libxi
      libxfixes
      libxrender
      libxshmfence
      libxscrnsaver
      libxtst
      mesa
      libdrm
      libGL
      dbus
      systemd
      vulkan-loader
    ];

    configurePhase = ''
      export CARGO_HOME=$(mktemp -d)
      printf '\n[source.crates-io]\nreplace-with = "vendored-sources"\n\n[source.vendored-sources]\ndirectory = "${cargoDeps}/vendor"\n' > $CARGO_HOME/config.toml
    '';

    buildPhase = ''
      runHook preBuild
      # xtask dropped --platform with the 5dca4b0 tip: plain `dist` builds
      # the release library into target/dist-vulkan (same artifacts).
      cargo xtask dist
      runHook postBuild
    '';

    installPhase = ''
      mkdir -p $out
      cp -r target/dist-vulkan/. $out/
    '';
  };

  # 2) The QEMU fork, linked against (1).
  qemu = stdenv.mkDerivation {
    name = "reims-qemu-11.1.90-f76b556";
    src = reimsQemuSrc;

    nativeBuildInputs = [ pkg-config (python3.withPackages (ps: [ ps.setuptools ps.qemu-qmp ps.wheel ps.pip ])) ninja meson flex bison perl ];
    buildInputs = [
      glib
      pixman
      libslirp
      zlib
      bzip2
      dtc
      libusb1
      gnutls
      gtk3
      # libs pulled in by reims-vgpu.pc (static):
      wayland
      libxkbcommon
      libdecor
      libx11
      libxcb
      libxext
      libxrandr
      libxcursor
      libxi
      libxfixes
      libxrender
      libxshmfence
      libxscrnsaver
      libxtst
      mesa
      libdrm
      libGL
      dbus
      systemd
      vulkan-loader
    ];

    # QEMU 11: configure is its own meson wrapper producing build.ninja + a
    # Makefile; the nixpkgs meson hooks would clobber it.
    dontUseMesonConfigure = true;
    dontUseMesonBuild = true;
    dontUseMesonInstall = true;
    # The custom configure run sets no complete RUNPATH (the gcc wrapper only
    # partially sees the buildInputs); at runtime gnutls, glib, pixman, slirp,
    # libusb would be missing. Set it explicitly:
    postFixup = ''
      patchelf --set-rpath "${lib.makeLibraryPath [ glib pixman libslirp libusb1 gnutls zlib bzip2 dtc systemd gtk3 cairo gdk-pixbuf libjpeg libpng libx11 zstd ]}" $out/bin/qemu-system-x86_64
    '';
    preConfigure = ''
      # meson would clone keycodemapdb via git; provide the pinned directory
      # in the sandbox instead (the .wrap must go, otherwise meson tries to
      # update anyway).
      rm -f subprojects/keycodemapdb.wrap
      cp -r --no-preserve=all ${keycodemapdb} subprojects/keycodemapdb
      chmod -R u+w subprojects/keycodemapdb
      mkdir build
      cd build
      export PKG_CONFIG_PATH="${dist}/lib/pkgconfig:$PKG_CONFIG_PATH"
    '';
    configureScript = "../configure";
    configureFlags = [
      "--target-list=x86_64-softmmu"
      "--enable-kvm"
      "--disable-sdl"
      "--enable-gtk"
      "--enable-slirp"
      "--enable-libusb"
      "--enable-reims-vgpu"
      "--disable-docs"
      "--disable-tests"
      "--disable-werror"
    ];

    hardeningDisable = [ "format" "stackprotector" "fortify" ];

    meta = with lib; {
      description = "QEMU fork with the apple-gfx paravirtual GPU device (reims-vgpu)";
      homepage = "https://github.com/steelbrain/reims-vgpu";
      license = licenses.gpl2Plus;
      platforms = [ "x86_64-linux" ];
    };
  };
}
