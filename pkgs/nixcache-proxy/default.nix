# nixcache-proxy — self-substituter proxy: exposes a private OCI registry
# (basic auth) as a plain HTTP nix binary cache. foundry CI pushes built
# NARs to the registry; this proxy translates /nix-cache-info, .narinfo
# and /nar requests into registry pulls and index lookups, so nix can
# substitute from it like any HTTP cache.
#
# Pure Python stdlib (urllib, http.server) — no dependencies, builds in
# seconds. That also defuses the chicken-and-egg problem: the proxy NAR
# itself lives in the cache it serves, but when the proxy is down nix
# rebuilds this package locally in no time and the cache comes back up.
#
# src is the foundry checkout itself (self.outPath), passed explicitly by
# the flake overlay / packages output — the script lives at proxy/main.py
# and is versioned with the recipes it serves.
{ lib
, stdenv
, python3
, makeWrapper
, src
}:

stdenv.mkDerivation {
  pname = "nixcache-proxy";
  version = "1.0.0";

  inherit src;

  dontConfigure = true;
  dontBuild = true;

  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall
    install -Dm644 proxy/main.py $out/libexec/nixcache-proxy/main.py
    makeWrapper ${python3.interpreter} $out/bin/nixcache-proxy \
      --add-flags "$out/libexec/nixcache-proxy/main.py"
    runHook postInstall
  '';

  meta = {
    description = "Serve an OCI registry as a nix binary cache substituter";
    longDescription = ''
      Small stdlib-only HTTP proxy implementing the nix substituter
      protocol against an OCI registry holding NARs (as pushed by the
      foundry CI publish-cache workflow). Configure via NIXCACHE_REGISTRY,
      NIXCACHE_REPO, NIXCACHE_LISTEN, NIXCACHE_PORT and
      NIXCACHE_REGISTRY_CREDENTIAL environment variables.
    '';
    mainProgram = "nixcache-proxy";
    platforms = lib.platforms.linux;
    license = lib.licenses.mit;
  };
}
