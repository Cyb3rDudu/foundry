"""Validate receipts and maintain Foundry's version-1 OCI cache index."""

import argparse
from datetime import datetime, timedelta, timezone
import json
from pathlib import Path
import re
import sys


def store_hash(path):
    return Path(path).name.split("-", 1)[0]


def timestamp():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def receipt(store_path, key, size, file_hash, digest):
    data = json.load(sys.stdin)
    info = data[0] if isinstance(data, list) else data[store_path]
    signatures = info.get("signatures", info.get("sigs", []))
    if not any(signature.startswith(f"{key}:") for signature in signatures):
        raise ValueError(f"{store_path} has no Foundry signature")
    path_hash = store_hash(store_path)
    references = " ".join(Path(ref).name for ref in info["references"])
    lines = [
        f"StorePath: {store_path}",
        f"URL: nar/{path_hash}.nar.xz",
        "Compression: xz",
        f"FileHash: sha256:{file_hash}",
        f"FileSize: {size}",
        f"NarHash: {info['narHash']}",
        f"NarSize: {info['narSize']}",
        f"References: {references}",
    ]
    if info.get("deriver"):
        lines.append(f"Deriver: {Path(info['deriver']).name}")
    lines.extend(f"Sig: {signature}" for signature in signatures)
    return {
        "hash": path_hash,
        "name": Path(store_path).name.partition("-")[2],
        "narinfo": "\n".join(lines) + "\n",
        "nar_digest": digest,
        "nar_size": size,
    }


def nar_hash(entry):
    for line in entry["narinfo"].splitlines():
        if line.startswith("NarHash: "):
            return line.removeprefix("NarHash: ")
    raise ValueError("Cache entry has no NarHash")


def merge(index, artifacts, expected_artifacts, public_key, revision, cached_roots=(), *, partial=False):
    receipts = sorted(artifacts.glob("cache-*"))
    artifact_names = {receipt.name for receipt in receipts}
    expected = set(expected_artifacts)
    if artifact_names - expected:
        raise ValueError("Unexpected package build receipts")
    if not partial and expected - artifact_names:
        raise ValueError("Incomplete package build receipts")
    if partial and not receipts:
        return False
    roots = set() if partial else set(cached_roots)
    entries = index["entries"]
    if roots - entries.keys():
        raise ValueError("Planned cache hits are missing from the current index")
    now = timestamp()
    for artifact in receipts:
        outputs = (artifact / "roots").read_text().splitlines()
        if not outputs:
            raise ValueError(f"No build output roots in {artifact.name}")
        roots.update(store_hash(path) for path in outputs)
        for line in (artifact / "receipts.jsonl").read_text().splitlines():
            item = json.loads(line)
            key = item.pop("hash")
            existing = entries.get(key)
            if existing and nar_hash(existing) != nar_hash(item):
                raise ValueError(f"Different NARs for store hash {key}")
            entries[key] = {**item, "added": now}
    if not roots:
        raise ValueError("No build output roots")
    index.update({
        "generated": now,
        "public_key": public_key.strip(),
        "gc_roots": sorted(set(index.get("gc_roots", [])) | roots),
    })
    if partial:
        protected = set(index.get("partial_roots", [])) | roots
        index["partial_roots"] = sorted(protected - set(index.get("current_roots", [])))
    else:
        index["revision"] = revision
        index["current_roots"] = sorted(roots)
        index.pop("partial_roots", None)
    return True


def deployed_roots(inventories, now):
    roots = set()
    for host in ("halo", "carrier", "drone"):
        try:
            inventory = json.loads((inventories / f"{host}.json").read_text())
            observed_at = datetime.fromisoformat(inventory["observed_at"])
            paths = inventory["store_hashes"]
            if (inventory.get("version") != 1 or inventory.get("host") != host
                    or not isinstance(paths, list) or not paths or not all(
                        isinstance(path, str) and re.fullmatch(r"[0-9a-z]{32}", path) for path in paths
                    )):
                raise ValueError
            if not now - timedelta(hours=24) <= observed_at <= now + timedelta(minutes=5):
                raise ValueError
        except (OSError, ValueError, KeyError, TypeError, AttributeError):
            raise ValueError(f"Missing, invalid or stale inventory for {host}") from None
        roots.update(paths)
    return roots


def prune(index, retention_days, protected_roots=()):
    if "current_roots" not in index:
        raise ValueError("Publish a complete build before pruning the legacy index")
    cutoff = datetime.now(timezone.utc) - timedelta(days=retention_days)
    entries = index["entries"]
    # Keep the latest complete release, partial results and recent entries.
    remaining = index["current_roots"] + index.get("partial_roots", []) + list(protected_roots)
    remaining.extend(
        key for key, entry in entries.items()
        if retention_days and (not entry.get("added") or datetime.fromisoformat(entry["added"]) >= cutoff)
    )
    live = set()
    while remaining:
        key = remaining.pop()
        if key in live or key not in entries:
            continue
        live.add(key)
        for line in entries[key]["narinfo"].splitlines():
            if line.startswith("References:"):
                remaining.extend(store_hash(ref) for ref in line.partition(":")[2].split())
    removed = set(entries) - live
    for key in sorted(removed):
        print(f"Prune: {key} {entries[key].get('name', '')}", file=sys.stderr)
        del entries[key]
    if removed:
        index["generated"] = timestamp()
        index["gc_roots"] = sorted(set(index.get("gc_roots", [])) - removed)
    print(f"{len(live)} retained, {len(removed)} eligible for pruning", file=sys.stderr)
    return bool(removed)


def main():
    parser = argparse.ArgumentParser()
    commands = parser.add_subparsers(dest="command", required=True)
    sign = commands.add_parser("receipt")
    for field in ("store_path", "key"):
        sign.add_argument(field)
    sign.add_argument("size", type=int)
    sign.add_argument("file_hash")
    sign.add_argument("digest")

    publish = commands.add_parser("merge")
    publish.add_argument("index", type=Path)
    publish.add_argument("artifacts", type=Path)
    publish.add_argument("revision")
    publish.add_argument("expected_artifacts", nargs="*")
    publish.add_argument("--cached-roots", type=Path)
    publish.add_argument("--partial", action="store_true")

    gc = commands.add_parser("prune")
    gc.add_argument("index", type=Path)
    gc.add_argument("days", type=int)
    gc.add_argument("--inventories", type=Path, required=True)

    args = parser.parse_args()
    if args.command == "receipt":
        print(json.dumps(receipt(args.store_path, args.key, args.size, args.file_hash, args.digest)))
        return

    index = json.loads(args.index.read_text())
    if args.command == "merge":
        cached_roots = json.loads(args.cached_roots.read_text()) if args.cached_roots else []
        if not merge(index, args.artifacts, args.expected_artifacts, Path("public-key.txt").read_text(),
                     args.revision, cached_roots, partial=args.partial):
            return
    else:
        if args.days < 0:
            parser.error("retention must be zero or more days")
        try:
            roots = deployed_roots(args.inventories, datetime.now(timezone.utc))
        except ValueError as exc:
            print(f"No safe cleanup plan: {exc}.", file=sys.stderr)
            return
        prune(index, args.days, roots)
    print(json.dumps(index, sort_keys=True))


if __name__ == "__main__":
    main()
