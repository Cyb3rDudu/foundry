# hipfire — RDNA-native LLM inference engine (warpfront), gfx1151
# first-class: UMA host mapping, hand-written HIP kernels, DFlash/MTP
# speculation. Port of the former halo llm module's packaging: builds
# their nix/package.nix (Rust CLI) and nix/kernels.nix (HIP kernels)
# against this nixpkgs' ROCm, with a combined ROCm prefix (clr +
# rocm-runtime + rocm-device-libs) replacing the bare clr their
# kernels.nix expects.
#
# Pinned commit: validated against the model set (nix-conf flake.lock
# era); their flake builds against their own unstable nixpkgs with
# ROCm 7.2.3 — building here pins the recipe to this repo's nixpkgs.
{ fetchFromGitHub, buildEnv, rocmPackages, callPackage }:
let
  src = fetchFromGitHub {
    owner = "warpfront";
    repo = "hipfire";
    rev = "d435a753d8787c12feacdc78b93e6abea9d3af58";
    hash = "sha256-L8LnqgKZ0l/QgNQhuVn0urY7O1rwa/ID0N2tohH2tgI=";
  };

  # ROCm combined prefix: one directory with libamdhip64 (from clr),
  # libhsa-runtime64 (from rocm-runtime), and the device-libs bitcode
  # that hipcc needs at compile time. Their build script probes this
  # single prefix for all three.
  hipfireRocm = buildEnv {
    name = "rocm-hipfire-combined";
    paths = with rocmPackages; [
      clr
      rocm-runtime
      rocm-device-libs
    ];
  };

  kernels = callPackage (src + "/nix/kernels.nix") {
    inherit src;
    rocmPackages = rocmPackages // { clr = hipfireRocm; };
  };
in
callPackage (src + "/nix/package.nix") {
  inherit src;
  rocmSupport = true;
  inherit kernels;
}
