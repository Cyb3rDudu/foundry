# llama.cpp tracking upstream master.
#
# Exposed as pkgs.llama-cpp through the overlay, intentionally shadowing
# the stale nixpkgs stable build (v1.0.0 predates the qwen4
# architecture, which only exists on master and in nightly releases).
# The master branch is pinned through the flake lock — 'nix flake
# update llama-cpp' moves the pin. CUDA only, compiled for sm_86
# (Ampere: RTX 3090) and sm_89 (Ada: RTX 4060 Ti).
#
# GGML_CUDA_FA_ALL_QUANTS keeps flash attention available for quantized
# KV caches (-ctk/-ctv q8_0 and friends), mirroring the unified
# container build in the llama-swap checkout.
{ pkgs
, src
}:

let
  # Self-contained CUDA import: consumers apply the overlay to their own
  # nixpkgs (which is not CUDA-configured), so the recipe configures its
  # own instance of the same revision via pkgs.path. This keeps store
  # paths identical between CI builds and hosts, so the binary cache
  # serves a hit.
  cudaPkgs = import pkgs.path {
    system = pkgs.stdenv.hostPlatform.system;
    config = {
      allowUnfree = true;
      cudaSupport = true;
      cudaCapabilities = [ "8.6" "8.9" ];
      cudaEnableForwardCompat = true;
    };
  };
in
cudaPkgs.llama-cpp.overrideAttrs (old: {
  pname = "llama-cpp";
  version = "unstable-${src.shortRev or "master"}";

  inherit src;

  # Upstream moved the web UI out of the tree (llama.app); the nixpkgs
  # recipe still pushd's into tools/ui for an npm build, which fails on
  # master. The package only needs the server binaries for the
  # OpenAI-compatible API behind llama-swap, so strip the npm machinery
  # entirely: no UI build step, no npm cache hook, no node runtime.
  npmDeps = pkgs.emptyDirectory;
  preConfigure = "";
  nativeBuildInputs = builtins.filter
    (p: !(pkgs.lib.hasInfix "npm-config-hook" "${p}"))
    (old.nativeBuildInputs or [ ]);

  # master's CUDA backend includes NVML for GPU monitoring; the nvml.h
  # header comes from cuda_nvml_dev (runtime libnvidia-ml is provided by
  # the host driver via autoAddDriverRunpath).
  buildInputs = (old.buildInputs or [ ]) ++ [
    cudaPkgs.cudaPackages.cuda_nvml_dev
  ];

  cmakeFlags = (old.cmakeFlags or [ ]) ++ [
    "-DGGML_CUDA_FA_ALL_QUANTS=ON"
  ];

  meta = (old.meta or { }) // {
    description = "Port of Facebook's LLaMA model in C/C++ (master branch, CUDA sm_86+sm_89)";
  };
})
