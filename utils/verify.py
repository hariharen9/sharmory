#!/usr/bin/env python3
"""Verify Sharmory parity, registry integrity, test coverage, and build freshness.

Usage:
    python utils/verify.py
"""

from __future__ import annotations

import json
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC_DIR = ROOT / "src"
REGISTRY_PATH = SRC_DIR / "registry.json"

PS_INTERNAL_RE = re.compile(
    r"^(Test|Get|Show|Invoke|Start|Write|Install)-Sharmory"
)


def extract_unix_functions(text: str) -> set[str]:
    return set(re.findall(r"^([a-zA-Z][a-zA-Z0-9_-]*)\(\)\s*\{", text, re.M))


def extract_ps_functions(text: str) -> set[str]:
    funcs = set(re.findall(r"^function\s+([a-zA-Z][a-zA-Z0-9_-]*)\s*\{", text, re.M))
    return {f for f in funcs if not PS_INTERNAL_RE.match(f)}


def read_src_bundle(subdir: str, ext: str) -> str:
    parts = sorted((SRC_DIR / subdir).glob(f"*.{ext}"))
    return "".join(p.read_text(encoding="utf-8") for p in parts)


def check_unalias(built_path: pathlib.Path, expected_funcs: set[str]) -> list[str]:
    text = built_path.read_text(encoding="utf-8")
    m = re.search(r"unalias -- \\\r?\n(.*?)2>/dev/null", text, re.S)
    if not m:
        return [f"{built_path.name}: missing unalias -- block"]
    block = m.group(1).replace("\\\r\n", " ").replace("\\\n", " ")
    unaliased = {tok for tok in block.split() if tok}
    missing = sorted(expected_funcs - unaliased)
    if missing:
        return [f"{built_path.name}: missing from unalias: {', '.join(missing)}"]
    return []


def check_test_mentions(test_path: pathlib.Path, names: set[str]) -> list[str]:
    if not test_path.is_file():
        return [f"Missing test file: {test_path.name}"]
    text = test_path.read_text(encoding="utf-8")
    missing = []
    for name in sorted(names):
        if not re.search(rf"(?<![a-zA-Z0-9_-]){re.escape(name)}(?![a-zA-Z0-9_-])", text):
            missing.append(name)
    if missing:
        return [f"{test_path.name}: no test references for: {', '.join(missing)}"]
    return []


def main() -> int:
    errors: list[str] = []
    warnings: list[str] = []

    data = json.loads(REGISTRY_PATH.read_text(encoding="utf-8"))
    commands = data["commands"]
    reg_names_list = [c["name"] for c in commands]
    reg_names = set(reg_names_list)

    if len(reg_names_list) != len(reg_names):
        dups = sorted({n for n in reg_names_list if reg_names_list.count(n) > 1})
        errors.append(f"src/registry.json: duplicate command names: {', '.join(dups)}")

    zsh_funcs = extract_unix_functions(read_src_bundle("zsh", "zsh"))
    bash_funcs = extract_unix_functions(read_src_bundle("bash", "bash"))
    ps_funcs = extract_ps_functions(read_src_bundle("ps1", "ps1"))

    # 1. Three-way function parity
    for label, a, b in [
        ("zsh vs bash", zsh_funcs, bash_funcs),
        ("bash vs zsh", bash_funcs, zsh_funcs),
        ("zsh vs ps1", zsh_funcs, ps_funcs),
        ("ps1 vs zsh", ps_funcs, zsh_funcs),
    ]:
        diff = sorted(a - b)
        if diff:
            errors.append(f"Parity mismatch ({label}): {', '.join(diff)}")

    # 2. Registry parity
    missing_from_reg = sorted((zsh_funcs | bash_funcs | ps_funcs) - reg_names)
    if missing_from_reg:
        errors.append(
            f"Functions missing from src/registry.json: {', '.join(missing_from_reg)}"
        )

    orphan_reg = sorted(reg_names - (zsh_funcs & bash_funcs & ps_funcs))
    if orphan_reg:
        errors.append(
            f"Registry entries without all 3 implementations: {', '.join(orphan_reg)}"
        )

    # 3. Built file freshness via build.py --check
    res = subprocess.run(
        [sys.executable, str(ROOT / "utils" / "build.py"), "--check"],
        capture_output=True,
        text=True,
    )
    if res.returncode != 0:
        errors.append(res.stdout.strip() or res.stderr.strip() or "build.py --check failed")

    # 4. Unalias completeness in built Unix files
    errors.extend(check_unalias(ROOT / "functions.zsh", zsh_funcs))
    errors.extend(check_unalias(ROOT / "functions.bash", bash_funcs))

    # 5. Test coverage check (warn or error)
    for test_file in [
        "tests/test-sharmory.zsh",
        "tests/test-sharmory.bash",
        "tests/test-sharmory.ps1",
    ]:
        warnings.extend(check_test_mentions(ROOT / test_file, reg_names))

    if warnings:
        print("Warnings:")
        for w in warnings:
            print(f"  [warn] {w}")

    if errors:
        print("Verification FAILED:")
        for e in errors:
            print(f"  [err]  {e}")
        return 1

    print(
        f"OK: verified {len(reg_names)} commands across zsh/bash/ps1, registry, unalias, and build."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
