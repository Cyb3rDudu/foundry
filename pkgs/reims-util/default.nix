{ lib
, rustPlatform
, fetchFromGitHub
}:

# reims-util builds what an x86-64 macOS VM boots from: an OpenCore image
# (OVMF code and variables beside it) and macOS installers from Apple's own
# files. reims-ctl runs it for `update-opencore` and new VMs; the REV below
# is the one reims-ctl pins (crates/reims-ctl/src/reims_util.rs, REV const) —
# keep the two in lockstep when the reims pin moves.
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "reims-util";
  version = "0.1.0-unstable-2026-12-15";

  src = fetchFromGitHub {
    owner = "steelbrain";
    repo = "reims-util";
    # crates/reims-ctl@aa99387's pin (reims_util.rs REV)
    rev = "fbf681d0a988c1fa738de897bc6c75c8158a99ab";
    hash = "sha256-gJ434pjzgfT/3kGEcGGki0kLxVgFWPdlSvmHVT+ofR0=";
  };

  cargoHash = "sha256-0Yo/VPiPvM6MXA9OIT54hTA25+IBaxCOZ72VGKxv6+8=";

  doCheck = false;

  meta = {
    description = "OpenCore images and macOS installers for reims-vgpu VMs";
    homepage = "https://github.com/steelbrain/reims-util";
    license = [ lib.licenses.gpl2Plus lib.licenses.lgpl3Plus ];
    mainProgram = "reims-util";
    platforms = [ "x86_64-linux" ];
  };
})
