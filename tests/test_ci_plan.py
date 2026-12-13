import unittest

from ci.plan import plan


class PlanTest(unittest.TestCase):
    def test_public_exports_are_automatic_and_aliases_share_the_target(self):
        config = {"aliases": {"default": "public"}, "privateRepositories": {"private": ["source"]}}
        self.assertEqual(plan(["default", "public", "private"], config), {
            "include": [
                {"package": "private", "privateRepositories": "source"},
                {"package": "public", "privateRepositories": ""},
            ],
        })

    def test_stale_aliases_fail_planning(self):
        with self.assertRaisesRegex(ValueError, "Invalid flake alias"):
            plan(["default", "public"], {"aliases": {"default": "missing"}, "privateRepositories": {}})

    def test_private_source_for_unknown_package_fails_planning(self):
        with self.assertRaisesRegex(ValueError, "unknown packages"):
            plan(["public"], {"aliases": {}, "privateRepositories": {"missing": ["source"]}})
