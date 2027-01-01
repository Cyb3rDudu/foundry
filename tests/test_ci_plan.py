import unittest

from ci.plan import plan

PUBLIC = "/nix/store/" + "a" * 32 + "-public"
PRIVATE = "/nix/store/" + "b" * 32 + "-private"
DEBUG = "/nix/store/" + "c" * 32 + "-public-debug"


class PlanTest(unittest.TestCase):
    def test_public_exports_are_automatic_and_aliases_share_the_target(self):
        config = {"aliases": {"default": "public"}, "privateRepositories": {"private": ["source"]}}
        result = plan({"default": [PUBLIC], "public": [PUBLIC], "private": [PRIVATE]}, config,
                      {"entries": {}})
        self.assertEqual(result["matrix"], {
            "include": [
                {"package": "private", "privateRepositories": "source"},
                {"package": "public", "privateRepositories": ""},
            ],
        })

    def test_only_packages_with_every_output_cached_are_skipped(self):
        config = {"aliases": {}, "privateRepositories": {}}
        index = {"entries": {"a" * 32: {"narinfo": f"StorePath: {PUBLIC}\n"}}}
        result = plan({"public": [PUBLIC, DEBUG]}, config, index)
        self.assertEqual([job["package"] for job in result["matrix"]["include"]], ["public"])
        self.assertTrue(result["publish"])

    def test_covered_dependency_runs_with_its_consumer(self):
        config = {"aliases": {}, "coveredBy": {"public": "private"}, "privateRepositories": {}}
        outputs = {"public": [PUBLIC], "private": [PRIVATE]}
        index = {"entries": {"b" * 32: {"narinfo": f"StorePath: {PRIVATE}\n"}}}
        result = plan(outputs, config, index)
        self.assertEqual(result["matrix"], {"include": [{
            "package": "private", "privateRepositories": "", "coveredPaths": [PUBLIC],
        }]})
        self.assertEqual(result["cached_roots"], [])
        index["entries"]["a" * 32] = {"narinfo": f"StorePath: {PUBLIC}\n"}
        self.assertEqual(plan(outputs, config, index)["matrix"], {"include": []})
        del index["entries"]["b" * 32]
        self.assertEqual(plan(outputs, config, index)["cached_roots"], ["a" * 32])

    def test_all_cached_outputs_trigger_only_a_changed_root_publication(self):
        config = {"aliases": {}, "privateRepositories": {}}
        index = {"entries": {"a" * 32: {"narinfo": f"StorePath: {PUBLIC}\n"}}}
        result = plan({"public": [PUBLIC]}, config, index)
        self.assertEqual(result["matrix"], {"include": []})
        self.assertEqual(result["cached_roots"], ["a" * 32])
        self.assertTrue(result["publish"])
        index["current_roots"] = result["cached_roots"]
        self.assertFalse(plan({"public": [PUBLIC]}, config, index)["publish"])
        index["partial_roots"] = ["b" * 32]
        self.assertTrue(plan({"public": [PUBLIC]}, config, index)["publish"])

    def test_stale_aliases_fail_planning(self):
        with self.assertRaisesRegex(ValueError, "Invalid flake alias"):
            plan({"default": [PUBLIC], "public": [PUBLIC]},
                 {"aliases": {"default": "missing"}, "privateRepositories": {}}, {"entries": {}})

    def test_private_source_for_unknown_package_fails_planning(self):
        with self.assertRaisesRegex(ValueError, "unknown packages"):
            plan({"public": [PUBLIC]}, {"aliases": {}, "privateRepositories": {"missing": ["source"]}},
                 {"entries": {}})
