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
   reads the flake exports and generates one `Build <name>` job per package.
   Use `ci/packages.json` to declare aliases under `aliases` and required
   private GitHub repositories under `privateRepositories`. Each alias maps
   directly to an existing package. For a public recipe, the flake export is
   the only CI registration needed.
4. Check the selected derivation and generated matrix before pushing.

   ```sh
   package=my-tool
   nix eval --no-write-lock-file --raw ".#packages.x86_64-linux.$package.drvPath"
   nix eval --no-write-lock-file --json .#packages.x86_64-linux --apply builtins.attrNames \
     | python3 ci/plan.py
   nix flake check --no-build --no-write-lock-file
   ```

5. Use the `Publish Binary Cache` run for the pushed revision to verify the
   package job and the final index publication before updating a consumer pin.
   A green package job confirms its build and staging. The final job makes the
   outputs available to cache clients.
