# icloud-accountd — Go daemon for iCloud auth on Linux: ADI machine
# session, CloudKit keychain sync mirror (vault), D-Bus surface.
# Source: the private icloud-accountd repo, pinned as a foundry flake
# input (git+ssh, tag ref — the lock carries rev+hash). This package
# covers the CGO-free binaries (daemon, nmh, vault child); the GTK UI
# is a separate recipe (icloud-accountd-ui).
{ lib
, buildGoModule
, src
}:

buildGoModule {
  pname = "icloud-accountd";
  version = "0.1.10";

  inherit src;

  # CGO stays off: the daemon observes /proc/<caller>/exe for the
  # client-identity contract and must stay a portable static binary;
  # nmh and the vault child have no native deps either.
  env.CGO_ENABLED = 0;

  subPackages = [
    "cmd/icloud-accountd"
    "cmd/icloud-accountd-nmh"
    "cmd/icloud-accountd-vault"
  ];

  vendorHash = "sha256-Hvb9i1rdjVPeE1ZCkxfdgfw+WQTj7enlvSxTd8FSeQM=";

  # no tests in the closure build — the repo's test suite needs the
  # development environment (D-Bus, state fixtures) and runs in CI there
  doCheck = false;

  meta = with lib; {
    description = "iCloud account daemon (ADI machine, CloudKit sync mirror, D-Bus surface)";
    license = licenses.gpl2Only;
    mainProgram = "icloud-accountd";
  };
}
