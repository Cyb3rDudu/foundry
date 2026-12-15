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
- **Releases** are built, signed and published by GitHub Actions on pushes
  to `main`.

Recipes only reference upstream URLs and hashes; no proprietary blobs are
committed to this repository.

## Add a package

1. Add the recipe under `pkgs/<name>/default.nix` and pin its upstream source.
2. Export it in `flake.nix` so it appears in `packages.x86_64-linux` and
   in `overlays.default` for consuming hosts. Most recipes go in `linuxPkgs`,
   which feeds both outputs.
3. If the recipe needs a private GitHub input, add the package and the required
   repository names to `privateRepositories` in `ci/packages.json`, using
   the form `"my-tool": ["my-private-repo"]`. The Foundry GitHub App needs
   read access to each listed repository.
4. Run `nix eval --raw .#packages.x86_64-linux.<name>.drvPath` to check the
   recipe. After pushing to `main`, check the plan in **Publish Binary Cache**.
   The plan lists each package that gets a build job.

Every package export is checked automatically. For a second name for an
existing package, add the alias to `aliases` in `ci/packages.json`. The
flake exposes both names and CI plans the target once.

## Cache publication

The plan compares the exact store paths of all package outputs with the
published Foundry index. A package gets its own GitHub-hosted build job when
an output path is missing. If all outputs are cached and the index needs
no release update, the run ends after planning. When several packages
share an uncached dependency, their jobs may each build it. The planner and
build jobs that use private sources get a short-lived GitHub App
token scoped to the repositories they need. Each job resolves its package
early and builds the resulting store derivation directly, so a long
compilation can continue after the token expires. The jobs remove unused
Android and .NET SDKs, free build-time dependencies before export, and keep
only one compressed NAR on disk at a time.

Build jobs upload signed NARs and hand off small receipts. The final job
adds every successfully staged package to the OCI index, including when
other package jobs fail. The run still reports the failure. The previous
complete release and the additional package outputs stay protected until
a complete run publishes the next release. The publish and prune workflows
share a concurrency group. An unreadable index, an invalid signing key or a
failed upload fails the affected job.

## Cache cleanup

The GC workflow runs daily at 03:17 UTC. It protects the latest complete
release, partial build outputs and the actual store closures reported by
Halo, Carrier and Drone. It keeps one extra day of uploads by default.
The private `nix-conf` branches `foundry-cache/<host>` carry the inventories.
Each report must be less than 24 hours old. If a host report is missing,
invalid or stale, the job leaves the cache untouched.

Grant the existing GitHub App read access to the private `nix-conf` repo.
Deploy the `foundry-cache-inventory` timer on each host and check that it can
push its private branch using the user's GitHub SSH key. The manual GC
workflow previews changes by default. Use `apply` to publish the pruned
index and `retention_days: 0` to keep only protected paths.

To remove superseded registry manifests as well, configure the
`VULTR_REGISTRY_ID` repository variable and a `VULTR_API_KEY` secret with
access to list and delete artifacts in the registry. The job only deletes
untagged Foundry index manifests in `nix-cache` and rechecks the active index
before deletion. Without these credentials the job can shrink the index,
and old manifests may still keep blobs in Vultr storage.

## Proxmox QEMU with Reims

`packages.x86_64-linux.pve-qemu-reims` builds Drone's PVE 11.1.3-4 port
on Reims QEMU 11.1.90. CI checks the Reims device, PVE command-line
options and machine metadata before publishing. NixOS consumers can
select the same package from Foundry's overlay.
