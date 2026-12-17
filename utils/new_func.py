#!/usr/bin/env python3
"""Scaffold a new Sharmory command across src/zsh, src/bash, src/ps1, and src/registry.json.

Usage:
    python utils/new_func.py <category> <name> "<description>" "<usage>" [deps]

Example:
    python utils/new_func.py net mycheck "Check something" "mycheck <host>" curl
"""

from __future__ import annotations

import argparse
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
REGISTRY_PATH = ROOT / "src" / "registry.json"

CATEGORY_FILE = {
    "files": "01-files",
    "git": "02-git",
    "docker": "03-docker-k8s",
    "k8s": "03-docker-k8s",
    "go": "04-go",
    "node": "05-node",
    "python": "06-python",
    "net": "07-net",
    "security": "08-security",
    "system": "09-system",
    "prod": "10-prod",
    "jenkins": "11-jenkins",
    "gitlab": "11-jenkins",
    "aws": "12a-aws",
    "terraform": "12b-terraform",
    "meta": "12-management",
    "ai": "12-management",
    "ruby": "03-docker-k8s",
    "java": "03-docker-k8s",
    "db": "03-docker-k8s",
    "dev": "03-docker-k8s",
    "react": "03-docker-k8s",
    "cron": "03-docker-k8s",
    "api": "03-docker-k8s",
    "env": "03-docker-k8s",
}


def append_stub(path: pathlib.Path, stub: str) -> None:
    text = path.read_text(encoding="utf-8")
    if not text.endswith("\n"):
        text += "\n"
    path.write_text(text + "\n" + stub, encoding="utf-8", newline="\n")


def main() -> int:
    parser = argparse.ArgumentParser(description="Scaffold a new Sharmory command.")
    parser.add_argument("category", choices=sorted(CATEGORY_FILE))
    parser.add_argument("name", help="Command name (e.g. mycheck)")
    parser.add_argument("description", help="One-line description")
    parser.add_argument("usage", help="Usage string (e.g. 'mycheck <arg>')")
    parser.add_argument("deps", nargs="?", default="", help="Optional comma-separated deps")
    args = parser.parse_args()

    data = json.loads(REGISTRY_PATH.read_text(encoding="utf-8"))
    if any(c["name"] == args.name for c in data["commands"]):
        print(f"Error: '{args.name}' already exists in src/registry.json", file=sys.stderr)
        return 1

    data["commands"].append(
        {
            "category": args.category,
            "name": args.name,
            "description": args.description,
            "usage": args.usage,
            "deps": args.deps,
        }
    )
    REGISTRY_PATH.write_text(
        json.dumps(data, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
        newline="\n",
    )

    mod = CATEGORY_FILE[args.category]
    unix_stub = (
        f"# {args.description}\n"
        f"# Usage: {args.usage}\n"
        f"{args.name}() {{\n"
        f"    echo \"TODO: implement {args.name}\"\n"
        f"}}\n"
    )
    ps_stub = (
        f"# {args.description}\n"
        f"# Usage: {args.usage}\n"
        f"function {args.name} {{\n"
        f"    Write-Host \"TODO: implement {args.name}\"\n"
        f"}}\n"
    )

    append_stub(ROOT / "src" / "zsh" / f"{mod}.zsh", unix_stub)
    append_stub(ROOT / "src" / "bash" / f"{mod}.bash", unix_stub)
    append_stub(ROOT / "src" / "ps1" / f"{mod}.ps1", ps_stub)

    print(f"Scaffolded '{args.name}' in:")
    print(f"  - src/registry.json")
    print(f"  - src/zsh/{mod}.zsh")
    print(f"  - src/bash/{mod}.bash")
    print(f"  - src/ps1/{mod}.ps1")
    print("Next: implement the logic, add tests in tests/, then run:")
    print("  python utils/build.py && python utils/verify.py")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
