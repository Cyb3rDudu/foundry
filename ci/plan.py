"""Create a GitHub Actions matrix from the Flake's package names."""

import json
from pathlib import Path
import re
import sys


def plan(outputs, config):
    names = set(outputs)
    aliases = config["aliases"]
    packages = names - aliases.keys()
    private_repositories = config["privateRepositories"]

    if not packages:
        raise ValueError("No packages to build")
    for alias, target in aliases.items():
        if alias not in names or target not in packages:
            raise ValueError(f"Invalid flake alias {alias!r} -> {target!r}")
    if unknown := private_repositories.keys() - packages:
        raise ValueError(f"Private source configuration for unknown packages: {', '.join(sorted(unknown))}")

    jobs = []
    for package in sorted(packages):
        if not re.fullmatch(r"[A-Za-z0-9_+.-]+", package):
            raise ValueError(f"Unsupported package name for a GitHub Actions artifact: {package!r}")
        repositories = private_repositories.get(package, [])
        if not isinstance(repositories, list) or any(
            not isinstance(repo, str) or not re.fullmatch(r"[A-Za-z0-9_.-]+", repo)
            for repo in repositories
        ):
            raise ValueError(f"Expected a list of GitHub repository names for {package!r}")
        jobs.append({
            "package": package,
            "privateRepositories": ",".join(repositories),
        })
    return {"include": jobs}


if __name__ == "__main__":
    config = json.loads(Path(__file__).with_name("packages.json").read_text())
    print(json.dumps(plan(json.load(sys.stdin), config)))
