{
  description = "foundry — dudu's tool foundry: Nix package recipes + version pins, built on GitHub Actions, cached to a private OCI registry";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  outputs = { self, nixpkgs }:
    let
      # Consumers override this via inputs.foundry.inputs.nixpkgs.follows,
      # so their pin wins and recipes evaluate against THEIR nixpkgs.
      # allowUnfree: some recipes repack proprietary release artifacts
      # (chatgpt) — the NARs only ever go to the private registry.
      pkgsFor = system: import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
      linuxPkgs = pkgs: {
        chatgpt = pkgs.callPackage ./pkgs/chatgpt { };
        hylki = pkgs.callPackage ./pkgs/hylki { };
        earport = pkgs.callPackage ./pkgs/earport { };
        memex = pkgs.callPackage ./pkgs/memex { };
        scribe = pkgs.callPackage ./pkgs/scribe { };
        tork = pkgs.callPackage ./pkgs/tork { };
        z13ctl-plus = pkgs.callPackage ./pkgs/z13ctl-plus { };
        zotero = pkgs.callPackage ./pkgs/zotero { };
      };
    in
    {
      # The overlay is the consumption interface: applied to a host's nixpkgs
      # it makes every recipe available as pkgs.<name> — btop semantics.
      overlays.default = final: _prev: linuxPkgs final;

      packages.x86_64-linux = linuxPkgs (pkgsFor "x86_64-linux") // {
        default = self.packages.x86_64-linux.z13ctl-plus;
      };
    };
}
