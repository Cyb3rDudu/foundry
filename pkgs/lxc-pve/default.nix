# lxc-pve — Proxmox's LXC fork. The upstream release (7.0.0) is the same one
# nixpkgs builds; the PVE-specific parts come from the Debian packaging in
# git.proxmox.com/git/lxc.git: the PVE and AppArmor patches, the template
# configuration files and the AppArmor ABI definition.
{ lib
, fetchgit
, lxc
}:

let
  # Debian metadata, patches and the config/*.conf.in templates. The source
  # tree for the build itself stays the upstream release nixpkgs pins.
  pveDebianSrc = fetchgit {
    url = "https://git.proxmox.com/git/lxc.git";
    rev = "680dfc7595269dff54d7d262f3cb7dc4b5297f3d";
    hash = "sha256-GXWH7MDegkvtOXdYfC8+Fv8a8SJqef0gnpUf+gm9yNM=";
    fetchSubmodules = false;
  };
in
lxc.overrideAttrs (old: {
  pname = "lxc-pve";
  version = "7.0.0";
  __intentionallyOverridingVersion = true;

  patches = old.patches ++ [
    "${pveDebianSrc}/debian/patches/apparmor/0001-apparmor-allow-lxc-start-to-create-user-namespaces.patch"
    "${pveDebianSrc}/debian/patches/apparmor/0002-apparmor-use-abi-directive-in-apparmor-profiles.patch"
    "${pveDebianSrc}/debian/patches/pve/0001-PVE-Config-deny-rw-mounting-of-sys-and-proc.patch"
    "${pveDebianSrc}/debian/patches/pve/0002-PVE-Config-attach-always-use-getent.patch"
    "${pveDebianSrc}/debian/patches/pve/0003-dhclient-script-set-RFC3442-classless-routes.patch"
    "${pveDebianSrc}/debian/patches/cgroupv1-warnings/0001-PVE-Revert-lxc-conf-drop-cgroup1-config-options-lxc..patch"
    "${pveDebianSrc}/debian/patches/cgroupv1-warnings/0002-PVE-ignore-cgroupv1-settings-with-a-warning.patch"
  ];

  # Debian's Makefile generates debian/config from config/*.conf.in before the
  # package build; those files are not in the repository, so the substitution
  # happens here.
  postInstall = (old.postInstall or "") + ''
    install -d "$out/share/lxc/config" "$out/etc/apparmor.d/abi"
    for i in ${pveDebianSrc}/config/*.conf.in; do
      name=$(basename "$i" .in)
      sed "s|@LXCTEMPLATECONFIG@|$out/share/lxc/config|g" "$i" > "$out/share/lxc/config/$name"
    done
    install -m644 "${pveDebianSrc}/debian/apparmor-abi/lxc" "$out/etc/apparmor.d/abi/lxc"
  '';

  meta = (old.meta or { }) // {
    description = "Proxmox VE's LXC fork with the PVE and AppArmor patches";
    homepage = "https://git.proxmox.com/?p=lxc.git";
    license = lib.licenses.lgpl21Plus;
    platforms = lib.platforms.linux;
  };
})
