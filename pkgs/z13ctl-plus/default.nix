# z13ctl-plus — power, thermal and RGB control daemon for the ASUS ROG Flow Z13
# (GZ302, Strix Halo). Upstream ships a prebuilt Go binary plus udev rules and
# systemd units; nothing is built here, only repackaged for NixOS paths.
#
# Since 2.7.1 the udev rules grant group access directly (GROUP="users") and
# call `z13ctl-plus setup --perms-only` on device events; the only hardcoded
# FHS path left is /usr/bin/z13ctl-plus — rewritten to the store path below.
{ lib, stdenv, callPackage }:

let
  sources = callPackage ../../_sources/generated.nix { };
in
stdenv.mkDerivation (finalAttrs: {
  pname = "z13ctl-plus";
  version = sources.z13ctl-plus.version;

  src = sources.z13ctl-plus.src;

  # The upstream tarball has no single top-level directory (binary, contrib/ and
  # LICENSE sit side by side), so nixpkgs' automatic sourceRoot detection would
  # pick contrib/. Override it instead of skipping the unpack phase.
  setSourceRoot = ''
    sourceRoot=.
  '';

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 z13ctl-plus $out/bin/z13ctl-plus
    install -Dm644 contrib/udev/99-z13ctl-plus.rules $out/lib/udev/rules.d/99-z13ctl-plus.rules
    install -Dm644 contrib/systemd/system/z13ctl-plus-perms.service $out/lib/systemd/system/z13ctl-plus-perms.service
    install -Dm644 contrib/systemd/user/z13ctl-plus.service $out/lib/systemd/user/z13ctl-plus.service
    install -Dm644 contrib/systemd/user/z13ctl-plus.socket $out/lib/systemd/user/z13ctl-plus.socket

    # NixOS has no /usr/bin — point the rules and the perms unit at the store
    # copy (they carry the device permissions the daemon needs: hidraw for
    # Aura RGB, asus-wmi/asus-armoury attributes, PPT limits and the Armoury
    # Crate button).
    substituteInPlace $out/lib/udev/rules.d/99-z13ctl-plus.rules \
      --replace-fail "/usr/bin/z13ctl-plus" "$out/bin/z13ctl-plus"
    substituteInPlace $out/lib/systemd/system/z13ctl-plus-perms.service \
      --replace-fail "/usr/bin/z13ctl-plus" "$out/bin/z13ctl-plus"

    # systemd user managers do not necessarily have the system profile on PATH
    # (the unit failed with status 203/EXEC). Point ExecStart at the store path.
    substituteInPlace $out/lib/systemd/user/z13ctl-plus.service \
      --replace-fail "ExecStart=z13ctl-plus daemon" "ExecStart=$out/bin/z13ctl-plus daemon"

    runHook postInstall
  '';

  meta = {
    description = "Power, thermal and RGB control daemon for the ASUS ROG Flow Z13 (GZ302)";
    homepage = "https://github.com/aic0d3r/z13ctl-plus";
    license = lib.licenses.asl20;
    platforms = [ "x86_64-linux" ];
    mainProgram = "z13ctl-plus";
  };
})
