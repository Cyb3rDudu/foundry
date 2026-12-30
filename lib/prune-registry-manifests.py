"""Remove untagged Foundry index manifests through the Vultr API."""

import base64
import hashlib
import json
import os
import re
from urllib.error import HTTPError
from urllib.parse import quote, urlencode
from urllib.request import Request, urlopen


def request(url, authorization, *, method="GET", accept="application/json"):
    query = Request(url, method=method, headers={"Accept": accept})
    query.add_unredirected_header("Authorization", authorization)
    with urlopen(query, timeout=30) as response:
        return response.read()


def obsolete_manifest(artifact, current_digest):
    digest = artifact["digest"]
    return (digest != current_digest and re.fullmatch(r"sha256:[0-9a-f]{64}", digest) is not None
            and "tags" in artifact and artifact["tags"] in (None, []))


def main():
    registry_id = quote(os.environ["VULTR_REGISTRY_ID"], safe="")
    project = os.environ["NIXCACHE_REPO"]
    account = f"https://api.vultr.com/v2/registry/{registry_id}"
    # Vultr's repository API uses the base64-encoded image name returned
    # by its repository listing, while the OCI endpoint uses the plain name.
    repository_image = quote(base64.b64encode(b"nix-cache").decode("ascii"), safe="")
    repository = f"{account}/repository/{repository_image}"
    artifacts_url = f"{repository}/artifacts"
    api_auth = "Bearer " + os.environ["VULTR_API_KEY"]
    host = os.environ["NIXCACHE_REGISTRY"]
    manifests = f"https://{host}/v2/{project}/nix-cache/manifests"
    credential = os.environ["NIXCACHE_REGISTRY_CREDENTIAL"].encode()
    oci_auth = "Basic " + base64.b64encode(credential).decode("ascii")

    def manifest(ref):
        return request(f"{manifests}/{ref}", oci_auth, accept="application/vnd.oci.image.manifest.v1+json")

    registry = json.loads(request(account, api_auth))
    if registry["name"] != project or registry["urn"].removeprefix("https://").rstrip("/") != f"{host}/{project}":
        raise ValueError("Vultr registry identity does not match the Foundry destination")
    current = manifest("cache-index")
    current_digest = "sha256:" + hashlib.sha256(current).hexdigest()
    artifacts = []
    cursor = None
    while True:
        params = {"per_page": 100}
        if cursor:
            params["cursor"] = cursor
        params = urlencode(params)
        page = json.loads(request(f"{artifacts_url}?{params}", api_auth))
        artifacts.extend(page["artifacts"])
        next_cursor = (page.get("meta") or {}).get("links", {}).get("next")
        if not next_cursor:
            break
        if next_cursor == cursor:
            raise ValueError("Vultr artifact pagination did not advance")
        cursor = next_cursor

    removed = 0
    for artifact in artifacts:
        if not obsolete_manifest(artifact, current_digest):
            continue
        digest = artifact["digest"]
        try:
            raw = manifest(digest)
        except HTTPError as exc:
            if exc.code == 404:
                continue
            raise
        layers = json.loads(raw).get("layers", [])
        if not layers or layers[0].get("mediaType") != "application/vnd.nix.cache.index.v1+json":
            continue
        if "sha256:" + hashlib.sha256(raw).hexdigest() != digest or manifest("cache-index") != current:
            raise ValueError("Registry manifest changed during cleanup")
        artifact_url = f"{repository}/artifact/{digest}"
        if obsolete_manifest(json.loads(request(artifact_url, api_auth)), current_digest):
            request(artifact_url, api_auth, method="DELETE")
            removed += 1
    print(f"Deleted {removed} untagged Foundry index manifests.")


if __name__ == "__main__":
    main()
