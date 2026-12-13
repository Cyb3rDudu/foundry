# ik_llama.cpp tracking upstream main.
#
# Kawrakow's llama.cpp fork: SOTA quant schemes, MoE-focused performance
# work and -mtprot; qwen4 support landed 2026-12. Built through the
# fork's own .devops/nix scope (same call carrier's llm/default.nix has
# always made), now packaged here so CI builds it once into the binary
# cache instead of every host compiling it.
#
# CUDA for sm_86 (Ampere: RTX 3090) and sm_89 (Ada: RTX 4060 Ti).
{ lib
, pkgs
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
  ikScope = cudaPkgs.callPackage "${src}/.devops/nix/scope.nix" {
    llamaVersion = "unstable-${src.shortRev or "main"}";
  };
in
ikScope.llama-cpp.overrideAttrs (old: {
  pname = "ik-llama-cpp";
  version = "unstable-${src.shortRev or "main"}";

  meta = (old.meta or { }) // {
    description = "llama.cpp fork with additional SOTA quants and improved performance (main branch, CUDA sm_86+sm_89)";
    mainProgram = "llama-server";
  };
})
