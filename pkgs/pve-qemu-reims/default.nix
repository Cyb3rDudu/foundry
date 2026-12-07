# pve-qemu-reims — the Reims QEMU fork, packaged the way Proxmox VE wants to
# call it.
#
# Why this exists: PVE's `qm` does not link QEMU, it builds an argument list and
# execs `qemu-system-x86_64`. On the Debian install this binary was replaced by
# the Reims fork (see docs/proxmox-reims-vgpu.md: qemu-reims-vgpu @ 4571bc5,
# built by /root/build-reims.sh, fronted by a wrapper in /usr/bin). The fork
# carries no PVE patches, and that is fine for the macOS VM — it only starts and
# stops, it does not use PVE's blockdev/backup extensions.
#
# So this recipe is deliberately *not* a patched PVE QEMU: it wraps
# `reims-vgpu.qemu` plus the sibling tools PVE may exec (qemu-img, qemu-io,
# qemu-nbd, all from the same build so the on-disk formats agree).
#
# The wrapper reproduces the three things the fork needs that a NixOS host does
# not provide globally:
#   - VK_ICD_FILENAMES → RADV. Without it the Vulkan loader picks whatever ICD
#     it finds first and Reims renders on llvmpipe: the VM starts, is reachable,
#     and burns 7 CPU cores while the GPU sits at 0 %.
#     /etc/reims-vk-icd wins when present (that file is what the Debian setup
#     used to switch ICDs while debugging).
#   - XDG_RUNTIME_DIR / WAYLAND_DISPLAY → the headless sway Reims draws into.
#     The socket name is fixed: stale wayland-* files make sway pick wayland-2
#     and Reims then never presents, which looks like "the VM booted but the
#     window is missing".
#   - LD_LIBRARY_PATH → libx11/wayland/xkbcommon: SDL's video backends are
#     dlopened and have no runpath of their own.
#
# Host side still required (not expressible here): the sway unit that owns
# /run/reims-wl, `ignore_msrs=1` for KVM, vm.max_map_count, and — once the
# guest needs the real iGPU — the vfio binding.
{ lib
, stdenv
, makeWrapper
  # The Reims build (packages/reims-vgpu): `qemu` is the fork's
  # qemu-system-x86_64, `dist` its library/ROM.
, qemu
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
}:

let
  # Shared post-2024 NixOS location for the ICDs (halo bridges it with a
  # tmpfiles rule, see hosts/halo/hardware/virtualisation.nix). Hosts that
  # mount their GL stack elsewhere override via /etc/reims-vk-icd.
  radvIcd = "/run/opengl-driver/share/vulkan/icd.d/radeon_icd.x86_64.json";

  # Tools PVE shells out to; all must come from the fork's build so that
  # image formats and feature flags match the emulator.
  tools = [
    "qemu-system-x86_64"
    "qemu-img"
    "qemu-io"
    "qemu-nbd"
  ];
in

stdenv.mkDerivation {
  pname = "pve-qemu-reims";
  # The fork's derivation exposes no `version`; its name encodes QEMU base and
  # rev (reims-qemu-11.1.50-c7a4f07).
  version = qemu.version or (lib.removePrefix "reims-qemu-" qemu.name);

  dontUnpack = true;
  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall
    mkdir -p $out/bin
    for t in ${lib.escapeShellArgs tools}; do
      [ -x ${qemu}/bin/$t ] || continue
      makeWrapper ${qemu}/bin/$t $out/bin/$t \
        --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [
          vulkan-loader
          libx11
          wayland
          libxkbcommon
          libdecor
          libxcursor
          libxrandr
          libxi
          libxfixes
          libxrender
          libxext
          libxshmfence
        ]} \
        --run 'if [ -s /etc/reims-vk-icd ]; then export VK_ICD_FILENAMES="$(cat /etc/reims-vk-icd)"; else export VK_ICD_FILENAMES="''${VK_ICD_FILENAMES:-${radvIcd}}"; fi' \
        --set-default XDG_RUNTIME_DIR /run/reims-wl \
        --set-default WAYLAND_DISPLAY wayland-1
    done
    runHook postInstall
  '';

  doCheck = false;

  meta = {
    description = "Reims QEMU fork exposed as the QEMU Proxmox VE execs (macOS VMs with Vulkan-accelerated graphics)";
    homepage = "https://github.com/steelbrain/reims-vgpu";
    license = [ lib.licenses.gpl2Plus lib.licenses.lgpl3Plus ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "qemu-system-x86_64";
  };
}
