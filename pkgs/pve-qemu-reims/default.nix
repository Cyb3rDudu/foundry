# Drone's working PVE 11.1.3-4 port on Reims QEMU 11.1.90.
{ lib
, fetchgit
, git
, makeWrapper
, perl5
, qemu
, proxmox-backup-qemu
, libuuid
, reimsDist
, pveReimsPatchSrc
, vulkan-loader
, wayland
, libxkbcommon
, libdecor
, libx11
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
}:

let
  pveVersion = "11.1.3-4";
  pveSrc = fetchgit {
    url = "https://git.proxmox.com/git/pve-qemu.git";
    rev = "cd343f6d593756a0b3d80663f0c8ac7ca7d4b8fe";
    hash = "sha256-ylAvzfgx/Ld0U9i5U7J9zbmBUuUGzxgIF1obJCFtEfA=";
  };
  perlEnv = perl5.withPackages (p: [ p.JSON ]);
  graphicsLibraries = [
    vulkan-loader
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
  ];
in
(qemu.override {
  hostCpuTargets = [ "x86_64-softmmu" ];
  enableDocs = false;
  guestAgentSupport = false;
  gtkSupport = false;
  sdlSupport = false;
  openGLSupport = true;
  smartcardSupport = false;
  capstoneSupport = false;
}).overrideAttrs (old: {
  pname = "pve-qemu-reims";
  version = pveVersion;
  src = builtins.fetchTree {
    type = "github";
    owner = "steelbrain";
    repo = "qemu-reims-vgpu";
    rev = "c352e26fb7d62e2b20cb826d4b0552f8e511190f";
    narHash = "sha256-5uANnxCHgwk1Ea0UPztv8i9EEcRh3F6/PeT20PAfejc=";
  };
  sourceRoot = "source";

  # Nixpkgs' patches target its QEMU 11.1.2 release. The checked port is
  # based on the exact Reims fork revision above.
  patches = [ ];
  postPatch = ''
    git apply --whitespace=nowarn ${pveReimsPatchSrc}/drone-pve-11.1.3-4.patch
    cp ${proxmox-backup-qemu}/lib/proxmox-backup-qemu.h .
  '';

  nativeBuildInputs = old.nativeBuildInputs ++ [ git makeWrapper ];
  buildInputs = old.buildInputs ++ [ proxmox-backup-qemu libuuid reimsDist ] ++ graphicsLibraries;
  configureFlags = old.configureFlags ++ [
    "--enable-reims-vgpu"
    # Test-only Meson subprojects otherwise try to download in the sandbox.
    "--disable-tests"
    "--disable-werror"
    "--with-pkgversion=pve-qemu-kvm_${pveVersion}+reims"
  ];

  preConfigure = ''
    rm -f subprojects/keycodemapdb.wrap
    cp -r --no-preserve=all ${builtins.fetchTree {
      type = "gitlab";
      owner = "qemu-project";
      repo = "keycodemapdb";
      rev = "f5772a62ec52591ff6870b7e8ef32482371f22c6";
      narHash = "sha256-GbZ5mrUYLXMi0IX4IZzles0Oyc095ij2xAsiLNJwfKQ=";
    }} subprojects/keycodemapdb
    export PKG_CONFIG_PATH="${reimsDist}/lib/pkgconfig:''${PKG_CONFIG_PATH:-}"
  '' + old.preConfigure;

  postInstall = (old.postInstall or "") + ''
    wrapProgram "$out/bin/qemu-system-x86_64" \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath graphicsLibraries}
    ${perlEnv}/bin/perl ${pveSrc}/debian/parse-cpu-flags.pl \
      "$out/bin/qemu-system-x86_64" max-x86_64-cpu > "$out/share/qemu/recognized-CPUID-flags-x86_64"
    "$out/bin/qemu-system-x86_64" -machine help \
      | ${perlEnv}/bin/perl ${pveSrc}/debian/parse-machines.pl > "$out/share/qemu/machine-versions-x86_64.json"
    "$out/bin/qemu-system-x86_64" -cpu help \
      | ${perlEnv}/bin/perl ${pveSrc}/debian/parse-cpu-models.pl > "$out/share/qemu/cpu-models-x86_64.json"

    "$out/bin/qemu-system-x86_64" --version | grep -F '11.1.90 (pve-qemu-kvm_${pveVersion}+reims)'
    "$out/bin/qemu-system-x86_64" -device help | grep -F 'name "reims-graphics-pci"'
    "$out/bin/qemu-system-x86_64" -help | grep -E '^-id[[:space:]]|^-loadstate[[:space:]]' > pve-options
    grep -E '^-id[[:space:]]' pve-options
    grep -E '^-loadstate[[:space:]]' pve-options
    test -s "$out/share/qemu/recognized-CPUID-flags-x86_64"
    test -s "$out/share/qemu/machine-versions-x86_64.json"
    test -s "$out/share/qemu/cpu-models-x86_64.json"
  '';

  meta = old.meta // {
    description = "Proxmox VE QEMU 11.1.3-4 port with the Reims graphics device";
    homepage = "https://github.com/Cyb3rDudu/pve-qemu-reims";
    license = lib.licenses.agpl3Plus;
    platforms = [ "x86_64-linux" ];
    mainProgram = "qemu-system-x86_64";
  };
})
