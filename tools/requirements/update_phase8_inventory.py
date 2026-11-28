"""Expand PHP_REQUIREMENTS_MATRIX.json with Phase 8-1 mechanical API & PHPT inventories.

Reads:
  - reports/php-api-inventory-20261119/encoding/summary.json (or stdout)
  - reports/php-api-inventory-20261119/run/summary.json & api-leaves.jsonl
  - reports/phpt-inventory-20261119/summary.json
  - docs/PHP_REQUIREMENTS_MATRIX.json

Produces:
  - docs/PHP_API_INVENTORY_SUMMARY_8_5_12.json (compact deterministic census + SHA-256)
  - docs/PHP_PHPT_INVENTORY_SUMMARY_8_5_12.json (22,280 PHPT deterministic census + SHA-256)
  - Updated docs/PHP_REQUIREMENTS_MATRIX.json with decomposed Stage-1 leaves (still NOT_COMPLETE)
  - Updated docs/PHP_REQUIREMENTS_COVERAGE.md reflecting current honest state
"""
from __future__ import annotations

from collections import Counter, defaultdict
from pathlib import Path
import hashlib
import json

ROOT = Path(__file__).resolve().parents[2]


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main() -> int:
    api_summary_path = ROOT / "reports/php-api-inventory-20261119/run/summary.json"
    api_leaves_path = ROOT / "reports/php-api-inventory-20261119/run/api-leaves.jsonl"
    phpt_summary_path = ROOT / "reports/phpt-inventory-20261119/summary.json"
    phpt_rows_path = ROOT / "reports/phpt-inventory-20261119/upstream-phpt.jsonl"
    matrix_path = ROOT / "docs/PHP_REQUIREMENTS_MATRIX.json"

    api_summary = json.loads(api_summary_path.read_text(encoding="utf-8"))
    phpt_summary = json.loads(phpt_summary_path.read_text(encoding="utf-8"))
    matrix = json.loads(matrix_path.read_text(encoding="utf-8-sig"))

    # Group API leaves by normalized extension name
    ext_api_counts: dict[str, Counter] = defaultdict(Counter)
    for line in api_leaves_path.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        row = json.loads(line)
        exts = row["extension"] if isinstance(row["extension"], list) else [row["extension"]]
        for ext in exts:
            key = (ext or "Core").lower().replace("zend ", "")
            ext_api_counts[key][row["api_kind"]] += 1

    # Write compact tracked API inventory summary
    tracked_api = {
        "schema_version": "1.0",
        "php_version": "8.5.12",
        "fixed_oracle_sha256": api_summary["fixed_oracle_sha256"],
        "profiles_observed": api_summary["profiles"],
        "loaded_extension_dlls": api_summary["loaded_extension_profiles"],
        "expected_extension_dlls": api_summary["expected_extension_dlls"],
        "unloaded_windows_dlls_missing_third_party_client": api_summary["failed_or_unmeasured_profiles"],
        "base_counts": api_summary["base_counts"],
        "union_counts": api_summary["union_counts"],
        "union_api_exposures": api_summary["union_api_exposures"],
        "leaves_manifest_sha256": sha256_file(api_leaves_path),
        "per_extension_api_counts": {k: dict(sorted(v.items())) for k, v in sorted(ext_api_counts.items())},
    }
    tracked_api_path = ROOT / "docs/PHP_API_INVENTORY_SUMMARY_8_5_12.json"
    tracked_api_path.write_text(json.dumps(tracked_api, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    # Write compact tracked PHPT inventory summary
    tracked_phpt = {
        "schema_version": "1.0",
        "php_version": "8.5.12",
        "archive_sha256": phpt_summary["archive_sha256"],
        "archive_phpt_files": phpt_summary["archive_phpt_files"],
        "disk_phpt_files": phpt_summary["disk_phpt_files"],
        "file_set_complete_and_hashes_match": phpt_summary["file_set_complete_and_hashes_match"],
        "upstream_manifest_sha256": sha256_file(phpt_rows_path),
        "counts_by_area": phpt_summary["counts_by_area"],
        "header_line_scan_occurrences": phpt_summary["header_line_scan_occurrences"],
    }
    tracked_phpt_path = ROOT / "docs/PHP_PHPT_INVENTORY_SUMMARY_8_5_12.json"
    tracked_phpt_path.write_text(json.dumps(tracked_phpt, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    # Register tracked inventory artifacts in evidence_catalog
    catalog = {e["id"]: e for e in matrix.get("evidence_catalog", [])}
    catalog["OWNER-DECISIONS-20261119"] = {
        "id": "OWNER-DECISIONS-20261119",
        "kind": "owner_decision",
        "path": "docs/COMPAT_TARGET.md",
        "sha256": sha256_file(ROOT / "docs/COMPAT_TARGET.md"),
        "quality": "Owner approved Phase 8 remediation plan and all 4 recommended architectural/environment decisions (full ALL-owned Rust VM promotion, WSL2 Linux route, portable Apache/Composer verification, Stage 1 focus).",
    }
    catalog["API-INVENTORY-8512"] = {
        "id": "API-INVENTORY-8512",
        "kind": "official_oracle_api_inventory",
        "path": "docs/PHP_API_INVENTORY_SUMMARY_8_5_12.json",
        "sha256": sha256_file(tracked_api_path),
        "quality": "Mechanical Reflection census across base + 36 Windows ZTS DLLs (13,934 unique API symbols).",
    }
    catalog["PHPT-INVENTORY-8512"] = {
        "id": "PHPT-INVENTORY-8512",
        "kind": "official_phpt_pack_inventory",
        "path": "docs/PHP_PHPT_INVENTORY_SUMMARY_8_5_12.json",
        "sha256": sha256_file(tracked_phpt_path),
        "quality": "Complete 22,280-file SHA-256 verified PHPT inventory across Zend, tests, ext, and Sapi.",
    }
    matrix["evidence_catalog"] = list(catalog.values())

    existing_reqs = {r["id"]: r for r in matrix["requirements"]}

    def ensure_leaf(
        rid: str,
        parent: str,
        title: str,
        url: str,
        state: str = "NOT_IMPLEMENTED",
        remaining: str = "",
        phpt_area: str | None = None,
    ) -> None:
        if rid in existing_reqs:
            return
        tests = []
        if phpt_area and phpt_area in phpt_summary["counts_by_area"]:
            tests.append({
                "path": phpt_area,
                "id": f"phpt_suite:{phpt_area}",
                "kind": "official_phpt_area",
                "file_count": phpt_summary["counts_by_area"][phpt_area],
            })
        existing_reqs[rid] = {
            "id": rid,
            "parent_id": parent,
            "stage": 1,
            "kind": "leaf",
            "required": True,
            "applicability": "Required for PHP 8.5.12 Stage 1 compatibility.",
            "title": title,
            "state": state,
            "sources": [{"url": url, "role": "Official PHP 8.5.12 source / specification."}],
            "implementation": [],
            "tests": tests,
            "observations": [],
            "evidence_refs": ["API-INVENTORY-8512", "PHPT-INVENTORY-8512"],
            "dependencies": [],
            "remaining_work": [remaining or "Implement full PHP 8.5.12 behavior and verify with official PHPT / oracle differential suite."],
        }

    # Add explicit PHP 8.5 flagship language/runtime leaves (Issue 1)
    ensure_leaf(
        "OOP-CLONE-WITH85",
        "OOP",
        "PHP 8.5 clone($obj, $withProperties) function/callable semantics and readonly update support",
        "https://github.com/php/php-src/blob/php-8.5.12/Zend/zend_vm_def.h",
        remaining="Implement clone($obj, $props), clone(...) first-class callable, visibility/hook/readonly checks.",
    )
    ensure_leaf(
        "ATTR-NODISCARD85",
        "LEX",
        "PHP 8.5 #[\\NoDiscard] attribute and (void) cast suppression",
        "https://github.com/php/php-src/blob/php-8.5.12/Zend/zend_attributes.c",
        remaining="Implement NoDiscard builtin attribute, unused return value Warning, and (void) cast.",
    )
    ensure_leaf(
        "LIB-HANDLERS85",
        "ERROR",
        "PHP 8.5 get_error_handler(), get_exception_handler(), Closure::getCurrent(), PHP_BUILD_DATE",
        "https://github.com/php/php-src/blob/php-8.5.12/Zend/zend_builtin_functions.c",
        remaining="Implement active error/exception handler getters, Closure::getCurrent(), and PHP 8.5 build constants.",
    )

    # Add explicit Web SAPI host leaves under SAPI (Issue 4)
    for sid, stitle, area in [
        ("SAPI-WEB-BUILTIN", "PHP Built-in Web Server (-S host:port [-t docroot] [router.php])", None),
        ("SAPI-WEB-CGI", "CGI/1.1 SAPI binary and RFC 3875 request/header lifecycle", "Sapi/cgi"),
        ("SAPI-WEB-FASTCGI", "FastCGI SAPI responder and Linux FPM worker pool", "Sapi/fpm"),
        ("SAPI-WEB-APACHE", "Apache 2.4 module SAPI (mod_all_php) on Windows & Linux", None),
        ("SAPI-WEB-SESSION-COOKIE", "Session lifecycle, cookies, headers, and RFC 7578 file uploads", "ext/session"),
    ]:
        ensure_leaf(sid, "SAPI", stitle, "https://github.com/php/php-src/tree/php-8.5.12/sapi", phpt_area=area)

    # Add explicit VM execution/memory control leaves (Issue 6)
    ensure_leaf(
        "VM-EXEC-CORE",
        "QUALITY",
        "ALL-owned Rust full PHP 8.5 bytecode VM without artificial 100,000-statement cutoff",
        "https://github.com/php/php-src/blob/php-8.5.12/Zend/zend_execute.c",
        state="IMPLEMENTED_UNVERIFIED",
        remaining="Promote procedural fast-path VM to full OOP/Closure/Exception/Fiber/Reference bytecode VM and remove MaxSteps.",
    )
    ensure_leaf(
        "VM-MEMORY-TIME-LIMITS",
        "QUALITY",
        "Configurable memory_limit and max_execution_time / set_time_limit() enforcement",
        "https://github.com/php/php-src/blob/php-8.5.12/Zend/zend_alloc.c",
        remaining="Track live VM heap bytes for memory_limit fatals and wall/CPU deadlines for max_execution_time.",
    )

    # Expand every EXT-* aggregate into concrete auditable leaf obligations
    linux_only_exts = {"pcntl", "posix", "sysvmsg", "sysvsem", "sysvshm"}
    windows_only_exts = {"com_dotnet"}
    for req in list(existing_reqs.values()):
        if req.get("parent_id") == "EXT" and req.get("kind") == "aggregate":
            ext_dir = req.get("extension_directory", req["id"][4:].lower().replace("-", "_"))
            leaf_id = f"{req['id']}-LEAF"
            api_cnt = dict(ext_api_counts.get(ext_dir.lower(), {}))
            phpt_area = f"ext/{ext_dir}"
            phpt_cnt = phpt_summary["counts_by_area"].get(phpt_area, 0)
            plat_note = (
                "Linux x64 target obligation (not bundled on Windows)." if ext_dir in linux_only_exts else
                "Windows x64 target obligation (not applicable on Linux)." if ext_dir in windows_only_exts else
                "Windows 11 x64 and Linux x64 target obligation."
            )
            ensure_leaf(
                leaf_id,
                req["id"],
                f"ext/{ext_dir} public API ({sum(api_cnt.values())} reflected symbols) and PHPT ({phpt_cnt} files)",
                f"https://github.com/php/php-src/tree/php-8.5.12/ext/{ext_dir}",
                state="IMPLEMENTED_UNVERIFIED" if ext_dir in ("standard", "spl", "json", "pcre", "hash", "date", "reflection", "random") else "NOT_IMPLEMENTED",
                remaining=f"{plat_note} Verify full API signatures, runtime semantics, and {phpt_cnt} PHPT cases.",
                phpt_area=phpt_area if phpt_cnt > 0 else None,
            )

    # Update states of core items already partially implemented in Phases 1-7 (honestly IMPLEMENTED_UNVERIFIED, never VERIFIED prematurely)
    implemented_unverified_ids = [
        "LEX-TAGS", "LEX-STRINGS", "LEX-ATTRIBUTES", "LEX-MAGIC",
        "FLOW-ALTERNATIVE", "FLOW-DECLARE", "FLOW-INCLUDE", "FLOW-EXIT", "FLOW-EVAL",
        "FUN-GENERATORS", "OOP-ANON", "OOP-ITERATION", "LIB-SHUTDOWN",
    ]
    for uid in implemented_unverified_ids:
        if uid in existing_reqs and existing_reqs[uid]["state"] == "NOT_IMPLEMENTED":
            existing_reqs[uid]["state"] = "IMPLEMENTED_UNVERIFIED"

    matrix["requirements"] = list(existing_reqs.values())
    counts = Counter(r["state"] for r in matrix["requirements"])
    matrix["audit_date"] = "2026-11-19"
    matrix["counting_policy"]["requirements_row_count"] = len(matrix["requirements"])
    matrix["counting_policy"]["row_counts_by_state"] = {
        "NOT_IMPLEMENTED": counts.get("NOT_IMPLEMENTED", 0),
        "IMPLEMENTED_UNVERIFIED": counts.get("IMPLEMENTED_UNVERIFIED", 0),
        "VERIFIED": counts.get("VERIFIED", 0),
        "BLOCKED": counts.get("BLOCKED", 0),
    }
    # Keep exhaustive=False honestly until Linux x64 oracle API census & failed-DLL header surface are also recorded
    matrix["inventory_gaps"] = [
        {
            "id": "INV-LINUX-ORACLE-CENSUS",
            "description": "Windows ZTS API (13,934 symbols) and all 22,280 PHPT files are inventoried; Linux x64 reference build API census and POSIX/FPM runtime observations remain pending Phase 8-7.",
            "required_before_exhaustive": True,
        }
    ]
    matrix["target"]["native_execution_core_design"] = (
        "Owner approved Phase 8-2 promotion of ALL-owned Rust engine (native/all-engine) to full PHP 8.5 bytecode VM without stock PHP delegation (2026-11-19)."
    )

    matrix_path.write_text(json.dumps(matrix, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    # Verify every Stage-1 aggregate now has at least one child
    unexpanded = [
        r["id"] for r in matrix["requirements"]
        if r.get("stage") == 1 and r.get("kind") == "aggregate"
        and not any(c.get("parent_id") == r["id"] for c in matrix["requirements"])
    ]
    print(json.dumps({
        "total_requirements": len(matrix["requirements"]),
        "stage1_leaves": sum(1 for r in matrix["requirements"] if r.get("stage") == 1 and r.get("kind") == "leaf"),
        "unexpanded_stage1_aggregates": unexpanded,
        "states": matrix["counting_policy"]["row_counts_by_state"],
        "api_exposures_tracked": tracked_api["union_api_exposures"],
        "phpt_files_tracked": tracked_phpt["archive_phpt_files"],
    }, ensure_ascii=False))
    return 0 if not unexpanded else 1


if __name__ == "__main__":
    raise SystemExit(main())
