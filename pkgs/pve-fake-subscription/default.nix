# pve-fake-subscription — writes a fake /etc/subscription so the Proxmox web UI
# stops asking for a licence on every login. It touches no system file: PVE reads
# that path itself, and the tool only fills it. Source: Jamesits/pve-fake-subscription.
{ lib
, stdenv
, fetchFromGitHub
, python3
}:

stdenv.mkDerivation {
  pname = "pve-fake-subscription";
  version = "unstable-2026-12-12";

  src = fetchFromGitHub {
    owner = "Jamesits";
    repo = "pve-fake-subscription";
    rev = "c7823ee37e76f3d189c2e0e0de2659bd559c4f6b";
    hash = "sha256-1RZI7pnczwU8BbD5jWcF3L7VDoTYtHqNw/PVLDcM/Do=";
  };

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
