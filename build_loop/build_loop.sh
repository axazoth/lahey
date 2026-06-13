#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
# Lahey BUILD loop — autonomous object-porting loop.
#
# Each iteration spawns a fresh `claude -p` that reads PROMPT.md + the work queue
# (../PROGRESS.jsonl), ports ONE conky object (or small group) into the native
# Swift engine, builds + tests it, and COMMITS LOCALLY (never pushes). Context
# resets each iteration; progress lives in PROGRESS.jsonl + git history.
#
# Guardrail: .claude/settings.json installs a PreToolUse hook (hooks/guard_build.py)
# that allows repo writes + swift build/test + local git commit, but BLOCKS push,
# network, sudo, recursive rm, and any write outside the repo.
#
# Usage:
#   ./build_loop.sh                 # MODEL=sonnet MAX_ITERS=8
#   MAX_ITERS=3 MODEL=opus ./build_loop.sh
#   touch state/STOP                # halt after the current iteration
#
# After a run: review `git -C .. log --oneline` and `../PROGRESS.md`, then push
# the commits you approve.  Watch: tail -f logs/build.log

set -uo pipefail

BL="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$BL" || exit 1
REPO="$(cd "$BL/.." && pwd)"
SRC_PARENT="$(cd "$REPO/.." && pwd)"
CONKY="$SRC_PARENT/conky"
XRG="$SRC_PARENT/XRG"

MODEL="${MODEL:-sonnet}"
MAX_ITERS="${MAX_ITERS:-8}"
SLEEP="${SLEEP:-5}"

mkdir -p state logs
LOG="logs/build.log"
STOP="state/STOP"
RUN_ID="$(date +%Y%m%dT%H%M%S)"
ts() { date '+%Y-%m-%dT%H:%M:%S%z'; }

ADD=(--add-dir "$REPO")
[ -d "$CONKY" ] && ADD+=(--add-dir "$CONKY") || echo "[$(ts)] WARN: $CONKY missing" | tee -a "$LOG"
[ -d "$XRG" ] && ADD+=(--add-dir "$XRG")

echo "=== build loop START $(ts)  run=$RUN_ID  model=$MODEL  max_iters=$MAX_ITERS ===" | tee -a "$LOG"

i=0
while [ "$i" -lt "$MAX_ITERS" ]; do
  if [ -f "$STOP" ]; then
    echo "[$(ts)] STOP present -> halting (iterations run: $i)." | tee -a "$LOG"
    break
  fi
  i=$((i + 1))
  iterlog="logs/iter-${RUN_ID}-$(printf '%02d' "$i").log"
  echo "[$(ts)] --- iteration $i / $MAX_ITERS  ($iterlog) ---" | tee -a "$LOG"

  if ! claude -p "$(cat PROMPT.md)" \
        --model "$MODEL" \
        --dangerously-skip-permissions \
        "${ADD[@]}" \
        > "$iterlog" 2>&1; then
    echo "[$(ts)] iteration $i: claude exited non-zero (see $iterlog)" | tee -a "$LOG"
  fi
  tail -n 6 "$iterlog" 2>/dev/null | sed 's/^/    /' | tee -a "$LOG" >/dev/null
  echo "[$(ts)] iteration $i done." | tee -a "$LOG"
  sleep "$SLEEP"
done

echo "=== build loop END $(ts)  iterations=$i ===" | tee -a "$LOG"
echo "Review:  git -C \"$REPO\" log --oneline   |   cat \"$REPO/PROGRESS.md\""
echo "Then push the commits you approve:  git -C \"$REPO\" push"
