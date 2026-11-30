{
  lib,
  pkgs,
}:

# ChatGPT desktop (Codex app), always current: the base package is nixpkgs'
# chatgpt, but the source is swapped for the one nvfetcher tracks from
# OpenAI's apt repository (nvfetcher.toml: script reads the repo metadata,
# the deb URL scheme is stable). This decouples the app from the repo-wide
# pinned nixpkgs, whose chatgpt usually lags behind OpenAI's release
# cadence (unfree binary — nixpkgs updates it manually).
# The swap works because nixpkgs' package.nix reads version and src from
# finalAttrs.passthru.sources.<system> (finalAttrs convention), which this
# overrideAttrs replaces. Raw url/hash come from generated.json (committed
# and pure).
let
  info = (lib.importJSON ../../_sources/generated.json).chatgpt;
in
# codex = null: keep the BUNDLED app-server binary instead of nixpkgs'
# codex package. The app speaks a versioned JSON-RPC protocol with its
# app-server and pauses at startup ("organisation settings could not be
# loaded", phase=policy-read reason=protocol) when the substituted codex
# is older than the app expects — which happens whenever our chatgpt runs
# newer than the repo-wide pinned nixpkgs' codex. Bundled = always in sync.
(pkgs.chatgpt.override { codex = null; }).overrideAttrs (old: {
  passthru = (old.passthru or { }) // {
    sources = {
      x86_64-linux = {
        inherit (info) version;
        src = {
          inherit (info.src) url;
          hash = info.src.sha256;
        };
      };
    };
  };
})
