# build_loop/ — autonomous object-porting loop

A "Ralph Wiggum" **build** loop (sibling to the planning `ralph/`): a stateless
`while` loop that repeatedly spawns a fresh `claude -p`, which ports the next
conky object from the work queue (`../PROGRESS.jsonl`) into the native Swift
**Lahey** engine, builds + tests it, and **commits locally** — one object/group
per iteration. Progress lives in `PROGRESS.jsonl` + git history.

It handles the **mechanical long tail** (the 🟢 pattern-following objects: swap,
network, disk, battery, uname, …). Architectural work — conditionals, `${font}`,
alignment, the conkyrc parser, Lua — stays **supervised** (done by hand), not here.

## Guardrails (enforced)

`hooks/guard_build.py` (wired via `.claude/settings.json`) is **more permissive
than the planning guard** — the loop must write source, build, test, commit — but
still safe. It **allows**: writes anywhere inside the repo, `swift build`/`test`,
`git add`/`commit`, in-repo file ops. It **blocks**: any write outside the repo
(`../conky`, `../XRG`, home, …), `git push`, network tools, `sudo`, recursive
`rm`, and redirects/file-ops targeting outside the repo. So the loop can build and
commit, but **cannot push or escape the repo** — the operator reviews and pushes.

## Run it

```bash
cd build_loop
./build_loop.sh                 # MODEL=sonnet MAX_ITERS=8
MAX_ITERS=3 ./build_loop.sh
tail -f logs/build.log
touch state/STOP                # halt after the current iteration
```

## After a run — review, then push

The loop commits locally but never pushes. Review its work, then push what's good:

```bash
git -C .. log --oneline         # see the loop's commits
cat ../PROGRESS.md              # coverage rollup (generated from PROGRESS.jsonl)
swift test --package-path ..    # confirm green
git -C .. push                  # push the commits you approve
```

If a commit is wrong, fix or `git -C .. revert` it before pushing. Objects the
loop couldn't port faithfully are marked `deferred` in `PROGRESS.jsonl` with a
note for you to decide (stub / remap / drop).

## Files

```
build_loop/
├── PROMPT.md             # standing instructions fed to claude each iteration
├── build_loop.sh         # the loop runner
├── .claude/settings.json # installs the PreToolUse build-guard hook
├── hooks/guard_build.py  # the guard (repo writes + build/test + local commit; no push/escape)
├── state/journal.md      # per-iteration log
└── logs/                 # raw per-iteration claude output (gitignored)

PROGRESS.jsonl            # (repo root) the work queue / source of truth
PROGRESS.md               # (repo root) generated rollup — scripts/regen_progress.py
```
