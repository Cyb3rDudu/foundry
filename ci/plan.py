"""Plan builds for package outputs absent from the Foundry cache index."""

import json
from pathlib import Path
import re
import sys


def plan(outputs, config, index):
    names = set(outputs)
    aliases = config["aliases"]
    packages = names - aliases.keys()
    covered_by = config.get("coveredBy", {})
    private_repositories = config["privateRepositories"]

    if not packages:
        raise ValueError("No packages to build")
    for alias, target in aliases.items():
        if alias not in names or target not in packages:
            raise ValueError(f"Invalid flake alias {alias!r} -> {target!r}")
    for covered, target in covered_by.items():
        if covered not in packages or target not in packages or covered == target:
            raise ValueError(f"Invalid covered package {covered!r} -> {target!r}")
    if unknown := private_repositories.keys() - packages:
        raise ValueError(f"Private source configuration for unknown packages: {', '.join(sorted(unknown))}")

    jobs = []
    cached_roots = set()
    entries = index["entries"]
    for package in sorted(packages - covered_by.keys()):
        if not re.fullmatch(r"[A-Za-z0-9_+.-]+", package):
            raise ValueError(f"Unsupported package name for a GitHub Actions artifact: {package!r}")
        repositories = private_repositories.get(package, [])
        if not isinstance(repositories, list) or any(
            not isinstance(repo, str) or not re.fullmatch(r"[A-Za-z0-9_.-]+", repo)
            for repo in repositories
        ):
            raise ValueError(f"Expected a list of GitHub repository names for {package!r}")
        covered = [name for name, target in covered_by.items() if target == package]
        paths = [path for name in [package, *covered] for path in outputs[name]]
        if not paths or any(not re.fullmatch(r"/nix/store/[0-9a-z]{32}-.+", path) for path in paths):
            raise ValueError(f"Expected Nix output paths for {package!r}")
        hashes = {path: Path(path).name.split("-", 1)[0] for path in paths}
        for name in covered:
            for path in outputs[name]:
                key = hashes[path]
                if f"StorePath: {path}" in entries.get(key, {}).get("narinfo", "").splitlines():
                    cached_roots.add(key)
        if all(f"StorePath: {path}" in entries.get(h, {}).get("narinfo", "").splitlines()
               for path, h in hashes.items()):
            cached_roots.update(hashes.values())
            continue
        job = {
            "package": package,
            "privateRepositories": ",".join(repositories),
        }
        if covered:
            job["coveredPaths"] = [path for name in covered for path in outputs[name]]
        jobs.append(job)
    return {
        "matrix": {"include": jobs},
        "cached_roots": sorted(cached_roots),
        "publish": bool(jobs or index.get("partial_roots")) or cached_roots != set(index.get("current_roots", [])),
    }


if __name__ == "__main__":
    config = json.loads(Path(__file__).with_name("packages.json").read_text())
    index = json.loads(Path(sys.argv[1]).read_text())
    print(json.dumps(plan(json.load(sys.stdin), config, index)))
