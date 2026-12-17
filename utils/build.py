#!/usr/bin/env python3
"""Build single-file Sharmory distributions from modular src/ files.

Usage:
    python utils/build.py           # Rebuild functions.{zsh,bash,ps1} and sync versions
    python utils/build.py --check   # Verify generated files match src/ (for CI)
"""

from __future__ import annotations

import argparse
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC_DIR = ROOT / "src"
REGISTRY_PATH = SRC_DIR / "registry.json"


def load_registry() -> tuple[str, list[dict[str, str]]]:
    data = json.loads(REGISTRY_PATH.read_text(encoding="utf-8"))
    return data["version"], data["commands"]


def format_unalias_block(names: list[str]) -> str:
    lines = ["unalias -- \\"]
    chunk_size = 10
    for i in range(0, len(names), chunk_size):
        lines.append("    " + " ".join(names[i : i + chunk_size]) + " \\")
    lines.append("    2>/dev/null; true")
    return "\n".join(lines)


def format_unix_registry(commands: list[dict[str, str]]) -> str:
    rows = ["_SHARMORY_REGISTRY=("]
    for cmd in commands:
        row = "^".join(
            [
                cmd["category"],
                cmd["name"],
                cmd["description"],
                cmd["usage"],
                cmd.get("deps", ""),
            ]
        )
        rows.append(f"    '{row}'")
    rows.append(")")
    return "\n".join(rows)


def _ps_quote(value: str) -> str:
    if '"' in value:
        return "'" + value.replace("'", "''") + "'"
    return '"' + value + '"'


def format_ps_registry(commands: list[dict[str, str]]) -> str:
    rows = ["function Get-SharmoryRegistry {", "    @("]
    for cmd in commands:
        cat = _ps_quote(cmd["category"])
        name = _ps_quote(cmd["name"])
        desc = _ps_quote(cmd["description"])
        usage = _ps_quote(cmd["usage"])
        deps = _ps_quote(cmd.get("deps", ""))
        rows.append(
            f"        [pscustomobject]@{{ Category = {cat}; Name = {name}; Description = {desc}; Usage = {usage}; Deps = {deps} }}"
        )
    rows.extend(["    )", "}"])
    return "\n".join(rows)


def build_target(
    target: str,
    ext: str,
    version: str,
    commands: list[dict[str, str]],
    is_ps: bool = False,
) -> str:
    part_dir = SRC_DIR / target
    parts = sorted(part_dir.glob(f"*.{ext}"))
    if not parts:
        raise RuntimeError(f"No .{ext} source files found in {part_dir}")

    assembled = "".join(p.read_text(encoding="utf-8-sig") for p in parts)
    assembled = assembled.replace("{{SHARMORY_VERSION}}", version)

    if not is_ps:
        func_names = []
        seen = set()
        for m in re.finditer(r"^([a-zA-Z][a-zA-Z0-9_-]*)\(\)\s*\{", assembled, re.M):
            name = m.group(1)
            if name not in seen:
                seen.add(name)
                func_names.append(name)
        assembled = assembled.replace(
            "{{SHARMORY_UNALIAS}}", format_unalias_block(func_names)
        )
        assembled = assembled.replace(
            "{{SHARMORY_REGISTRY}}", format_unix_registry(commands)
        )
    else:
        assembled = assembled.replace(
            "{{SHARMORY_REGISTRY}}", format_ps_registry(commands)
        )

    return assembled.replace("\r\n", "\n")


def format_functions_md(commands: list[dict[str, str]]) -> str:
    lines = [
        "# Sharmory — Function Reference",
        "",
        "All functions are available in Bash, Zsh, and PowerShell. Sorted alphabetically.",
        "",
        "---",
        "",
        "| Function | Description | Usage |",
        "|---|---|---|",
    ]
    for cmd in sorted(commands, key=lambda c: c["name"].lower()):
        name = cmd["name"]
        desc = cmd["description"].replace("|", "\\|")
        usage = cmd["usage"].replace("|", "\\|")
        lines.append(f"| `{name}` | {desc} | `{usage}` |")
    return "\n".join(lines) + "\n"


def sync_package_versions(version: str, check: bool) -> list[pathlib.Path]:
    changed: list[pathlib.Path] = []

    updates = [
        (
            ROOT / "package.json",
            lambda t: re.sub(
                r'("version"\s*:\s*")[^"]+(")', rf"\g<1>{version}\g<2>", t, count=1
            ),
        ),
        (
            ROOT / "pyproject.toml",
            lambda t: re.sub(
                r'(^version\s*=\s*")[^"]+(")',
                rf"\g<1>{version}\g<2>",
                t,
                count=1,
                flags=re.M,
            ),
        ),
        (
            ROOT / "packaging" / "python" / "sharmory_install" / "__init__.py",
            lambda t: re.sub(
                r'(__version__\s*=\s*")[^"]+(")', rf"\g<1>{version}\g<2>", t, count=1
            ),
        ),
    ]

    for path, transform in updates:
        if not path.is_file():
            continue
        current = path.read_text(encoding="utf-8")
        updated = transform(current)
        if current.replace("\r\n", "\n") != updated.replace("\r\n", "\n"):
            changed.append(path)
            if not check:
                path.write_text(updated, encoding="utf-8", newline="\n")

    return changed


def main() -> int:
    parser = argparse.ArgumentParser(description="Build Sharmory single-file outputs.")
    parser.add_argument(
        "--check",
        action="store_true",
        help="Verify generated files are up to date without writing.",
    )
    args = parser.parse_args()

    version, commands = load_registry()
    targets = [
        ("zsh", "zsh", ROOT / "functions.zsh", False),
        ("bash", "bash", ROOT / "functions.bash", False),
        ("ps1", "ps1", ROOT / "functions.ps1", True),
    ]

    stale: list[pathlib.Path] = []
    for target, ext, out_path, is_ps in targets:
        rendered = build_target(target, ext, version, commands, is_ps=is_ps)
        existing = (
            out_path.read_text(encoding="utf-8").replace("\r\n", "\n")
            if out_path.is_file()
            else ""
        )
        if existing != rendered:
            stale.append(out_path)
            if not args.check:
                out_path.write_text(rendered, encoding="utf-8", newline="\n")

    stale.extend(sync_package_versions(version, check=args.check))

    func_md_path = ROOT / "FUNCTIONS.md"
    func_md = format_functions_md(commands)
    existing_md = (
        func_md_path.read_text(encoding="utf-8").replace("\r\n", "\n")
        if func_md_path.is_file()
        else ""
    )
    if existing_md != func_md:
        stale.append(func_md_path)
        if not args.check:
            func_md_path.write_text(func_md, encoding="utf-8", newline="\n")

    if args.check:
        if stale:
            print("Build out of date for:")
            for p in stale:
                print(f"  - {p.relative_to(ROOT)}")
            print("Run: python utils/build.py")
            return 1
        print(f"OK: all generated files match src/ (v{version}, {len(commands)} commands).")
        return 0

    print(
        f"Built functions.zsh, functions.bash, functions.ps1 (v{version}, {len(commands)} commands)."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
