# hipfire (beta) — test pin for the Qwen4-35B-A3B tags on halo.
# The qwen4:35b-a3b registry entries (upstream Qwen/Qwen4-35B-A3B, arch 16)
# exist only on the beta branch; the pinned stable v0.4.8 recipe does not
# carry them. The registry requires hipfire >= a392714c71 (MTP prompt fill on
# the 35B head's Q8G256 decode copies); the beta branch tip that nvfetcher
# pins sits 150+ commits past it, including the gfx1151 NPU-trunk
# session-cache fix (HIPF-477).
# Kernels are packaged for gfx1151 only (halo's arch): the registry pack
# covers the admitted route, everything outside it JIT-compiles at load.
{ callPackage, buildEnv, rocmPackages }:
let
  sources = callPackage ../../_sources/generated.nix { };
  src = sources.hipfire-beta.src;

  # ROCm combined prefix (see pkgs/hipfire): one directory holding
  # libamdhip64 (clr), libhsa-runtime64 (rocm-runtime) and the device-libs
  # bitcode hipcc probes at compile time; upstream's rocm-root.nix joins
  # the same three below this override.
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
    gpuTargets = [ "gfx1151" ];
    rocmPackages = rocmPackages // { clr = hipfireRocm; };
  };
in
callPackage (src + "/nix/package.nix") {
  inherit src;
  rocmSupport = true;
  inherit kernels;
}