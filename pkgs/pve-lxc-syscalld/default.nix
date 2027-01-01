# pve-lxc-syscalld — Proxmox VE's LXC seccomp-proxy syscall daemon. LXC hands
# the syscalls a container may not issue itself to this service over a
# SOCK_SEQPACKET socket in /run/pve-lxc-syscalld/socket.
{ lib
, fetchgit
, rustPlatform
, systemd
}:

rustPlatform.buildRustPackage rec {
  pname = "pve-lxc-syscalld";
  version = "2.0.2";

  src = fetchgit {
    url = "https://git.proxmox.com/git/pve-lxc-syscalld.git";
    rev = "410afbcbd5d629533ccb407072517dbe9525f5b2";
    hash = "sha256-qg69gt90tYJJwrjWT47LfW6JfwUXyUT0kqykKXPPBqg=";
    fetchSubmodules = false;
  };

  cargoLock.lockFile = ./Cargo.lock;

  # The repository ships no lockfile, so the pinned one is copied into the
  # source tree before the cargo setup hook validates it. Its .cargo/config.toml
  # points crates-io at Debian's /usr/share/cargo/registry, which the vendored
  # crates from cargoLock replace.
  postPatch = ''
    cp ${./Cargo.lock} Cargo.lock
    rm -f .cargo/config.toml
  '';

  # The daemon reports readiness through sd_notify(), which it links directly
  # from libsystemd.
  buildInputs = [ systemd.dev ];

  postInstall = ''
    install -Dm755 "$out/bin/pve-lxc-syscalld" \
      "$out/libexec/pve-lxc-syscalld/pve-lxc-syscalld"
  '';

  meta = {
    description = "Proxmox VE LXC seccomp-proxy syscall handler daemon";
    homepage = "https://git.proxmox.com/?p=pve-lxc-syscalld.git";
    license = lib.licenses.agpl3Plus;
    platforms = lib.platforms.linux;
    mainProgram = "pve-lxc-syscalld";
  };
}
