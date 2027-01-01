{ pkgs, src, qengine }:

let
  # The deployed models use the upstream text server. Vision is opt-in
  # upstream and needs a separate CUDA PyTorch runtime.
  python = pkgs.python3.withPackages (ps: with ps; [
    fastapi uvicorn jinja2 tokenizers numpy llguidance nvidia-ml-py
    rich httpx
  ]);
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "qengine-server";
  version = "unstable-${src.shortRev or "main"}";
  inherit src;
  nativeBuildInputs = [ pkgs.makeWrapper ];
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/qengine" "$out/bin"
    cp -r server data VERSION "$out/share/qengine/"
    ln -s ${qengine}/lib "$out/share/qengine/build"
    ln -s ${qengine}/lib "$out/share/qengine/build_mistral5"
    makeWrapper ${python}/bin/python3 "$out/bin/qengine-server" \
      --add-flags "$out/share/qengine/server/app.py" \
      --prefix LD_LIBRARY_PATH : /run/opengl-driver/lib
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/qengine-server" --help >/dev/null
    runHook postInstallCheck
  '';

  meta = qengine.meta // {
    description = "OpenAI and Anthropic-compatible QEngine server";
    mainProgram = "qengine-server";
  };
}
