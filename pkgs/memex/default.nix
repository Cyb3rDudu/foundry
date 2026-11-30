# memex — index and search local agent conversation history (Claude Code, Codex,
# Pi, OpenCode, Copilot, Cursor). Upstream publishes static Linux binaries; this
# repackages one, since the project is not in nixpkgs.
{ lib, stdenv, callPackage, autoPatchelfHook, zlib, openssl, onnxruntime }:

let
  sources = callPackage ../../_sources/generated.nix { };
in
stdenv.mkDerivation (finalAttrs: {
  pname = "memex";
  version = sources.memex.version;

  src = sources.memex.src;

  # Single binary at the archive root; the automatic sourceRoot detection would
  # try to treat it as a directory.
  setSourceRoot = ''
    sourceRoot=.
  '';

  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [ zlib openssl stdenv.cc.cc.lib onnxruntime ];

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 memex $out/bin/memex
    runHook postInstall
  '';

  meta = {
    description = "Index and search local agent conversation history";
    homepage = "https://github.com/nicosuave/memex";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "memex";
  };
})
