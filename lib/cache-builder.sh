#!/usr/bin/env bash
# Shared build and publication helpers for the Foundry OCI cache.
set -euo pipefail

: "${NIXCACHE_REGISTRY:=sgp.vultrcr.com}"
: "${NIXCACHE_REPO:=catdev}"
: "${NIXCACHE_WORK_DIR:=$(mktemp -d)}"
registry_url="https://${NIXCACHE_REGISTRY}/v2/${NIXCACHE_REPO}/nix-cache"

info() { printf '>>> %s\n' "$*" >&2; }
err() { printf '!!! %s\n' "$*" >&2; }

# Get registry auth: basic auth against a standard OCI/Harbor registry
# (NIXCACHE_REGISTRY_CREDENTIAL is "user:pass").
oci_token=""
oci_get_token() {
    if [[ -n "$oci_token" ]]; then return; fi
    if [[ -z "${NIXCACHE_REGISTRY_CREDENTIAL:-}" ]]; then
        err "No NIXCACHE_REGISTRY_CREDENTIAL (user:pass) available for the registry"
        return 1
    fi
    oci_token="Basic $(printf '%s' "$NIXCACHE_REGISTRY_CREDENTIAL" | base64 -w0)"
}

# Push a blob to the OCI registry, returns the digest
# oci_push_blob <file>
oci_push_blob() {
    local file="$1"
    oci_get_token

    local digest
    digest="sha256:$(sha256sum "$file" | cut -d' ' -f1)"
    local size
    size=$(stat -c%s "$file")

    # Check if blob already exists
    local check_code
    check_code=$(curl -sSL --head --max-time 30 -o /dev/null -w '%{http_code}' \
        -H "Authorization: $oci_token" \
        "$registry_url/blobs/$digest")
    if [[ "$check_code" == "200" ]]; then
        echo "$digest"
        return 0
    fi

    # Initiate upload
    local upload_headers
    upload_headers=$(mktemp)
    curl -fsS -D "$upload_headers" -o /dev/null \
        -X POST \
        -H "Authorization: $oci_token" \
        "$registry_url/blobs/uploads/"

    local upload_url
    upload_url=$(awk 'tolower($1) == "location:" { sub(/\r$/, "", $2); print $2; exit }' "$upload_headers")
    rm -f "$upload_headers"

    if [[ -z "$upload_url" ]]; then
        err "Registry did not return a blob upload URL"
        return 1
    fi

    # Make URL absolute if relative
    if [[ "$upload_url" == /* ]]; then
        upload_url="https://${NIXCACHE_REGISTRY}${upload_url}"
    fi

    if [[ "$upload_url" != "https://${NIXCACHE_REGISTRY}/"* ]]; then
        err "Registry returned a cross-origin upload URL"
        return 1
    fi

    # Upload blob in single PUT
    local sep="?"
    [[ "$upload_url" == *"?"* ]] && sep="&"
    local put_code
    put_code=$(curl -sS -o /dev/null -w '%{http_code}' \
        -X PUT \
        -H "Authorization: $oci_token" \
        -H "Content-Type: application/octet-stream" \
        -H "Content-Length: $size" \
        --data-binary "@$file" \
        "${upload_url}${sep}digest=${digest}")

    if [[ "$put_code" != "201" ]]; then
        err "Blob upload failed with HTTP $put_code"
        return 1
    fi

    echo "$digest"
}

# start_self_substituter — start the proxy on the CI runner so that Nix can
# pull previously-cached paths from our own OCI cache instead of rebuilding.
# This avoids recompiling packages that haven't changed between runs.
start_self_substituter() {
    info "Starting self-substituter to reuse previously cached builds"

    # The proxy script is at proxy/main.py relative to the repo root
    local proxy_script
    proxy_script="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/proxy/main.py"
    if [[ ! -f "$proxy_script" ]]; then
        info "Proxy script not found at $proxy_script, skipping self-substitution"
        return 0
    fi

    # NIXCACHE_UPSTREAM="" — skip proxy's internal upstream fallback. Nix
    # already queries cache.nixos.org and the flake's other substituters
    # directly in parallel, so the proxy blocking on an upstream HTTP call
    # per miss just serializes what Nix would otherwise do concurrently.
    NIXCACHE_REGISTRY="$NIXCACHE_REGISTRY" \
    NIXCACHE_REPO="$NIXCACHE_REPO" \
    NIXCACHE_PORT=37515 \
    NIXCACHE_LISTEN=127.0.0.1 \
    NIXCACHE_UPSTREAM="" \
    NIXCACHE_INDEX_DIR="$NIXCACHE_WORK_DIR/proxy" \
    NIXCACHE_REGISTRY_CREDENTIAL="${NIXCACHE_REGISTRY_CREDENTIAL:-}" \
        python3 "$proxy_script" &
    SELF_PROXY_PID=$!

    # Wait for it to be ready
    local ready=false
    for _ in {1..15}; do
        if curl -fs --max-time 2 http://127.0.0.1:37515/nix-cache-info >/dev/null 2>&1; then
            ready=true
            break
        fi
        sleep 1
    done

    if [[ "$ready" == "true" ]]; then
        info "Self-substituter running (pid=$SELF_PROXY_PID)"
        local public_key
        public_key=$(<public-key.txt)
        export NIX_CONFIG="${NIX_CONFIG:-}
extra-substituters = http://127.0.0.1:37515
extra-trusted-substituters = http://127.0.0.1:37515
extra-trusted-public-keys = $public_key"
    else
        info "Self-substituter failed to start, continuing without it"
        kill "$SELF_PROXY_PID" 2>/dev/null || true
        SELF_PROXY_PID=""
    fi
}


# Only a missing tag is an empty cache. Errors reading an existing index
# must abort before either workflow can overwrite it.
read_cache_index() {
    local output="$1" code digest actual_digest
    oci_get_token || return
    code=$(curl -sS --retry 3 --max-time 90 -o "$NIXCACHE_WORK_DIR/manifest.json" -w '%{http_code}' \
        -H "Authorization: $oci_token" \
        -H 'Accept: application/vnd.oci.image.manifest.v1+json' \
        "$registry_url/manifests/cache-index") || return
    case "$code" in
        404) printf '{"version":1,"entries":{},"gc_roots":[]}\n' > "$output" ;;
        200)
            digest=$(jq -er '.layers[0].digest | select(test("^sha256:[0-9a-f]{64}$"))' \
                "$NIXCACHE_WORK_DIR/manifest.json") || return
            curl -fsSL --retry 3 --max-time 120 -H "Authorization: $oci_token" \
                "$registry_url/blobs/$digest" > "$output" || return
            actual_digest="sha256:$(sha256sum "$output" | cut -d' ' -f1)"
            if [[ "$actual_digest" != "$digest" ]]; then
                err "Cache index digest does not match its manifest"
                return 1
            fi
            jq -e '.version == 1 and (.entries | type == "object")' "$output" >/dev/null
            ;;
        *) err "Could not read cache-index (HTTP $code)"; return 1 ;;
    esac
}

publish_cache_index() {
    local index="$1" index_digest config_digest index_size config_size code
    oci_get_token
    index_digest=$(oci_push_blob "$index")
    index_size=$(stat -c%s "$index")
    printf '{}\n' > "$NIXCACHE_WORK_DIR/config.json"
    config_digest=$(oci_push_blob "$NIXCACHE_WORK_DIR/config.json")
    config_size=$(stat -c%s "$NIXCACHE_WORK_DIR/config.json")
    jq --arg cd "$config_digest" --argjson cs "$config_size" \
        --arg id "$index_digest" --argjson is "$index_size" '
        {schemaVersion:2, mediaType:"application/vnd.oci.image.manifest.v1+json",
         config:{mediaType:"application/vnd.oci.image.config.v1+json",digest:$cd,size:$cs},
         layers:([{mediaType:"application/vnd.nix.cache.index.v1+json",digest:$id,size:$is}]
           + ([.entries[] | {mediaType:"application/vnd.nix.cache.nar.v1+json+xz",
               digest:.nar_digest,size:.nar_size}] | unique_by(.digest)))}' \
        "$index" > "$NIXCACHE_WORK_DIR/new-manifest.json"
    code=$(curl -sS --retry 3 --max-time 120 -o /dev/null -w '%{http_code}' \
        -X PUT -H "Authorization: $oci_token" \
        -H 'Content-Type: application/vnd.oci.image.manifest.v1+json' \
        --data-binary "@$NIXCACHE_WORK_DIR/new-manifest.json" "$registry_url/manifests/cache-index")
    if [[ "$code" != 201 && "$code" != 200 ]]; then
        err "Cache index publication failed (HTTP $code)"
        return 1
    fi
}

build_batch() {
    local batch="$1" output="$2" signing_key="$3"
    local -a refs paths
    local store_path public_key
    case "$batch" in
        core-0|core-1|core-2|core-3|icloud|cuda|ik-cuda|pve|reims) ;;
        *) err "Unknown batch: $batch"; return 1 ;;
    esac
    public_key=$(nix key convert-secret-to-public < "$signing_key")
    if [[ "$public_key" != "$(<public-key.txt)" ]]; then
        err "Signing key does not match public-key.txt"
        return 1
    fi

    mkdir -p "$output"
    start_self_substituter
    trap 'if [[ -n "${SELF_PROXY_PID:-}" ]]; then kill "$SELF_PROXY_PID" 2>/dev/null || true; fi' EXIT

    # Evaluate just this batch while the app token is fresh. Building the
    # resulting derivations directly avoids a second flake lookup after expiry.
    nix eval --no-write-lock-file --json .#packages.x86_64-linux --apply "
        packages:
        let
          group = name:
            if name == \"llama-cpp\" then \"cuda\"
            else if name == \"ik-llama-cpp\" then \"ik-cuda\"
            else if name == \"pve-qemu-reims\" then \"pve\"
            else if builtins.match \"reims-.*\" name != null then \"reims\"
            else if builtins.elem name [ \"icloud-accountd\" \"icloud-accountd-ui\" \"darling\" ] then \"icloud\"
            else
              let bucket = builtins.substring 0 1 (builtins.hashString \"sha256\" name);
              in if builtins.match \"[0-3]\" bucket != null then \"core-0\"
                 else if builtins.match \"[4-7]\" bucket != null then \"core-1\"
                 else if builtins.match \"[89ab]\" bucket != null then \"core-2\"
                 else \"core-3\";
          names = builtins.filter
            (name: !(builtins.elem name [ \"default\" \"dist\" \"qemu\" ]) && group name == \"$batch\")
            (builtins.attrNames packages);
        in map (name: packages.\${name}.drvPath) names" > "$NIXCACHE_WORK_DIR/drvs.json"
    jq -r '.[] | . + "^*"' "$NIXCACHE_WORK_DIR/drvs.json" > "$NIXCACHE_WORK_DIR/refs"
    mapfile -t refs < "$NIXCACHE_WORK_DIR/refs"
    : > "$output/receipts.jsonl"
    : > "$output/roots"
    if (( ${#refs[@]} == 0 )); then
        return 0
    fi

    df -h /nix
    nix build --out-link "$NIXCACHE_WORK_DIR/result" --fallback --json "${refs[@]}" > "$NIXCACHE_WORK_DIR/build.json"
    jq -r '.[].outputs[]' "$NIXCACHE_WORK_DIR/build.json" | sort -u > "$output/roots"
    mapfile -t paths < "$output/roots"

    # The result links keep the runtime closures live during export.
    if [[ "${CI:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]; then
        df -h /nix
        nix store gc
    fi

    nix path-info --json --recursive "${paths[@]}" > "$NIXCACHE_WORK_DIR/closure.json"
    jq -r '
      (if type == "array" then . else (to_entries | map({path: .key} + .value)) end)
      | .[] | select(((.signatures // .sigs // []) | length) == 0) | .path' \
        < "$NIXCACHE_WORK_DIR/closure.json" > "$NIXCACHE_WORK_DIR/local-paths"
    mapfile -t paths < "$NIXCACHE_WORK_DIR/local-paths"
    if (( ${#paths[@]} == 0 )); then
        return 0
    fi

    nix store sign --key-file "$signing_key" "${paths[@]}"
    for store_path in "${paths[@]}"; do
        stage_store_path "$store_path" "${public_key%%:*}" >> "$output/receipts.jsonl"
    done
    df -h /nix
}

stage_store_path() {
    local store_path="$1" key_name="$2" hash archive size file_hash digest
    hash=${store_path##*/}
    hash=${hash%%-*}
    archive="$NIXCACHE_WORK_DIR/$hash.nar.xz"
    nix-store --dump "$store_path" | xz -1 > "$archive"
    digest=$(oci_push_blob "$archive")
    size=$(stat -c%s "$archive")
    file_hash=$(nix hash file --type sha256 --base32 "$archive")
    nix path-info --json "$store_path" |
        python3 lib/cache-index.py receipt "$store_path" "$key_name" "$size" "$file_hash" "$digest"
    rm -f -- "$archive"
}
