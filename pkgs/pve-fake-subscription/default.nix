# pve-fake-subscription — writes a fake /etc/subscription so the Proxmox web UI
# stops asking for a licence on every login. It touches no system file: PVE reads
# that path itself, and the tool only fills it. Source: Jamesits/pve-fake-subscription.
{ lib
, stdenv
, callPackage
, python3
}:

let
  sources = callPackage ../../_sources/generated.nix { };
in

stdenv.mkDerivation {
  pname = "pve-fake-subscription";
  version = "unstable-${builtins.substring 0 8 sources.pve-fake-subscription.version}";

  src = sources.pve-fake-subscription.src;

  # patchShebangs rewrites the `#!/usr/bin/env python3` line, which needs the
  # interpreter present at build time.
  nativeBuildInputs = [ python3 ];

  dontBuild = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 usr/bin/pve-fake-subscription $out/bin/pve-fake-subscription
    patchShebangs $out/bin/pve-fake-subscription
    runHook postInstall
  '';

  meta = {
    description = "Write a fake Proxmox subscription file";
    homepage = "https://github.com/Jamesits/pve-fake-subscription";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}
