# Working in Foundry

Foundry publishes Nix packages for consuming flakes such as `../nix-conf`.
Keep package recipes and pins here. Put host configuration in the consuming
repository.

## Add or update a package

1. Put the recipe in `pkgs/<name>/default.nix`. Follow the repository's existing
   source-pin conventions in `_sources/`, `flake.lock`, or the recipe itself.
   Update only the inputs needed for the change.
2. Export the recipe from `flake.nix`. Add shared packages to `linuxPkgs` so
   they appear under both `packages.x86_64-linux` and `overlays.default`.
   Preserve existing public package names unless the task calls for a rename.
3. Export each independently built package under its own name. The plan job
   resolves all declared outputs and creates `Build <name>` only when at
   least one exact store path is missing from the Foundry cache index.
   Use `ci/packages.json` to declare aliases under `aliases` and required
   private GitHub repositories under `privateRepositories`. Each alias maps
   directly to an existing package. For a public recipe, the flake export is
   the only CI registration needed.
4. Check the selected derivation and test the planner before pushing.

   ```sh
   package=my-tool
   nix eval --no-write-lock-file --raw ".#packages.x86_64-linux.$package.drvPath"
   python3 -B -m unittest discover -s tests
   nix flake check --no-build --no-write-lock-file
   ```

5. Use the `Publish Binary Cache` run for the pushed revision to verify the
   package outputs before updating a consumer pin. For cache misses, confirm
   the package job and final index publication. For cache hits, the planner
   found the outputs in the published index. The publisher can index a
   successful package from a failed run. Only a complete run advances the
   index revision and replaces the release roots.
