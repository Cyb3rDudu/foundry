import importlib.util
from datetime import datetime, timezone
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
    def test_latest_only_prune_keeps_deployed_paths_and_dependencies(self):
        index = {
            "current_roots": ["current"],
            "entries": {"current": entry(), "deployed": entry("dep-lib"),
                        "dep": entry(), "recent": {**entry(), "added": "2099-01-01T00:00:00Z"}},
        }
        self.assertTrue(cache.prune(index, 0, ["deployed"]))
        self.assertEqual(set(index["entries"]), {"current", "deployed", "dep"})

    def test_fleet_inventory_needs_a_fresh_snapshot_from_every_host(self):
        with TemporaryDirectory() as tmp:
            inventories = Path(tmp)
            now = datetime(2026, 12, 15, 12, tzinfo=timezone.utc)
            for host in ("halo", "carrier", "drone"):
                (inventories / f"{host}.json").write_text(json.dumps({
                    "version": 1, "host": host, "observed_at": "2026-12-15T09:00:00Z", "store_hashes": ["a" * 32],
                }))
            self.assertEqual(cache.deployed_roots(inventories, now), {"a" * 32})
            drone = inventories / "drone.json"
            drone.write_text(drone.read_text().replace("2026-12-15", "2026-12-13"))
            with self.assertRaisesRegex(ValueError, "stale inventory for drone"):
                cache.deployed_roots(inventories, now)
            drone.unlink()
            with self.assertRaisesRegex(ValueError, "Missing.*drone"):
                cache.deployed_roots(inventories, now)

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

    def test_partial_build_publishes_successes_and_protects_both_releases(self):
        with TemporaryDirectory() as tmp:
            artifacts = Path(tmp)
            successful = artifacts / "cache-qengine"
            successful.mkdir()
            (successful / "roots").write_text("/nix/store/new-qengine\n")
            (successful / "receipts.jsonl").write_text(json.dumps({"hash": "new", **entry("dep-lib")}) + "\n")
            index = {"entries": {"old": entry(), "dep": entry(), "stale": entry()},
                     "revision": "last-success", "current_roots": ["old"]}
            expected = ["cache-qengine", "cache-conversations"]
            self.assertTrue(cache.merge(index, artifacts, expected, "key", "partial", partial=True))
            self.assertEqual(index["revision"], "last-success")
            self.assertEqual(index["current_roots"], ["old"])
            self.assertEqual(index["partial_roots"], ["new"])

            index["entries"]["new"]["added"] = "2000-01-01T00:00:00Z"
            self.assertTrue(cache.prune(index, 30))
            self.assertEqual(set(index["entries"]), {"old", "new", "dep"})

            self.assertTrue(cache.merge(index, artifacts / "none", [], "key", "success", ["new"]))
            self.assertEqual(index["revision"], "success")
            self.assertEqual(index["current_roots"], ["new"])
            self.assertNotIn("partial_roots", index)

    def test_partial_run_without_successful_package_leaves_index_intact(self):
        with TemporaryDirectory() as tmp:
            index = {"entries": {}, "revision": "previous"}
            expected = ["cache-conversations"]
            self.assertFalse(cache.merge(index, Path(tmp), expected, "key", "partial", partial=True))
            self.assertEqual(index, {"entries": {}, "revision": "previous"})
            (Path(tmp) / "cache-unplanned").mkdir()
            with self.assertRaisesRegex(ValueError, "Unexpected"):
                cache.merge(index, Path(tmp), expected, "key", "partial", partial=True)

    def test_receipt_requires_the_foundry_signature(self):
        data = {"narHash": "sha256:test", "narSize": 1, "references": [], "signatures": ["other:test"]}
        with patch("sys.stdin", StringIO(json.dumps([data]))):
            with self.assertRaisesRegex(ValueError, "no Foundry signature"):
                cache.receipt("/nix/store/new-app", "foundry", 1, "test", "sha256:abc")


if __name__ == "__main__":
    unittest.main()
