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
  # The exact source tree the drone QEMU binary was built from (branch drone-src
  # of the private patches repository). As a flake input, nix fetches it with the
  # access-tokens, and `nix flake archive` materialises it inside the CI token
  # window — a recipe-level fetchgit would run unauthenticated in the sandbox.
  inputs.pve-drone-src = {
    url = "github:Cyb3rDudu/pve-qemu-reims/633b4111654ef7a673dc26ac2218a5b6adfd3c14";
    flake = false;
  };
  # Preserve proxmox-nixos' own tested nixpkgs pin for its PBS library.
  inputs.proxmox-nixos.url = "github:Cyb3rDudu/proxmox-nixos/d182ebf";

  outputs = { self, nixpkgs, icloud-accountd, proxmox-nixos, pve-drone-src }:
    let
      # Consumers override this via inputs.foundry.inputs.nixpkgs.follows,
      # so their pin wins and recipes evaluate against THEIR nixpkgs.
      # allowUnfree stays permissive for future proprietary repacks
      # (NARs only ever go to the private registry).
      pkgsFor = system: import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
      pveReims = pkgs: reims: pkgs.callPackage ./pkgs/pve-qemu-reims {
        reimsDist = reims.dist;
        inherit (proxmox-nixos.packages.${pkgs.stdenv.hostPlatform.system}) proxmox-backup-qemu;
        pveDroneSrc = pve-drone-src;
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
          pve-qemu-reims = pveReims final final.reims-vgpu;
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
          # The PVE set as drone evaluates it: the fork's packages against the
          # fleet nixpkgs, which is what makes the store paths identical to the
          # ones the host asks for. dr*one* overrides pve-qemu-server with the
          # Reims QEMU on top of this, so that one stays host-local.
          pve = import (proxmox-nixos.outPath + "/pkgs") { pkgs = sys; };
        in
        linuxPkgs sys // {
          # The PVE stack itself is built by drone from the fork; only the QEMU
          # is published here, since that is the expensive artifact.
          inherit (pve) pve-rs;
          nixcache-proxy = sys.callPackage ./pkgs/nixcache-proxy {
            src = self.outPath;
          };
          inherit (reims) dist qemu;
          reims-vgpu-dist = reims.dist;
          reims-vgpu-qemu = reims.qemu;
          pve-qemu-reims = pveReims sys reims;
          reims-ctl = sys.callPackage ./pkgs/reims-ctl {
            reimsQemuBin = "${reims.qemu}/bin/qemu-system-x86_64";
          };
          default = self.packages.x86_64-linux.z13ctl-plus;
        };
    };
}
