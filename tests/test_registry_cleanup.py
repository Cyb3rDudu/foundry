import hashlib
import importlib.util
import json
from pathlib import Path
import unittest
from unittest.mock import patch


spec = importlib.util.spec_from_file_location(
    "registry_cleanup", Path(__file__).parents[1] / "lib/prune-registry-manifests.py"
)
cleanup = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cleanup)


class RegistryCleanupTest(unittest.TestCase):
    def test_only_superseded_untagged_foundry_index_is_deleted(self):
        media = "application/vnd.nix.cache.index.v1+json"
        manifests = [json.dumps({"layers": [{"mediaType": kind}], "fixture": i}).encode()
                     for i, kind in enumerate([media, media, media, "other"])]
        active, old, tagged, unrelated = ["sha256:" + hashlib.sha256(raw).hexdigest() for raw in manifests]
        manifest_by_digest = dict(zip([active, old, tagged, unrelated], manifests))
        artifacts = [{"digest": digest, "tags": [{"name": "keep"}] if digest == tagged else []}
                     for digest in manifest_by_digest]
        deleted = []

        def request(url, authorization, *, method="GET", accept="application/json"):
            if url.endswith("/registry/fixture"):
                return b'{"name":"catdev","urn":"registry.invalid/catdev"}'
            if "/artifacts?" in url:
                prefix = "https://api.vultr.com/v2/registry/fixture/repository/bml4LWNhY2hl/artifacts"
                if url == prefix + "?per_page=100":
                    return json.dumps({"artifacts": artifacts[:2],
                                       "meta": {"links": {"next": "page2"}}}).encode()
                self.assertEqual(url, prefix + "?per_page=100&cursor=page2")
                return json.dumps({"artifacts": artifacts[2:]}).encode()
            if "/manifests/" in url:
                ref = url.rsplit("/", 1)[-1]
                return manifest_by_digest[active if ref == "cache-index" else ref]
            self.assertIn("/repository/bml4LWNhY2hl/artifact/", url)
            if method == "DELETE":
                deleted.append(url.rsplit("/", 1)[-1])
                return b""
            return json.dumps({"digest": old, "tags": None}).encode()

        env = {"VULTR_REGISTRY_ID": "fixture", "VULTR_API_KEY": "fixture", "NIXCACHE_REPO": "catdev",
               "NIXCACHE_REGISTRY": "registry.invalid", "NIXCACHE_REGISTRY_CREDENTIAL": "fixture:fixture"}
        with patch.dict(cleanup.os.environ, env), patch.object(cleanup, "request", side_effect=request):
            cleanup.main()
        self.assertEqual(deleted, [old])
