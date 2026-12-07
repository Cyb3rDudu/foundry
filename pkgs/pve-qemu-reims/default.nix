# pve-qemu-reims — Proxmox VE's QEMU with the Reims `apple-gfx` device, so a
# macOS guest gets Metal 3 through Vulkan on a plain iGPU.
#
# Two things had to line up, and the first version of this recipe got them
# wrong, so they are written down here:
#
#   1. The VM does **not** run the plain Reims fork. It runs PVE's QEMU with the
#      Reims work rebased on top:
#          QEMU emulator version 11.1.90 (pve-qemu-kvm_11.1.3-4+reims)
#      Swapping in the fork (`pkgs/reims-vgpu.qemu`) loses PVE's patches, which
#      qemu-server relies on. So this builds from QEMU's tarball + PVE's patch
#      series + the Reims series, the same way PVE's own `debian/rules` does.
#
#   2. The Reims series is **context-sensitive**. It was produced on the host
#      that runs the VM by applying the fork's 230 commits onto pve-qemu 11.1.3-4
#      with `git apply --3way`, and it only applies to that base. It lives in
#      github:Cyb3rDudu/pve-qemu-reims (see its README) so both this recipe and
#      CI can fetch it by revision and hash instead of vendoring 2.5 MB.
#
# Bumping the PVE release means regenerating that series — there is no way to
# carry it across a QEMU major.
#
# The binary alone is not enough at runtime; the wrapper below sets what NixOS
# does not provide globally:
#   - VK_ICD_FILENAMES → RADV. Without it the Vulkan loader may pick llvmpipe
#     (libvulkan_lvp.so) and Reims renders on the CPU: the VM boots, is
#     reachable, and pegs seven cores while the GPU sits at 0 %.
#   - XDG_RUNTIME_DIR / WAYLAND_DISPLAY → the sway session Reims draws into.
#     A stale socket name makes sway take wayland-2 and the window never opens.
#   - LD_LIBRARY_PATH → the SDL video backends are dlopened and have no runpath.
{ lib
, fetchgit
, fetchurl
, makeWrapper
, perl5
  # nixpkgs' QEMU: the base every attribute below is inherited from, exactly as
  # proxmox-nixos' pve-qemu does it.
, qemu
  # proxmox-nixos' proxmox-backup-qemu library — PVE's patch series links it and
  # the header has to be next to the configure script. Passed in so this recipe
  # stays independent of that flake.
, proxmox-backup-qemu
  # Reims' library/header/ROM (packages/reims-vgpu `dist`).
, reims-vgpu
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
  pveVersion = "11.1.3-4";
  qemuVersion = "11.1.0";

  # pve-qemu carries only debian/patches (3 MB), not the QEMU sources.
  pveSrc = fetchgit {
    url = "https://git.proxmox.com/git/pve-qemu.git";
    rev = "cd343f6d593756a0b3d80663f0c8ac7ca7d4b8fe";
    hash = "sha256-kH9Hqinw3aq+u4Rl8RKfIbk/Wp0jIgePoge3Ih43+9g=";
  };

  reimsSrc = fetchgit {
    url = "https://github.com/Cyb3rDudu/pve-qemu-reims";
    rev = "ddf6705";
    hash = "sha256-KB+hwTu/3AM2SNz17L8Ae5j28HAd8516k5K8d9T6lqM=";
  };

  perlEnv = perl5.withPackages (_: [ perl5.pkgs.JSON ]);

  radvIcd = "/run/opengl-driver/share/vulkan/icd.d/radeon_icd.x86_64.json";

  # PVE's own QEMU binary is invoked by qemu-server; the same build provides the
  # disk tools so image formats cannot drift apart.
  tools = [
    "qemu-system-x86_64"
    "qemu-img"
    "qemu-io"
    "qemu-nbd"
  ];
in

(qemu.overrideAttrs (finalAttrs: old: {
  pname = "pve-qemu-reims";
  version = pveVersion;

  src = fetchurl {
    url = "https://download.qemu.org/qemu-${qemuVersion}.tar.xz";
    hash = "sha256-buHRph9oISR2snEIwm2l9EncCbYm1C+CeboNwuCPqFg=";
  };

  sourceRoot = "qemu-${qemuVersion}";

  buildInputs = (old.buildInputs or [ ]) ++ [
    proxmox-backup-qemu
    reims-vgpu.dist
  ];

  # QEMU's own build has no use for it; the wrapper in postInstall does.
  nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ makeWrapper ];

  # Same order as PVE's debian/rules: its series first, then Reims on top. The
  # Reims series carries `--forward`, so a patch that is already in (or whose
  # context shifted) fails loudly instead of being silently skipped.
  postPatch = (old.postPatch or "") + ''
    while IFS= read -r pvePatch; do
      [ -n "$pvePatch" ] || continue
      echo "applying pve patch: $pvePatch"
      patch -p1 < ${pveSrc}/debian/patches/"$pvePatch"
    done < ${pveSrc}/debian/patches/series

    cp ${proxmox-backup-qemu}/lib/proxmox-backup-qemu.h .

    for reimsPatch in ${reimsSrc}/patches/*.patch; do
      echo "applying reims patch: $(basename "$reimsPatch")"
      patch -p1 --forward --batch < "$reimsPatch"
    done
  '';

  configureFlags = (old.configureFlags or [ ]) ++ [ "--enable-reims-vgpu" ];

  preConfigure = (old.preConfigure or "") + ''
    export PKG_CONFIG_PATH="${reims-vgpu.dist}/lib/pkgconfig:''${PKG_CONFIG_PATH:-}"
  '';

  # qemu-server reads these two files; PVE generates them in debian/rules.
  postInstall = (old.postInstall or "") + ''
    $out/bin/qemu-system-x86_64 -cpu help \
      | ${perlEnv}/bin/perl ${pveSrc}/debian/parse-cpu-flags.pl > $out/share/qemu/recognized-CPUID-flags-x86_64
    $out/bin/qemu-system-x86_64 -machine help \
      | ${perlEnv}/bin/perl ${pveSrc}/debian/parse-machines.pl > $out/share/qemu/machine-versions-x86_64.json

    # The device patch names this as the default ROM lookup; install it where a
    # VM can point `romfile=` at it.
    mkdir -p $out/share/reims
    cp -f ${reims-vgpu.dist}/share/reims/ReimsGraphics.rom $out/share/reims/ 2>/dev/null || true

    mkdir -p $out/wrapped
    for t in ${lib.escapeShellArgs tools}; do
      [ -x $out/bin/$t ] || continue
      mv $out/bin/$t $out/wrapped/$t
      makeWrapper $out/wrapped/$t $out/bin/$t \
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
  '';

  # The wrapper changes the binary, so nothing here is byte-identical to
  # upstream QEMU; the cpu/machine dumps in postInstall must not run under the
  # wrapper's environment either (they would inherit /run/reims-wl).
  dontStrip = true;

  doCheck = false;

  meta = (old.meta or { }) // {
    description = "Proxmox VE QEMU with the Reims apple-gfx device (macOS guests, Metal via Vulkan)";
    homepage = "https://github.com/Cyb3rDudu/pve-qemu-reims";
    license = lib.licenses.agpl3Plus;
    platforms = [ "x86_64-linux" ];
    mainProgram = "qemu-system-x86_64";
  };
}))
