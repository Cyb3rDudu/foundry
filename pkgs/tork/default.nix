{ lib
, buildGoModule
, callPackage
, writableTmpDirAsHomeHook
, go_1_26
,
}:
let
  sources = callPackage ../../_sources/generated.nix { };
in
# Vendored tork (terminal torrent search + download client). Upstream ships
  # packaging/nix/package.nix — kept 1:1 except pinning go_1_26 (tork requires
  # exactly >= 1.26.10; our unstable carries that version).
  # To bump: `nvfetcher` (nvfetcher.toml) moves version + source; vendorHash
  # stays manual (upstream flake.nix / re-prefetch).
buildGoModule rec {
  pname = "tork";
  version = lib.removePrefix "v" sources.tork.version;

  src = sources.tork.src;

  vendorHash = "sha256-gQLqY3trLGP/2teQlR+px+/iIKyzEs90pi52ufRXufc=";

  go = go_1_26;

  subPackages = [ "cmd/tork" ];

  ldflags = [
    "-s"
    "-w"
    "-X main.version=${version}"
  ];

  nativeBuildInputs = [ writableTmpDirAsHomeHook ];

  # health_test.go and friends probe network providers
  doCheck = false;

  meta = {
    description = "Terminal torrent search and download client";
    homepage = "https://github.com/melqtx/tork";
    license = lib.licenses.mit;
    mainProgram = "tork";
    platforms = lib.platforms.unix;
  };
}
