# ralph/ — autonomous loop for the native macOS Conky port

> **Phase note:** The planning phase is **complete** (`LOOP COMPLETE` in
> `state/journal.md`; the plan was promoted into `docs/`). For the build phase the
> write-guard (`hooks/guard_writes.py`) was **widened from `ralph/state|logs` to
> the whole repo** — the loop may now write source anywhere under `rename_me/`,
> but still **never outside the repo** (`../conky`, `../XRG`, and the rest of the
> machine stay read-only). The "planning only / state-only" wording below
> describes the original planning configuration.

A "Ralph Wiggum" loop: a stateless `while` loop that repeatedly spawns a fresh
`claude -p`, which reads its standing instructions (`PROMPT.md`) and its
file-based memory (`state/`), advances **one** planning lead, writes the result,
and exits. Context resets every iteration; all progress lives in `state/`.

**What it produces:** the implementation plan for porting Conky to a native macOS
app — a Conky→native **parity matrix** (`state/parity-matrix.md`), recommendations
for the open **ADRs** (`state/decisions.md`), and a structured plan
(`state/PLAN.md`). It is **planning only** — it never writes code or runs a build.

## Guardrails (enforced, not just asked)

- **Writes confined to `ralph/state/` and `ralph/logs/`** — both inside this repo.
  A PreToolUse hook (`hooks/guard_writes.py`, wired via `.claude/settings.json`)
  blocks any Write/Edit outside that area (including the project's own `Sources/`
  and `docs/`, the sibling repos `../conky` and `../XRG`, and anywhere else on the
  machine), blocks mutating/network Bash (`rm/mv/cp/sed -i/git commit/push/mkdir/
  tee/curl/...`), and blocks redirections to anything outside `state|logs`. Path
  resolution defeats `../` escapes. The loop can **read** the project + both
  reference repos but can only **write its plan**.
- **Planning only** — no code, no builds, no network.
- **No assumptions** — every claim cites `file:line` / a yaml entry / an Apple
  framework symbol. Anything needing a build/benchmark is written up as
  `⚠️ REQUIRES OPERATOR ACTION`.

The guard's behavior is verifiable by feeding sample tool-call JSON to
`hooks/guard_writes.py` and checking the exit code (2 = deny, 0 = allow).

## Run it

```bash
cd ralph
./ralph_loop.sh                      # model=sonnet, MAX_ITERS=30
MAX_ITERS=10 MODEL=opus ./ralph_loop.sh
tail -f logs/ralph.log               # watch progress
touch state/STOP                     # ask it to halt after the current iteration
```

The loop reads the project repo plus `../conky` and `../XRG` (passed via
`--add-dir`, paths derived from the loop's own location — no hardcoded machine
paths). It halts on its own when the backlog is exhausted and a completeness pass
is done (the agent creates `state/STOP`).

## Files

```
ralph/
├── PROMPT.md             # standing instructions fed to claude each iteration
├── ralph_loop.sh         # the loop runner
├── .claude/settings.json # installs the PreToolUse write-guard hook
├── hooks/guard_writes.py # the guard (confines writes to state|logs)
├── state/                # the loop's memory + DELIVERABLE
│   ├── PLAN.md           #   the plan
│   ├── parity-matrix.md  #   object -> native API table
│   ├── decisions.md      #   ADR evidence + recommendations
│   ├── backlog.md        #   leads queue
│   └── journal.md        #   per-iteration log
└── logs/                 # raw per-iteration claude output (gitignored)
```

## After a run

Read `state/PLAN.md`, `state/parity-matrix.md`, and `state/decisions.md`. Promote
anything settled into the project's `docs/` (ADRs, `port-map.md`) or into real
code yourself — ralph never writes outside `state/`.
