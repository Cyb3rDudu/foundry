{ pkgs }:

# mcp-types — shared type models split out of the mcp 2.x SDK.
# Not yet in nixpkgs; tiny leaf package (pydantic + typing-extensions).
pkgs.python3.pkgs.buildPythonPackage rec {
  pname = "mcp-types";
  version = "2.2.0";
  format = "pyproject";
  src = pkgs.fetchurl {
    url = "https://files.pythonhosted.org/packages/ae/91/762d7755d971aff8a28d75f7961656148edf27875c8026e6385aaab08ae7/mcp_types-2.2.0.tar.gz";
    hash = "sha256-0+1TcD3dENnGOZ8p0yK7ZvP2erQTSKyFVroj4H/t760=";
  };
  nativeBuildInputs = with pkgs.python3.pkgs; [ hatchling uv-dynamic-versioning ];
  propagatedBuildInputs = with pkgs.python3.pkgs; [ pydantic typing-extensions ];
  doCheck = false;
}
