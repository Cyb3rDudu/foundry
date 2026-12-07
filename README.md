# foundry

<p align="center">
  <img src="assets/foundry-banner.png" alt="foundry — NixOS tool foundry" width="360">
</p>

nixos tool foundry: Nix package recipes + version pins, centrally managed.

- **Recipes** live here (`pkgs/<name>/`, pinned via nvfetcher in `_sources/`).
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
