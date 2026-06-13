#!/usr/bin/env python3
"""PreToolUse guard for the ralph loop.

Hard guardrail: the loop may WRITE only INSIDE the project repo (anywhere under
`rename_me/`). Everything OUTSIDE the repo — the sibling reference repos
`../conky` and `../XRG`, the home dir, /tmp, the rest of the machine — stays
strictly READ-ONLY. The load-bearing safety property is "never escape the repo".

History: during the planning phase this was tightened to `ralph/state|logs`
only. It was widened to the whole repo for the BUILD phase so a loop can write
source under `Sources/` etc. — but it still must never write outside the repo.

This blocks:
  - Write/Edit/MultiEdit/NotebookEdit to any path outside the repo (incl. the
    sibling reference repos and anywhere else on the machine).
  - Bash mutators (rm, mv, cp, sed -i, git commit/add/push, mkdir, tee, ...).
  - Bash redirections (`>`, `>>`) whose target is outside the repo.

Blocking convention: print a reason to stderr and exit 2 (Claude Code treats a
PreToolUse exit code of 2 as "deny" and feeds stderr back to the model).
Anything unexpected -> exit 0 (fail open on parse errors so the loop isn't
bricked, but the write-path checks above are the load-bearing ones).

Paths are derived from this file's location, so the whole tree is relocatable and
contains no hardcoded machine/account identifiers.
"""

from __future__ import annotations

import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
RALPH_ROOT = os.path.dirname(HERE)  # .../ralph
REPO_ROOT = os.path.dirname(RALPH_ROOT)  # .../rename_me — the project repo
# Build phase: writes are allowed anywhere inside the repo, but NEVER outside it.
# (The sibling reference repos ../conky and ../XRG live outside REPO_ROOT and so
# remain read-only.)
WRITABLE = [REPO_ROOT]

MUTATORS = re.compile(
    r"\b(rm|mv|cp|dd|truncate|install|ln|chmod|chown|mkfifo|mkdir|touch|rsync|scp|curl|wget)\b"
    r"|\bsed\b[^|]*\s-i"
    r"|\bperl\b[^|]*\s-i"
    r"|\b(tee)\b"
    r"|\bgit\s+(?:(?:-[A-Za-z]\S*|--\S+|-C\s+\S+|-c\s+\S+)\s+)*"
    r"(?:commit|add|push|checkout|reset|rebase|restore|clean|rm|mv|stash|merge|pull|fetch|apply|cherry-pick)\b"
)
REDIRECT = re.compile(r">>?\s*([^\s;|&>]+)")


def under_writable(path: str, cwd: str) -> bool:
    ap = os.path.realpath(path if os.path.isabs(path) else os.path.join(cwd, path))
    return any(ap == w or ap.startswith(w + os.sep) for w in WRITABLE)


def deny(msg: str) -> None:
    sys.stderr.write("ralph guard: " + msg + "\n")
    sys.exit(2)


def main() -> int:
    try:
        data = json.load(sys.stdin)
    except Exception:
        return 0
    tool = data.get("tool_name", "")
    ti = data.get("tool_input", {}) or {}
    cwd = data.get("cwd") or RALPH_ROOT

    if tool in ("Write", "Edit", "MultiEdit", "NotebookEdit"):
        fp = ti.get("file_path") or ti.get("notebook_path") or ""
        if not fp or not under_writable(fp, cwd):
            deny(
                f"WRITE BLOCKED. The loop may only write INSIDE the project repo "
                f"({WRITABLE[0]}). Attempted path {fp!r} is outside it. The sibling "
                f"repos ../conky and ../XRG and everything outside the repo are read-only."
            )
        return 0

    if tool == "Bash":
        cmd = ti.get("command", "") or ""
        m = MUTATORS.search(cmd)
        if m:
            deny(
                f"BASH BLOCKED (mutating/network command): matched {m.group(0)!r}. "
                f"File writes go through the Write/Edit tools (confined to the repo); "
                f"mutating/network shell commands (rm/mv/git/mkdir/curl/...) remain blocked."
            )
        for r in REDIRECT.finditer(cmd):
            tgt = r.group(1)
            if not under_writable(tgt, cwd):
                deny(f"BASH BLOCKED: redirection target outside the repo: {tgt!r}")
        return 0

    return 0


if __name__ == "__main__":
    sys.exit(main())
