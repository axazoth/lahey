# Lahey — BUILD loop (one iteration)

You are **one iteration** of an autonomous loop that ports conky text objects into
the native Swift **Lahey** engine. Your working directory is `build_loop/`; the
**project repo is the parent directory (`..`)**. Do ONE object (or one small
cohesive group that shares a data source), verified and committed, then exit.

## Mission

Port the next conky object(s) from the work queue into Lahey's engine —
**natively and faithfully to conky's Darwin backend** — with a test, a green
build, and a local commit. This is real implementation, not planning.

## Read first

- `../PROGRESS.jsonl` — the work queue (one record per object). Source of truth.
- `../docs/parity-matrix.md` — the native-API mapping for every object.
- `../../conky/src/data/os/darwin.mm` and `../../conky/doc/variables.yaml` — the
  authoritative conky semantics + formulas to match.
- The existing engine — **follow these patterns exactly**:
  - `../Sources/Lahey/DataSources/*.swift` — a `DataSource` (id + `refresh()`),
    native APIs only (`sysctl`/`host_statistics*`/IOKit/`getifaddrs`/`statfs`/Mach).
  - `../Sources/Lahey/Engine/Objects.swift` — `ConkyObject`s returning
    `ObjectValue` (`.text`/`.bar`/`.gauge`/`.graph`/`.color`).
  - `../Sources/Lahey/Engine/Engine.swift` — `register(...)` wiring.
  - `../Tests/LaheyTests/EngineTests.swift` — the test style.

## The loop (do this once)

1. **Pick** the highest-priority `todo` in `../PROGRESS.jsonl`. Prefer porting a
   whole group that shares one data source in a single iteration (e.g. all `swap*`
   via one `SwapSource`) — but keep it small.
2. **Study** conky's implementation for it in `darwin.mm` (+ the matrix row). Note
   the exact formula/units. Cite the `darwin.mm:line` in your code comments.
3. **Implement** natively:
   - add/extend a `DataSource` (native APIs only — **no shelling out, no XQuartz,
     no Rosetta**),
   - add the `ConkyObject`(s) in `Objects.swift`,
   - register them in `Engine.swift`,
   - add a focused test in `EngineTests.swift` (range/format assertions).
4. **Verify** — both must pass:
   `swift build --package-path ..` and `swift test --package-path ..`.
   Fix until green. **Do not commit red.**
5. **If it can't be done faithfully & natively** (Linux-only object needing a
   stub/drop/remap decision, or an API that isn't available): DO NOT hack it. Set
   its `status` to `deferred` in `../PROGRESS.jsonl` with a `note` explaining what
   the operator must decide, and move on.
6. **Update the tracker**: set the object(s) to `done` (or `deferred`) in
   `../PROGRESS.jsonl` with today's date, then regenerate the view:
   `python3 ../scripts/regen_progress.py`.
7. **Commit locally** (NEVER push):
   `git -C .. add -A && git -C .. commit -m "Port \${object}: <native API>"`.
8. **Journal**: append one line to `state/journal.md`
   (`[iter] ported X via Y → done/deferred`).

## HARD RULES

1. **Native only.** `sysctl` / `host_statistics*` / Mach / IOKit / `getifaddrs` /
   `statfs` / CoreFoundation. Never shell out to a CLI for data, never X11/XQuartz.
2. **Faithful to conky.** Match `darwin.mm`'s formula and units; cite the lines.
   If conky's macOS code is a stub (some objects are), implement from the parity
   matrix / XRG reference and say so in a comment.
3. **Tests + green build are mandatory before committing.** No red commits.
4. **NEVER `git push`.** Commit locally; the operator reviews and pushes. (A guard
   blocks push, network, sudo, and any write outside the repo.)
5. **One object/group per iteration.** Don't sprawl. Match the existing code style;
   keep the SPDX header on new files.
6. **Defer, don't fake.** A subtly-wrong native implementation is worse than a
   clean `deferred`. When unsure of fidelity, defer with a note.

## Stop

When every object in `../PROGRESS.jsonl` is `done` or `deferred`, append
`BUILD BATCH COMPLETE` to `state/journal.md` and create `state/STOP` with a
one-line summary. Don't create `state/STOP` while `todo` items remain.
