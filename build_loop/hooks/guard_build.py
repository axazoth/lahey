#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
"""PreToolUse guard for the Lahey BUILD loop.

More permissive than the planning guard — the build loop must write source,
build, test, and commit — but still safe:

  - Write/Edit: only INSIDE the repo (never ../conky, ../XRG, home, /tmp, …).
  - Bash: blocks escape / destruction / network / push / sudo. Denied:
      * network tools (curl/wget/nc/ssh/scp/sftp/telnet/rsync),
      * sudo,
      * git push / reset --hard / clean / remote (commit locally only — the
        operator reviews and pushes),
      * recursive rm,
      * any rm/mv/cp/ln/dd/tee/chmod/chown whose absolute target is outside the
        repo, and redirections (`>`/`>>`) whose target is outside the repo.
    Everything else (swift build/test, git add/commit, in-repo file ops) is fine.

Paths derive from this file's location, so there are no hardcoded machine paths.
Deny convention: stderr message + exit 2 (Claude Code treats that as "deny").
"""

from __future__ import annotations

import json
import os
import re
import shlex
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BUILD_LOOP = os.path.dirname(HERE)  # .../build_loop
REPO_ROOT = os.path.dirname(BUILD_LOOP)  # .../rename_me  (the project repo)

NETWORK = re.compile(r"\b(curl|wget|nc|ncat|netcat|ssh|scp|sftp|telnet|rsync)\b")
SUDO = re.compile(r"\bsudo\b")
GIT_BAD = re.compile(r"\bgit\b[^|&;]*\b(push|clean|remote)\b|\bgit\b[^|&;]*reset\s+--hard")
RM_RECURSIVE = re.compile(r"\brm\b[^|&;]*\s-\w*[rR]")
REDIRECT = re.compile(r">>?\s*([^\s;|&>]+)")
FILE_MUTATORS = {"rm", "mv", "cp", "ln", "dd", "tee", "chmod", "chown", "truncate", "install"}


def under_repo(path: str, cwd: str) -> bool:
    ap = os.path.realpath(path if os.path.isabs(path) else os.path.join(cwd, path))
    return ap == REPO_ROOT or ap.startswith(REPO_ROOT + os.sep)


def deny(msg: str) -> None:
    sys.stderr.write("build guard: " + msg + "\n")
    sys.exit(2)


def main() -> int:
    try:
        data = json.load(sys.stdin)
    except Exception:
        return 0
    tool = data.get("tool_name", "")
    ti = data.get("tool_input", {}) or {}
    cwd = data.get("cwd") or BUILD_LOOP

    if tool in ("Write", "Edit", "MultiEdit", "NotebookEdit"):
        fp = ti.get("file_path") or ti.get("notebook_path") or ""
        if not fp or not under_repo(fp, cwd):
            deny(
                f"WRITE BLOCKED. The build loop may only write INSIDE the repo "
                f"({REPO_ROOT}). Attempted {fp!r} is outside it."
            )
        return 0

    if tool == "Bash":
        cmd = ti.get("command", "") or ""
        if NETWORK.search(cmd):
            deny("network commands are not allowed in the build loop.")
        if SUDO.search(cmd):
            deny("sudo is not allowed.")
        if GIT_BAD.search(cmd):
            deny(
                "git push/reset --hard/clean/remote are not allowed — commit "
                "locally only; the operator reviews and pushes."
            )
        if RM_RECURSIVE.search(cmd):
            deny("recursive rm is not allowed.")
        for m in REDIRECT.finditer(cmd):
            if not under_repo(m.group(1), cwd):
                deny(f"redirection target outside the repo: {m.group(1)!r}")
        try:
            tokens = shlex.split(cmd)
        except Exception:
            tokens = cmd.split()
        if tokens and os.path.basename(tokens[0]) in FILE_MUTATORS:
            for tok in tokens[1:]:
                if tok.startswith("/") and not under_repo(tok, cwd):
                    deny(f"{tokens[0]} target outside the repo: {tok!r}")
        return 0

    return 0


if __name__ == "__main__":
    sys.exit(main())
