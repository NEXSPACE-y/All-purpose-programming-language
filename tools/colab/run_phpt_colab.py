"""Build Linux all_runner and execute sharded PHPT verification on Colab / Linux."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import subprocess
import sys
from pathlib import Path


def run(cmd: list[str], cwd: Path) -> None:
    print("+", " ".join(cmd), flush=True)
    res = subprocess.run(cmd, cwd=cwd)
    if res.returncode != 0:
        raise SystemExit(res.returncode)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True, help="Extracted ALL repo root")
    parser.add_argument("--suite", required=True, help="Relative path under oracle/php-8.5.12-tests (e.g. Zend/tests/attributes or Zend/tests)")
    parser.add_argument("--shard", default=None, help="Optional <K>/<N> shard spec")
    parser.add_argument("--engine", default="hybrid", choices=("hybrid", "rust", "ps"))
    parser.add_argument("--filter", default=None)
    parser.add_argument("--workers", type=int, default=max(2, os.cpu_count() or 2))
    parser.add_argument("--timeout", type=int, default=180)
    parser.add_argument("--target-dir", type=Path, default=Path("/tmp/all-target"))
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()

    root: Path = args.root.resolve()
    manifest_toml = root / "native" / "all-engine" / "Cargo.toml"
    run(
        [
            "cargo",
            "build",
            "--release",
            "--manifest-path",
            str(manifest_toml),
            "--target-dir",
            str(args.target_dir),
            "--bin",
            "all_runner",
        ],
        cwd=root,
    )

    runner_bin = args.target_dir / "release" / "all_runner"
    suite_dir = root / "oracle" / "php-8.5.12-tests" / args.suite
    adapter = root / "package" / "ALL_PHP_v3_12_adapter.ps1"

    cmd = [
        str(runner_bin),
        "run-phpt",
        str(suite_dir),
        "--adapter",
        str(adapter),
        "--engine",
        args.engine,
        "--workers",
        str(args.workers),
        "--timeout",
        str(args.timeout),
        "--report",
        str(args.report),
    ]
    if args.shard:
        cmd.extend(["--shard", args.shard])
    if args.filter:
        cmd.extend(["--filter", args.filter])

    run(cmd, cwd=root)

    if args.report.is_file():
        digest = hashlib.sha256(args.report.read_bytes()).hexdigest()
        meta_path = args.report.with_suffix(args.report.suffix + ".sha256")
        meta_path.write_text(f"{digest}  {args.report.name}\n", encoding="utf-8")
        summary = json.loads(args.report.read_text(encoding="utf-8"))
        print(json.dumps({
            "report": str(args.report),
            "sha256": digest,
            "valid_cases": summary.get("valid_cases"),
            "pass": summary.get("pass"),
            "fail": summary.get("fail"),
            "skipif": summary.get("skipif"),
            "unsupported": summary.get("unsupported"),
            "pass_rate_runnable_pct": summary.get("pass_rate_runnable_pct"),
            "elapsed_sec": summary.get("elapsed_sec"),
        }, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
