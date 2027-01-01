# QEngine — bpx03's C++/CUDA inference engine (Flash-Next lineage), built for
# the fleet's sm_86 (RTX 3090) and sm_89 (Ada) cards.
#
# Upstream builds against CUDA Toolkit 13.1+ and REJECTS GCC 16 as the nvcc
# host compiler (CMakeLists prefers /usr/bin/g++-15 when present) — we pin
# gcc14 explicitly. The engine artifacts are libqengine.so, libqflash.so and
# the flash_run binary; the OpenAI server layer is Python+torch upstream and
# is NOT part of this package (run it through the upstream uv environment,
# see docs/models/*.md and the deployment plan).
{ pkgs
, src
}:

let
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
cudaPkgs.cudaPackages.backendStdenv.mkDerivation (finalAttrs: {
  pname = "qengine";
  version = "unstable-${src.shortRev or "main"}";

  inherit src;

  # nvcc 13.x refuses GCC 16; use the GCC 14 wrapper as C/C++/CUDA host compiler.
  nativeBuildInputs = with cudaPkgs; [
    cmake
    ninja
    gcc14
  ] ++ (with cudaPkgs.cudaPackages; [
    cuda_nvcc
  ]);

  buildInputs = with cudaPkgs.cudaPackages; [
    cuda_cudart
    cuda_profiler_api
    libcublas
  ];

  cmakeFlags = [
    "-DCMAKE_BUILD_TYPE=Release"
    "-DCMAKE_C_COMPILER=${pkgs.gcc14}/bin/gcc"
    "-DCMAKE_CXX_COMPILER=${pkgs.gcc14}/bin/g++"
    "-DCMAKE_CUDA_HOST_COMPILER=${pkgs.gcc14}/bin/g++"
    "-DCMAKE_CUDA_ARCHITECTURES=86;89"
  ];

  # The server/ and tools/ trees are Python; build only the engine targets.
  buildTargets = [ "qengine" "qflash" "flash_run" "qflash_q35" "flash_run_q35" ];

  # Mistral 5's step_steer_check.cuh passes a runtime format string to printf
  # (upstream's own check helper); NixOS' -Werror=format-security rejects it.
  hardeningDisable = [ "format" ];

  # Mistral 5 Nano: upstream builds it with its own script (src/models/mistral5/build.sh),
  # not through CMake. One library covers 1-4 cards since 2.7.3 (build_mistral5/);
  # the server picks it by the number of cards in QE_DEVICES.
  # The script writes to $OUT (default ../../../build_mistral5 from its own directory);
  # postBuild runs after CMake's build in its build dir, where neither the source
  # tree nor $sourceRoot is at hand: find the tree under $NIX_BUILD_TOP (or the
  # store path) and put the output in $NIX_BUILD_TOP/mistral5-out for installPhase.
  postBuild = ''
    m5src=""
    for d in "$NIX_BUILD_TOP"/source src; do
      [ -d "$d/src/models/mistral5" ] && m5src="$d" && break
    done
    [ -n "$m5src" ] || { echo "mistral5 source tree not found" >&2; exit 1; }
    (cd "$m5src/src/models/mistral5" && \
      ARCHS="86;89" CXX=${pkgs.gcc14}/bin/g++ OUT="$NIX_BUILD_TOP/mistral5-out" \
      EXTRA="-L${pkgs.cudaPackages.cuda_cudart}/lib/stubs" bash build.sh)
  '';

  # Upstream declares no CMake install rules; collect the artifacts by hand.
  installPhase = ''
    runHook preInstall
    mkdir -p $out/bin $out/lib
    cp libqengine.so libqflash.so libqflash_q35.so $out/lib/
    cp flash_run flash_run_q35 $out/bin/
    cp "$NIX_BUILD_TOP/mistral5-out/libqmistral5.so" $out/lib/
    cp "$NIX_BUILD_TOP/mistral5-out/m5_run" $out/bin/ 2>/dev/null || true
    runHook postInstall
  '';

  meta = {
    description = "Fast open-source LLM inference engine in C++/CUDA (Flash-Next engine, CUDA sm_86+sm_89)";
    homepage = "https://github.com/bpx03/QEngine";
    license = pkgs.lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "flash_run";
  };
})
