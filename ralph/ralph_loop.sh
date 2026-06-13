#!/usr/bin/env bash
# Ralph Wiggum loop — autonomous, stateless-iteration PLANNING loop for the
# native-macOS Conky port.
#
# Each iteration spawns a fresh `claude -p` that reads its standing instructions
# (PROMPT.md) and its file-based memory (state/), advances ONE planning lead, and
# writes the result into state/ (PLAN.md / parity-matrix.md / decisions notes /
# backlog.md / journal.md), then exits. Context resets every iteration; all
# memory lives in state/. The loop halts when the agent creates state/STOP or
# MAX_ITERS is reached.
#
# Guardrail: .claude/settings.json installs a PreToolUse hook (hooks/guard_writes.py)
# that BLOCKS any write outside ralph/state|logs and any mutating/network shell
# command. The agent can READ the whole project plus ../conky and ../XRG, but can
# only WRITE its plan. PLANNING ONLY — it never edits code.
#
# Usage:
#   ./ralph_loop.sh                  # defaults: model=sonnet, MAX_ITERS=30
#   MAX_ITERS=10 MODEL=opus ./ralph_loop.sh
#   touch state/STOP                 # ask the loop to halt after the current iteration
#
# Watch:  tail -f logs/ralph.log

set -uo pipefail

RALPH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$RALPH" || exit 1

# Paths derived from the loop's own location — no hardcoded machine/account paths.
REPO_ROOT="$(cd "$RALPH/.." && pwd)"          # the project repo
SRC_PARENT="$(cd "$REPO_ROOT/.." && pwd)"     # holds sibling reference repos
CONKY_DIR="$SRC_PARENT/conky"                 # read-only reference: upstream Conky
XRG_DIR="$SRC_PARENT/XRG"                      # read-only reference: XRG

MODEL="${MODEL:-sonnet}"
MAX_ITERS="${MAX_ITERS:-30}"
SLEEP="${SLEEP:-5}"

mkdir -p state logs
LOG="logs/ralph.log"
STOP="state/STOP"
RUN_ID="$(date +%Y%m%dT%H%M%S)"   # unique per invocation so iter logs never clobber

ts() { date '+%Y-%m-%dT%H:%M:%S%z'; }

# Reference repos are optional but expected; warn if missing so the operator knows.
ADD_DIRS=(--add-dir "$REPO_ROOT")
[ -d "$CONKY_DIR" ] && ADD_DIRS+=(--add-dir "$CONKY_DIR") || echo "[$(ts)] WARN: $CONKY_DIR not found" | tee -a "$LOG"
[ -d "$XRG_DIR" ]   && ADD_DIRS+=(--add-dir "$XRG_DIR")   || echo "[$(ts)] WARN: $XRG_DIR not found" | tee -a "$LOG"

echo "=== ralph loop START $(ts)  run=$RUN_ID  model=$MODEL  max_iters=$MAX_ITERS ===" | tee -a "$LOG"

i=0
while [ "$i" -lt "$MAX_ITERS" ]; do
  if [ -f "$STOP" ]; then
    echo "[$(ts)] STOP file present -> halting (iterations run: $i)." | tee -a "$LOG"
    break
  fi
  i=$((i + 1))
  iterlog="logs/iter-${RUN_ID}-$(printf '%02d' "$i").log"
  echo "[$(ts)] --- iteration $i / $MAX_ITERS  ($iterlog) ---" | tee -a "$LOG"

  # Fresh, stateless agent each iteration. Reads the project + reference repos,
  # but the PreToolUse guard confines all writes to state/ + logs/.
  if ! claude -p "$(cat PROMPT.md)" \
        --model "$MODEL" \
        --dangerously-skip-permissions \
        "${ADD_DIRS[@]}" \
        > "$iterlog" 2>&1; then
    echo "[$(ts)] iteration $i: claude exited non-zero (see $iterlog)" | tee -a "$LOG"
  fi
  # surface the tail of this iteration into the rolling log
  tail -n 6 "$iterlog" 2>/dev/null | sed 's/^/    /' | tee -a "$LOG" >/dev/null
  echo "[$(ts)] iteration $i done." | tee -a "$LOG"
  sleep "$SLEEP"
done

echo "=== ralph loop END $(ts)  iterations=$i ===" | tee -a "$LOG"
echo "Deliverable: $RALPH/state/PLAN.md   journal: $RALPH/state/journal.md"
