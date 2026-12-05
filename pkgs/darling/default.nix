# darling — local execution of Apple's macOS ADI daemon (Unicorn
# emulator) for anisette headers. The ADI MACHINE STATE (store.json,
# provisioning, CoreADI.x86_64) lives in the user's XDG state dir and
# is NOT part of the package — the machine identity must survive
# package upgrades untouched. This package only provides the Python
# runtime (darling CLI + unicorn engine); the systemd unit points
# DARLING_STATE at the state dir.
{ lib
, python3
, src
}:

python3.pkgs.buildPythonApplication {
  pname = "darling";
  version = "0.1.3";

  pyproject = true;

  nativeBuildInputs = [ python3.pkgs.setuptools ];

  src = "${src}/darling";

  propagatedBuildInputs = with python3.pkgs; [
    unicorn
    certifi
  ];

  # the emulator's functional tests exercise the machine state —
  # they run in the repo's own CI, not in the package build
  doCheck = false;

  meta = with lib; {
    description = "Local ADI/Anisette provider (Apple's ADI daemon under Unicorn)";
    license = licenses.gpl2Only;
    mainProgram = "darling";
  };
}
