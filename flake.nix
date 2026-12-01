{
  description = "foundry — dudu's tool foundry: Nix package recipes + version pins, built on GitHub Actions, cached to a private OCI registry";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  outputs = { self, nixpkgs }:
    let
      # reims-vgpu source pin, shared by the recipe default and the
      # reims-ctl wiring (callPackage would otherwise inject pkgs.src).
      reimsPin = {
        owner = "steelbrain";
        repo = "reims-vgpu";
        rev = "f1c518d312f75715c73dbc2a4ca1f6ebca1b12f9";
        hash = "sha256-qLObhfhbaNgBJH3bDSbnF8DGcAinu3mi/rqzHeLXKhw=";
      };
      # Consumers override this via inputs.foundry.inputs.nixpkgs.follows,
      # so their pin wins and recipes evaluate against THEIR nixpkgs.
      # allowUnfree stays permissive for future proprietary repacks
      # (NARs only ever go to the private registry).
      pkgsFor = system: import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
      linuxPkgs = pkgs: {
        hylki = pkgs.callPackage ./pkgs/hylki { };
        earport = pkgs.callPackage ./pkgs/earport { };
        memex = pkgs.callPackage ./pkgs/memex { };
        mnemosyne = pkgs.callPackage ./pkgs/mnemosyne { };
        scribe = pkgs.callPackage ./pkgs/scribe { };
        z13ctl-plus = pkgs.callPackage ./pkgs/z13ctl-plus { };
        hipfire = pkgs.callPackage ./pkgs/hipfire { };
        machines = pkgs.callPackage ./pkgs/machines { };
      };
    in
    {
      # The overlay is the consumption interface: applied to a host's nixpkgs
      # it makes every recipe available as pkgs.<name> — btop semantics.
      overlays.default = final: _prev:
        linuxPkgs final // {
          # reims-vgpu is a set ({ dist, qemu }); reims-ctl consumes the
          # vendored QEMU binary from it.
          reims-vgpu = final.callPackage ./pkgs/reims-vgpu { };
          reims-ctl = final.callPackage ./pkgs/reims-ctl {
            src = final.fetchFromGitHub reimsPin;
            reimsQemuBin = "${final.reims-vgpu.qemu}/bin/qemu-system-x86_64";
          };
        };

      packages.x86_64-linux =
        let
          sys = pkgsFor "x86_64-linux";
          reims = sys.callPackage ./pkgs/reims-vgpu { };
        in
        linuxPkgs sys // {
          inherit (reims) dist qemu;
          reims-vgpu-dist = reims.dist;
          reims-vgpu-qemu = reims.qemu;
          reims-ctl = sys.callPackage ./pkgs/reims-ctl {
            src = sys.fetchFromGitHub reimsPin;
            reimsQemuBin = "${reims.qemu}/bin/qemu-system-x86_64";
          };
          default = self.packages.x86_64-linux.z13ctl-plus;
        };
    };
}
