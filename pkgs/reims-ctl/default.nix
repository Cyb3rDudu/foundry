# reims-ctl — the CLI of reims-vgpu (macOS VMs with accelerated graphics).
#
# Self-contained Rust crate (crates/reims-ctl has its own Cargo.lock and does
# NOT link the reims-vgpu library — it drives the vendored QEMU, which is not
# built here; stage 2 will bring the fork into the store). Until then QEMU
# comes from scripts/install-ctl.sh into ~/.local/share/reims-ctl/qemu (the
# doctor/gpus checks and VM management work regardless).
#
# NixOS specifics baked into the wrapper:
#   - LD_LIBRARY_PATH → nixpkgs vulkan-loader: the Vulkan probe dlopens
#     libvulkan.so.1 and has no runpath of its own.
#   - ~/.config/vulkan/icd.d/10-radv-nix.json (home.file, see halo home.nix):
#     the ICD enumerator only scans the Khronos default search paths, and
#     /run/opengl-driver is not among them.
{ lib
, rustPlatform, fetchFromGitHub
, makeWrapper
, vulkan-loader
, libx11
, wayland
, libxkbcommon
, libdecor
, libxcursor
, libxrandr
, libxi
, libxfixes
, libxrender
, libxext
, libxshmfence
  # Stage 2: store path of the QEMU fork binary (packages/reims-vgpu); the
  # wrapper sets it as the REIMS_CTL_QEMU default (users can override via env).
, reimsQemuBin ? null
, src ? (fetchFromGitHub {
    owner = "steelbrain";
    repo = "reims-vgpu";
    rev = "818868564e31f9023c074f73840de97542592c91";
    hash = "sha256-R7DFpQd4FXFF08cPz7cj52xbXO1+9mK+wfs8Mx/sIF0=";
  })
}:

rustPlatform.buildRustPackage {
  pname = "reims-ctl";
  version = "0.1.0+reims";

  inherit src;

  cargoRoot = "crates/reims-ctl";
  buildAndTestSubdir = "crates/reims-ctl";
  # The crate carries its own lock (standalone, not a workspace member).
  cargoLock.lockFile = "${src}/crates/reims-ctl/Cargo.lock";
  # The workspace root lock file is unrelated; the crate builds against its own.
  postPatch = ''
    rm -f Cargo.lock
    # upstream pins -Zthreads=0 (nightly-only) via .cargo/config.toml; we
    # build with stable — drop the flag (see packages/reims-vgpu too)
    if [ -f .cargo/config.toml ]; then
      sed -i 's/rustflags = \["-Zthreads=0"\]/rustflags = []/' .cargo/config.toml
    fi
  '';

  buildInputs = [ vulkan-loader ];
  nativeBuildInputs = [ makeWrapper ];

  # Doctor/gpus shell out to the probe child; the wrapper env propagates.
  # SDL3 (built statically into the vgpu lib) dlopens its video backends
  # (libX11/libwayland-client/libxkbcommon) — NixOS does not expose those
  # globally, so they belong in the wrapper's library path.
  # REIMS_CTL_QEMU: stage 2 — the store QEMU (packages/reims-vgpu) instead of
  # the mutable build under ~/.local/share/reims-ctl/qemu.
  postInstall = ''
    wrapProgram $out/bin/reims-ctl \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [
        vulkan-loader
        libx11
        wayland
        libxkbcommon
        libdecor
        # SDL's X11 backend dlopens this family at runtime
        # (drops out once the QEMU fork is rebuilt with the Wayland backend):
        libxcursor
        libxrandr
        libxi
        libxfixes
        libxrender
        libxext
        libxshmfence
      ]} \
      --run 'export REIMS_CTL_UTIL="''${REIMS_CTL_UTIL:-''${HOME:-/home/dudu}/.cargo/bin/reims-util}"'\
      ${lib.optionalString (reimsQemuBin != null) "--set-default REIMS_CTL_QEMU ${reimsQemuBin}"} \
  '';

  doCheck = false;

  meta = {
    description = "reims-vgpu control CLI (macOS VMs with Vulkan-accelerated graphics)";
    homepage = "https://github.com/steelbrain/reims-vgpu";
    license = [ lib.licenses.gpl2Plus lib.licenses.lgpl3Plus ];
    mainProgram = "reims-ctl";
    platforms = [ "x86_64-linux" ];
  };
}
