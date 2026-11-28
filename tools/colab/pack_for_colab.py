"""Pack ALL repository source & test bundle for Google Colab / Docker execution.

Produces a reproducible .tar.gz archive (excluding target/, .git/, oracle binaries)
and a SHA-256 manifest JSON for Google Drive sync without touching git push.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import tarfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

DEFAULT_INCLUDES = [
    "native/all-engine/Cargo.toml",
    "native/all-engine/Cargo.lock",
    "native/all-engine/src",
    "package",
    "tools",
    "docs",
    "ALL.ps1",
    "ALL_cli.ps1",
    "ALL_cli_host.ps1",
    "run.ps1",
]


def iter_files(base: Path, rel: str):
    target = base / rel
    if not target.exists():
        return
    if target.is_file():
        yield target
        return
    for dirpath, dirnames, filenames in os.walk(target):
        dirnames[:] = sorted(
            d for d in dirnames if d not in ("target", "__pycache__", ".git", ".vs")
        )
        for fn in sorted(filenames):
            if fn.endswith((".pyc", ".tmp", ".log")):
                continue
            yield Path(dirpath) / fn


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--name", default="all_colab_bundle")
    parser.add_argument(
        "--include-phpt-tests",
        action="store_true",
        help="Also bundle oracle/php-8.5.12-tests (~22,280 .phpt files)",
    )
    args = parser.parse_args()

    out_dir: Path = args.out_dir
    out_dir.mkdir(parents=True, exist_ok=True)
    tar_path = out_dir / f"{args.name}.tar.gz"
    manifest_path = out_dir / f"{args.name}.manifest.json"

    includes = list(DEFAULT_INCLUDES)
    if args.include_phpt_tests:
        includes.append("oracle/php-8.5.12-tests")

    files: list[Path] = []
    seen: set[Path] = set()
    for inc in includes:
        for fp in iter_files(ROOT, inc):
            if fp not in seen:
                seen.add(fp)
                files.append(fp)
    files.sort(key=lambda p: p.relative_to(ROOT).as_posix())

    entries = []
    with tarfile.open(tar_path, "w:gz") as tf:
        for fp in files:
            arcname = fp.relative_to(ROOT).as_posix()
            ti = tf.gettarinfo(str(fp), arcname=arcname)
            ti.uid = 0
            ti.gid = 0
            ti.uname = "root"
            ti.gname = "root"
            ti.mtime = 0
            with fp.open("rb") as f:
                tf.addfile(ti, f)
            entries.append({"path": arcname, "size": fp.stat().st_size, "sha256": sha256_file(fp)})

    manifest = {
        "schema_version": "1.0",
        "bundle_file": tar_path.name,
        "bundle_sha256": sha256_file(tar_path),
        "bundle_size": tar_path.stat().st_size,
        "file_count": len(entries),
        "includes_phpt_tests": bool(args.include_phpt_tests),
        "files": entries,
    }
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({
        "bundle": str(tar_path),
        "manifest": str(manifest_path),
        "file_count": len(entries),
        "bundle_size": manifest["bundle_size"],
        "bundle_sha256": manifest["bundle_sha256"],
    }, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
