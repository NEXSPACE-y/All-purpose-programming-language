"""Merge sharded all_runner JSON reports with completeness & duplicate checks."""
from __future__ import annotations

import argparse
import hashlib
import json
from collections import Counter
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reports", nargs="+", type=Path, help="Input sharded JSON report paths")
    parser.add_argument("--output", type=Path, required=True, help="Merged JSON report path")
    parser.add_argument("--expect-total-shards", type=int, default=None)
    args = parser.parse_args()

    loaded = []
    seen_shards: set[str] = set()
    shard_totals: set[int] = set()

    for rp in args.reports:
        data = json.loads(rp.read_text(encoding="utf-8"))
        shard = str(data.get("shard", "all"))
        if shard != "all":
            if "/" not in shard:
                raise SystemExit(f"Invalid shard label in {rp}: {shard}")
            k_str, n_str = shard.split("/", 1)
            k, n = int(k_str), int(n_str)
            shard_totals.add(n)
            if shard in seen_shards:
                raise SystemExit(f"Duplicate shard {shard} in {rp}")
            seen_shards.add(shard)
            if k < 1 or k > n:
                raise SystemExit(f"Out of range shard {shard} in {rp}")
        loaded.append((rp, data))

    if len(shard_totals) > 1:
        raise SystemExit(f"Mismatched shard denominators across inputs: {sorted(shard_totals)}")
    if shard_totals:
        denom = next(iter(shard_totals))
        expected = args.expect_total_shards or denom
        if denom != expected:
            raise SystemExit(f"Expected {expected} shards, got denominator {denom}")
        missing = [f"{i}/{denom}" for i in range(1, denom + 1) if f"{i}/{denom}" not in seen_shards]
        if missing:
            raise SystemExit(f"Missing shards: {missing}")

    total_files = sum(int(d.get("total_files", 0)) for _, d in loaded)
    valid_cases = sum(int(d.get("valid_cases", 0)) for _, d in loaded)
    invalid_skipped = sum(int(d.get("invalid_skipped", 0)) for _, d in loaded)
    pass_count = sum(int(d.get("pass", 0)) for _, d in loaded)
    fail_count = sum(int(d.get("fail", 0)) for _, d in loaded)
    skipif_count = sum(int(d.get("skipif", 0)) for _, d in loaded)
    unsupported_count = sum(int(d.get("unsupported", 0)) for _, d in loaded)
    max_elapsed = max((float(d.get("elapsed_sec", 0.0)) for _, d in loaded), default=0.0)
    sum_elapsed = sum(float(d.get("elapsed_sec", 0.0)) for _, d in loaded)

    reason_counter: Counter[str] = Counter()
    failed_files: list[str] = []
    unsupported_files: list[dict] = []
    sample_failures: list[dict] = []
    input_digests = []

    for rp, d in loaded:
        input_digests.append({
            "path": rp.name,
            "shard": d.get("shard", "all"),
            "sha256": hashlib.sha256(rp.read_bytes()).hexdigest(),
        })
        for r in d.get("top_unsupported_reasons", []):
            reason_counter[r["reason"]] += int(r["count"])
        failed_files.extend(d.get("failed_files", []))
        unsupported_files.extend(d.get("unsupported_files", []))
        for sf in d.get("sample_failures", []):
            if len(sample_failures) < 100:
                sample_failures.append(sf)

    runnable = pass_count + fail_count + unsupported_count
    rate = round((pass_count * 100.0 / runnable), 2) if runnable > 0 else 0.0

    merged = {
        "phpt_dir": loaded[0][1].get("phpt_dir"),
        "engine": loaded[0][1].get("engine", "hybrid"),
        "merged_shards": len(loaded),
        "total_files": total_files,
        "valid_cases": valid_cases,
        "invalid_skipped": invalid_skipped,
        "pass": pass_count,
        "fail": fail_count,
        "skipif": skipif_count,
        "unsupported": unsupported_count,
        "pass_rate_runnable_pct": rate,
        "max_shard_elapsed_sec": round(max_elapsed, 4),
        "sum_shard_elapsed_sec": round(sum_elapsed, 4),
        "top_unsupported_reasons": [
            {"count": cnt, "reason": reason}
            for reason, cnt in reason_counter.most_common(30)
        ],
        "sample_failures": sample_failures,
        "failed_files": sorted(failed_files),
        "unsupported_files": unsupported_files,
        "input_reports": input_digests,
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(merged, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({
        "merged": str(args.output),
        "valid_cases": valid_cases,
        "pass": pass_count,
        "fail": fail_count,
        "skipif": skipif_count,
        "unsupported": unsupported_count,
        "pass_rate_runnable_pct": rate,
    }, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
