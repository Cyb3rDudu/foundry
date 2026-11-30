{ pkgs }:

let
  py = pkgs.python3.pkgs;

  # nixpkgs marks fastembed as badPlatforms = [ "aarch64-linux" ] with the note
  # "terminate called after throwing an instance of
  # 'onnxruntime::OnnxRuntimeException'" (an older onnxruntime runtime crash on
  # ARM). onnxruntime builds fine for aarch64-linux and the note predates
  # current builds, so we relax the platform restriction here (package-local
  # fix — no global overlay) to enable mnemosyne on mothership.
  fastembedForHost = py.fastembed.overrideAttrs (old: {
    meta = (old.meta or { }) // { badPlatforms = [ ]; };
  });
  # mcp 2.x — nixpkgs ships 1.29.0, whose lowlevel Server() lacks the
  # on_list_tools/on_call_tool constructor keywords mnemosyne 3.15.1
  # uses (its pyproject declares mcp>=2.0.0). Without this override every
  # `mnemosyne mcp` handshake (Codex et al.) dies with a TypeError.
  mcp2 = import ../mcp2 { inherit pkgs; };
  # Version and source tracked by nvfetcher (nvfetcher.toml).
  sources = pkgs.callPackage ../../_sources/generated.nix { };
in
# Mnemosyne — local-first AI memory (SQLite + sqlite-vec + FTS5).
  # Used by the pi extension @mnemosyne-oss/pi-mnemosyne, which spawns the
  # `mnemosyne` CLI (store/recall/delete/stats/sleep). Built fully local:
  # fastembed + sqlite-vec give offline vector search, no API key required.
  # Built from the upstream git tag (NOT the PyPI sdist): the v0.5.0 tag carries
  # security patch GHSA-v825-68pf-4mfh (PR #493 — write-approval bypass + path
  # traversal) that is NOT in the published mnemosyne-memory 3.14.0 wheel. The
  # core still reports __version__ = "3.14.0" at this tag. Bumped via:
  # nix-prefetch-url --unpack .../archive/v0.5.0.tar.gz, then `nix hash to-sri`.
py.buildPythonApplication {
  pname = "mnemosyne-memory";
  version = pkgs.lib.removePrefix "v" sources.mnemosyne.version;
  format = "pyproject";
  src = sources.mnemosyne.src;
  # The GitHub tarball is the whole repo (hermes provider, integrations, ...);
  # constrain packaging to just the `mnemosyne` module tree (sdist-equivalent).
  postPatch = ''
    # GitHub tarball = whole repo; keep packaging to the `mnemosyne` module
    # tree only (mirrors the clean PyPI sdist we used before).
    sed -i '/^\[tool.setuptools.packages.find\]/a include = ["mnemosyne*"]' pyproject.toml
  '';
  propagatedBuildInputs = with py; [
    pyyaml # core
    cryptography # sync encryption (mnemosyne sync --encrypt)
    mcp2 # `mnemosyne mcp` server (other MCP clients)
    anyio # mcp dependency
    fastembedForHost # local embeddings (bge-small-en-v1.5), ARM-enabled
    sqlite-vec # in-SQLite vector search
  ];
  # pyproject (PEP-517) build backend — nixpkgs does not auto-inject it.
  nativeBuildInputs = with py; [
    setuptools
    wheel
  ];
  doCheck = false; # tests need a live DB; out of scope for packaging
}
