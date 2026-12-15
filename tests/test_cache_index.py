import importlib.util
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
from io import StringIO

spec = importlib.util.spec_from_file_location("cache_index", Path(__file__).parents[1] / "lib/cache-index.py")
cache = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cache)


def entry(*references, nar_hash="sha256:test"):
    return {
        "narinfo": f"NarHash: {nar_hash}\nReferences: {' '.join(references)}\n",
        "nar_digest": "sha256:abc",
        "nar_size": 12,
        "added": "2000-01-01T00:00:00Z",
    }


class CacheIndexTest(unittest.TestCase):
    def test_prune_keeps_old_dependencies_of_current_and_recent_paths(self):
        recent = {**entry("old2-lib"), "added": "2099-01-01T00:00:00Z"}
        index = {
            "current_roots": ["app"],
            "entries": {
                "app": entry("old1-lib"),
                "old1": entry("transitive-lib"),
                "old2": entry(),
                "transitive": entry(),
                "recent": recent,
                "stale": entry(),
            },
        }
        self.assertTrue(cache.prune(index, 30))
        self.assertEqual(set(index["entries"]), {"app", "old1", "old2", "transitive", "recent"})

    def test_merge_requires_all_package_artifacts_and_preserves_old_entries(self):
        with TemporaryDirectory() as tmp:
            artifacts = Path(tmp)
            artifact = artifacts / "cache-test"
            artifact.mkdir()
            (artifact / "roots").write_text("/nix/store/new-app\n")
            (artifact / "receipts.jsonl").write_text(json.dumps({"hash": "new", **entry()}) + "\n")
            index = {"entries": {"old": entry()}}
            with self.assertRaisesRegex(ValueError, "Incomplete"):
                cache.merge(index, artifacts, ["cache-test", "cache-missing"], "key", "revision")
            cache.merge(index, artifacts, ["cache-test"], "key", "revision", ["old"])
            self.assertEqual(set(index["entries"]), {"old", "new"})
            self.assertEqual(index["current_roots"], ["new", "old"])

    def test_merge_can_publish_cached_roots_without_builds(self):
        with TemporaryDirectory() as tmp:
            index = {"entries": {"cached": entry()}, "current_roots": ["old"]}
            with self.assertRaisesRegex(ValueError, "cache hits are missing"):
                cache.merge(index, Path(tmp), [], "key", "revision", ["missing"])
            cache.merge(index, Path(tmp), [], "key", "revision", ["cached"])
            self.assertEqual(index["current_roots"], ["cached"])

    def test_receipt_requires_the_foundry_signature(self):
        data = {"narHash": "sha256:test", "narSize": 1, "references": [], "signatures": ["other:test"]}
        with patch("sys.stdin", StringIO(json.dumps([data]))):
            with self.assertRaisesRegex(ValueError, "no Foundry signature"):
                cache.receipt("/nix/store/new-app", "foundry", 1, "test", "sha256:abc")


if __name__ == "__main__":
    unittest.main()
