"""Run every static Papyrus check in the repository (what CI runs on each push and pull request).

Runs papyrus_lint.py, then every check_*.py under Scripts/tests and Tools/*/tests, except the ones that need the
play PC (they build the plugin first or read Skyrim.esm): check_plugin.py and verify_ids.py.

Usage: python Scripts/tests/run_checks.py   (exit code 1 if any check fails)
"""
from __future__ import annotations

import glob
import os
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PC_ONLY = {"check_plugin.py", "verify_ids.py"}


def checks() -> list[str]:
    found = [os.path.join(ROOT, "Scripts", "tests", "papyrus_lint.py")]
    for pattern in ("Scripts/tests/check_*.py", "Tools/*/tests/check_*.py"):
        found += sorted(p for p in glob.glob(os.path.join(ROOT, pattern)) if os.path.basename(p) not in PC_ONLY)
    return found


def main() -> int:
    failed = []
    for path in checks():
        name = os.path.relpath(path, ROOT).replace(os.sep, "/")
        proc = subprocess.run([sys.executable, "-I", path], cwd=ROOT, capture_output=True, text=True)
        status = "ok  " if proc.returncode == 0 else "FAIL"
        print(f"{status} {name}")
        if proc.returncode != 0:
            failed.append(name)
            print("     " + (proc.stdout + proc.stderr).strip().replace("\n", "\n     "))
    print(f"\n{len(failed)} of {len(checks())} checks failed" if failed else f"\nall {len(checks())} checks passed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
