# foundry

<p align="center">
  <img src="assets/foundry-banner.png" alt="foundry — NixOS tool foundry" width="360">
</p>

nixos tool foundry: Nix package recipes + version pins, centrally managed.

- **Recipes** live in `pkgs/<name>/`. Source pins live in `_sources/`,
  `flake.lock` or the recipe that uses them.
- **Consumption**: hosts apply `overlays.default` to their nixpkgs and use
  `pkgs.<name>` like any nixpkgs package. Consumers should pin
  `inputs.foundry.inputs.nixpkgs.follows = "nixpkgs"` so recipes evaluate
  against their own nixpkgs revision (single package universe, no drift).
- **Binaries**: GitHub Actions builds every output and uploads the
  self-built NARs to a private OCI registry (nixcache-oci layout). Free
  software ends up wherever the consumer's cache chain serves it; unfree
  repacks are cached privately (license-safe: no public redistribution).
- **Releasing a tool**: bump the pin (nvfetcher / manual `_sources` edit),
  push to main — the workflow builds, signs and publishes.

Recipes only reference upstream URLs and hashes; no proprietary blobs are
committed to this repository.

## Cache publication

Builds run in separate GitHub-hosted jobs. The iCloud account daemon and
PVE jobs each mint a short-lived GitHub App token scoped to their private
repository. Each job evaluates only its batch and builds the resulting
store derivations directly, so long compilations can continue after the
token expires. The two CUDA packages build on separate runners. The jobs
remove unused Android and .NET SDKs, free build-time dependencies before
export, and keep only one compressed NAR on disk at a time.

Build jobs upload signed NARs and hand off small receipts. The final job
updates the OCI index after every batch succeeds. The publish and prune
workflows share a concurrency group. An unreadable index, an invalid
signing key or a failed upload fails the run.

The scheduled GC reports what it could prune using the index and recorded
references. Use the manual workflow's `apply` option to publish a pruned
index after reviewing the report. It protects the latest release and the
closure of retained entries. A host pinned to an older release can still
need entries older than the retention window. Space is reclaimed by the
registry's own garbage collection after the relevant manifests and blobs
are unreferenced.

## Proxmox QEMU with Reims

`packages.x86_64-linux.pve-qemu-reims` builds Drone's PVE 11.1.3-4 port
on Reims QEMU 11.1.90. CI checks the Reims device, PVE command-line
options and machine metadata before publishing. NixOS consumers can
select the same package from Foundry's overlay.
