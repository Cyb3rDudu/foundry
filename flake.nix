{
  description = "foundry — dudu's tool foundry: Nix package recipes + version pins, built on GitHub Actions, cached to a private OCI registry";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  outputs = { self, nixpkgs }:
    let
      # Consumers override this via inputs.foundry.inputs.nixpkgs.follows,
      # so their pin wins and recipes evaluate against THEIR nixpkgs.
      pkgsFor = system: import nixpkgs { inherit system; };
    in
    {
      # The overlay is the consumption interface: applied to a host's nixpkgs
      # it makes every recipe available as pkgs.<name> — btop semantics.
      overlays.default = final: _prev: {
        z13ctl-plus = final.callPackage ./pkgs/z13ctl-plus { };
      };

      packages.x86_64-linux = rec {
        z13ctl-plus = (pkgsFor "x86_64-linux").callPackage ./pkgs/z13ctl-plus { };
        default = z13ctl-plus;
      };
    };
}
