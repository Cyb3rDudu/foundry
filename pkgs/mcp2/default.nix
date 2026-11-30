{ pkgs }:

let
  py = pkgs.python3.pkgs;
in
# mcp 2.x — the Model Context Protocol SDK generation required by
  # mnemosyne (`mcp>=2.0.0` in its pyproject). nixpkgs still ships
  # 1.29.0, whose lowlevel Server() lacks the on_list_tools/on_call_tool
  # constructor keywords mnemosyne's `mnemosyne mcp` entry point uses —
  # which made every MCP client handshake (Codex) die with a TypeError.
  # Local override until nixpkgs catches up; then drop this package.
py.buildPythonPackage rec {
  pname = "mcp";
  version = "2.2.0";
  format = "pyproject";
  src = pkgs.fetchPypi {
    inherit pname version;
    hash = "sha256-LcN+yxl0vs3Ovb91YefBWgfbvyC6IboWw1k7MDizr70=";
  };
  nativeBuildInputs = with py; [ hatchling uv-dynamic-versioning ];
  propagatedBuildInputs = [
    py.anyio
    py.click
    py.httpx2
    py.jsonschema
    py.pydantic
    py.pydantic-settings
    (import ./types.nix { inherit pkgs; })
    py.opentelemetry-api
    py.pyjwt
    py.python-multipart
    py.sse-starlette
    py.starlette
    py.typing-extensions
    py.typing-inspection
    py.uvicorn
    py.rich
  ];
  doCheck = false;
}
