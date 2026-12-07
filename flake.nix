{
  description = "foundry — dudu's tool foundry: Nix package recipes + version pins, built on GitHub Actions, cached to a private OCI registry";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  # icloud-accountd source — private repo, pinned by tag; the lock
  # carries rev+hash. Auth via nix access-tokens (locally the gh CLI
  # token, on CI a PAT secret — see the workflow).
  inputs.icloud-accountd = {
    url = "github:Cyb3rDudu/icloud-accountd/v0.1.3";
    flake = false;
  };
  outputs = { self, nixpkgs, icloud-accountd }:
    let
      # Consumers override this via inputs.foundry.inputs.nixpkgs.follows,
      # so their pin wins and recipes evaluate against THEIR nixpkgs.
      # allowUnfree stays permissive for future proprietary repacks
      # (NARs only ever go to the private registry).
      pkgsFor = system: import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
      linuxPkgs = pkgs:
        let icloudApps = pkgs.callPackage ./pkgs/icloud-suite { };
            vesper = pkgs.callPackage ./pkgs/vesper { };
        in {
        hylki = pkgs.callPackage ./pkgs/hylki { };
        inherit vesper;
        inherit (icloudApps) icloud icloud-photos icloud-findmy icloud-notes icloud-reminders icloud-drive icloud-suite;
        earport = pkgs.callPackage ./pkgs/earport { };
        memex = pkgs.callPackage ./pkgs/memex { };
        mnemosyne = pkgs.callPackage ./pkgs/mnemosyne { };
        scribe = pkgs.callPackage ./pkgs/scribe { };
        z13ctl-plus = pkgs.callPackage ./pkgs/z13ctl-plus { };
        hipfire = pkgs.callPackage ./pkgs/hipfire { };
        machines = pkgs.callPackage ./pkgs/machines { };
        icloud-accountd = pkgs.callPackage ./pkgs/icloud-accountd {
          src = icloud-accountd;
        };
        icloud-accountd-ui = pkgs.callPackage ./pkgs/icloud-accountd-ui {
          src = icloud-accountd;
        };
        darling = pkgs.callPackage ./pkgs/darling {
          src = icloud-accountd;
        };
        solidcraft = pkgs.callPackage ./pkgs/solidcraft { };
        rustconn = pkgs.callPackage ./pkgs/rustconn { };
        opensound = pkgs.callPackage ./pkgs/opensound { };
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
            reimsQemuBin = "${final.reims-vgpu.qemu}/bin/qemu-system-x86_64";
          };
          # The same QEMU fork, presented the way Proxmox VE execs it.
          pve-qemu-reims = final.callPackage ./pkgs/pve-qemu-reims {
            qemu = final.reims-vgpu.qemu;
          };
          # Proxy over the flake's own source: the script is versioned with
          # the recipes it serves (no nvfetcher self-tracking pin lag).
          nixcache-proxy = final.callPackage ./pkgs/nixcache-proxy {
            src = self.outPath;
          };
        };

      packages.x86_64-linux =
        let
          sys = pkgsFor "x86_64-linux";
          reims = sys.callPackage ./pkgs/reims-vgpu { };
        in
        linuxPkgs sys // {
          nixcache-proxy = sys.callPackage ./pkgs/nixcache-proxy {
            src = self.outPath;
          };
          inherit (reims) dist qemu;
          reims-vgpu-dist = reims.dist;
          reims-vgpu-qemu = reims.qemu;
          reims-ctl = sys.callPackage ./pkgs/reims-ctl {
            reimsQemuBin = "${reims.qemu}/bin/qemu-system-x86_64";
          };
          pve-qemu-reims = sys.callPackage ./pkgs/pve-qemu-reims {
            qemu = reims.qemu;
          };
          default = self.packages.x86_64-linux.z13ctl-plus;
        };
    };
}
