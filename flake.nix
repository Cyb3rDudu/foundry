{
  description = "foundry — dudu's tool foundry: Nix package recipes + version pins, built on GitHub Actions, cached to a private OCI registry";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  # icloud-accountd source — private repo, pinned by tag; the lock
  # carries rev+hash. Auth via nix access-tokens (locally the gh CLI
  # token, on CI a short-lived GitHub App installation token).
  inputs.icloud-accountd = {
    url = "github:Cyb3rDudu/icloud-accountd/v0.1.11";
    flake = false;
  };
  # Preserve proxmox-nixos' own tested nixpkgs pin for its PBS library.
  inputs.proxmox-nixos.url = "github:SaumonNet/proxmox-nixos/2278f482722217c52a711362e7ced82c43153e92";
  # The fleet's proxmox-nixos fork: the PVE 9.3.1 packages drone runs. Its
  # packages build against the fork's own nixpkgs-stable pin, so upstream's
  # cache does not cover the bumped revisions. Deliberately a separate input
  # from the upstream one above — that pin still supplies proxmox-backup-qemu
  # to pve-qemu-reims, and pointing it at the fork would change that build.
  inputs.proxmox-nixos-fork.url = "github:Cyb3rDudu/proxmox-nixos/d182ebf";
  inputs.pve-reims-patch-src = {
    url = "github:Cyb3rDudu/pve-qemu-reims/42c0e94c362430a38a4d724f14beb1911fe239a0";
    flake = false;
  };
  # llama.cpp master — new architectures (qwen4) reach master long
  # before any stable release; the lock pins the moving branch and
  # `nix flake update llama-cpp` moves the pin.
  inputs.llama-cpp = {
    url = "github:ggml-org/llama.cpp";
    flake = false;
  };
  # ik_llama.cpp main — Kawrakow's fork (SOTA quants, MoE focus,
  # -mtprot); qwen4 support landed 2026-12. Pinned via the lock,
  # `nix flake update ikllama` moves the pin.
  inputs.ikllama = {
    url = "github:ikawrakow/ik_llama.cpp";
    flake = false;
  };
  # QEngine main — bpx03's CUDA engine; pinned via the lock, moved with
  # `nix flake update qengine`.
  inputs.qengine = {
    url = "github:bpx03/QEngine";
    flake = false;
  };
  # tailscale-gui-linux — GTK4 system tray for Tailscale on Linux
  inputs.tailscale-gui = {
    url = "github:khan-jubayer/tailscale-gui-linux";
    flake = false;
  };

  outputs = { nixpkgs, icloud-accountd, proxmox-nixos, proxmox-nixos-fork, pve-reims-patch-src, llama-cpp, ikllama, qengine, tailscale-gui, ... }:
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
        pveReimsPatchSrc = pve-reims-patch-src;
        inherit (proxmox-nixos.packages.${pkgs.stdenv.hostPlatform.system}) proxmox-backup-qemu;
      };
      linuxPkgs = pkgs:
        let icloudApps = pkgs.callPackage ./pkgs/icloud-suite { };
            vesper = pkgs.callPackage ./pkgs/vesper { };
            qenginePackage = pkgs.callPackage ./pkgs/qengine { src = qengine; };
            # PVE packages from the fleet's proxmox-nixos fork. They build
            # against the fork's nixpkgs-stable pin, not against the nixpkgs
            # this overlay runs on, so their store paths only match a consumer
            # pinning the same fork revision.
            pvePackages = proxmox-nixos-fork.packages.${pkgs.stdenv.hostPlatform.system};
        in {
        hylki = pkgs.callPackage ./pkgs/hylki { };
        inherit vesper;
        # Only the apps the fleet uses: photos, findmy and notes, with the
        # session layer coming from the private icloud-accountd service. The
        # remaining upstream apps (mail, calendar, contacts, reminders, drive,
        # the cli/session bundle and the raw suite) are not exposed: each
        # output would be its own CI job building the whole workspace.
        inherit (icloudApps) icloud-photos icloud-findmy icloud-notes;
        earport = pkgs.callPackage ./pkgs/earport { };
        llama-cpp = pkgs.callPackage ./pkgs/llama-cpp {
          src = llama-cpp;
        };
        ik-llama-cpp = pkgs.callPackage ./pkgs/ik-llama-cpp {
          src = ikllama;
        };
        qengine = qenginePackage;
        qengine-server = pkgs.callPackage ./pkgs/qengine-server {
          src = qengine;
          qengine = qenginePackage;
        };
        tailscale-gui = pkgs.callPackage ./pkgs/tailscale-gui {
          src = tailscale-gui;
        };
        memex = pkgs.callPackage ./pkgs/memex { };
        mnemosyne = pkgs.callPackage ./pkgs/mnemosyne { };
        scribe = pkgs.callPackage ./pkgs/scribe { };
        z13ctl-plus = pkgs.callPackage ./pkgs/z13ctl-plus { };
        hipfire = pkgs.callPackage ./pkgs/hipfire { };
        hipfire-beta = pkgs.callPackage ./pkgs/hipfire-beta { };
        machines = pkgs.callPackage ./pkgs/machines { };
        conversations = pkgs.callPackage ./pkgs/conversations { };
        reims-util = pkgs.callPackage ./pkgs/reims-util { };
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
        pve-fake-subscription = pkgs.callPackage ./pkgs/pve-fake-subscription { };
        # Proxmox VE's LXC runtime pieces: the fork's patched LXC and the
        # seccomp-proxy syscall daemon it talks to.
        lxc-pve = pkgs.callPackage ./pkgs/lxc-pve { };
        pve-lxc-syscalld = pkgs.callPackage ./pkgs/pve-lxc-syscalld { };
        rustconn = pkgs.callPackage ./pkgs/rustconn { };
        tuxdrop = pkgs.callPackage ./pkgs/tuxdrop { };
        opensound = pkgs.callPackage ./pkgs/opensound { };
        executioner = pkgs.callPackage ./pkgs/executioner { };
        eden-nx2 = pkgs.callPackage ./pkgs/eden-nx2 { };
        # The PVE packages drone takes unmodified from the fork. Upstream's
        # binary cache only covers the revisions it has not bumped; the
        # overridden ones (pve-manager, pve-ha-manager, pve-qemu-server,
        # pve-container, proxmox-ve) stay host configuration.
        pve-access-control = pvePackages.pve-access-control;
        pve-apiclient = pvePackages.pve-apiclient;
        pve-cluster = pvePackages.pve-cluster;
        pve-common = pvePackages.pve-common;
        pve-docs = pvePackages.pve-docs;
        pve-firewall = pvePackages.pve-firewall;
        pve-guest-common = pvePackages.pve-guest-common;
        pve-http-server = pvePackages.pve-http-server;
        pve-network = pvePackages.pve-network;
        pve-rs = pvePackages.pve-rs;
        pve-storage = pvePackages.pve-storage;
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
            reimsUtilBin = "${final.reims-util}/bin/reims-util";
          };
          pve-qemu-reims = pveReims final final.reims-vgpu;
          nixcache-proxy = final.callPackage ./pkgs/nixcache-proxy { };
        };

      packages.x86_64-linux =
        let
          sys = pkgsFor "x86_64-linux";
          reims = sys.callPackage ./pkgs/reims-vgpu { };
          reimsUtil = sys.callPackage ./pkgs/reims-util { };
          aliases = (builtins.fromJSON (builtins.readFile ./ci/packages.json)).aliases;
          packages = linuxPkgs sys // {
            nixcache-proxy = sys.callPackage ./pkgs/nixcache-proxy { };
            reims-vgpu-dist = reims.dist;
            reims-vgpu-qemu = reims.qemu;
            pve-qemu-reims = pveReims sys reims;
            reims-ctl = sys.callPackage ./pkgs/reims-ctl {
              reimsQemuBin = "${reims.qemu}/bin/qemu-system-x86_64";
              reimsUtilBin = "${reimsUtil}/bin/reims-util";
            };
            reims-util = reimsUtil;
          };
        in
        assert builtins.intersectAttrs aliases packages == { };
        packages // builtins.mapAttrs (_: target: packages.${target}) aliases;
    };
}
