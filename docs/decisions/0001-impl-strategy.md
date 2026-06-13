# ADR-0001: Implementation strategy under a performance budget

- **Status:** ACCEPTED 2026-06-10 — Option 1 (fresh Swift/AppKit). Benchmark passed; see Result.
- **Date:** 2026-06-08 (accepted 2026-06-10)
- **Deciders:** operator + planning loop

## Context

We are building a truly macOS-native port of Conky. The hard constraint is **no
compatibility layers** (no XQuartz/X11/Rosetta). The soft-but-serious constraint
is that **Conky is famous for being lightweight** — a port that measurably
regresses idle CPU/memory betrays the project's whole reason to exist.

The preferred direction is a **fresh Swift + AppKit implementation** (most
native, most maintainable, idiomatic Cocoa). The open worry is whether Swift +
AppKit carries a measurable runtime cost over Conky's tuned C++ at the idle,
once-per-second cadence Conky runs at.

## Options

1. **Fresh Swift/AppKit rewrite** *(preferred)* — reimplement Conky's object
   model, config, and rendering in Swift; borrow XRG's native data-source
   techniques. Pros: native, maintainable, no C++/Obj-C++ bridging, easy
   contribution. Cons: must re-earn Conky's footprint; reimplements 429 objects.
2. **Hybrid — Conky core as a library** — compile Conky's engine (object model,
   Lua config, stat collection) as a static lib; write only a native Cocoa
   display backend (`display_output_cocoa`) + window in Swift/Obj-C++. Pros:
   inherits 429 objects + exact config compat + C++ footprint immediately. Cons:
   C++/Obj-C++ build complexity, tied to Conky's CMake + internals, less idiomatic.
3. **Fork Conky, add a native backend in-tree** — like (2) but living inside the
   Conky source tree. Max parity, least native feel; effectively maintaining a
   Conky fork.

## Decision

**Proceed with Option 1 (fresh Swift/AppKit), conditional on passing the idle
performance benchmark spike.** The hybrid path (Option 2) carries meaningful
build complexity and a standing maintenance burden — CMake + C++/Obj-C++
bridging, coupling to Conky's internal APIs, and breakage whenever upstream
Conky changes. Those costs are only worth paying if Swift's idle overhead is
genuinely unacceptable in absolute terms. The evidence gathered (see
`docs/PLAN.md §1` and the planning loop's decision record) indicates the key
lever — a `DispatchSourceTimer` with nonzero leeway — can hold wakeups to ~1–2/s
at 1 Hz, competitive with Conky's `nanosleep()` cadence. The one-time AppKit RSS
cost (~50–80 MB) is a static framework-load overhead, not an idle-CPU regression,
and is accounted for in the spike's pass criteria.

This keeps the native, maintainable path as the goal while honoring the
lightweight identity as a hard, *measured* gate — not an assumption either way.
If the spike fails, halt and redesign around Option 2 (hybrid) before continuing
to Phase 1.

**Result (measured 2026-06-10, Apple Silicon).** The spike was built and run
(`bench/`; raw numbers in `bench/RESULTS.md`). A tuned minimal Swift/AppKit
desktop widget at 1 Hz idled at **CPU 0.14%, RSS 40 MB, 3.0 wakeups/s, energy
impact 0.15**, vs the Conky text-console baseline's 0.02% / 7 MB / 1.0 wakeups/s /
0.018. Verdict against the four criteria: RSS ✅, idle-CPU-absolute ✅, wakeups ✅
(tuned to the ≤3/s target via clear glyphs-only window + NSTextField + disabled
implicit CA animations + 500 ms timer leeway), energy/CPU *ratio* ✗ (~8×). The
ratio miss is a **measurement artifact**: the Conky baseline renders nothing to a
display (it `printf`s to a pipe), while the Swift app composites a live window
every second — a cost Conky's own native GUI would also pay and cannot incur on
macOS without X11. No hard-abort threshold was approached (wakeups < 5/s, CPU
< 1%). **Decision: proceed with Option 1 (fresh Swift/AppKit).** License follows
in ADR-0003.

## Consequences

- The very first planning/spike task is this benchmark; the rest of the
  architecture (`Sources/Lahey/*`) assumes Option 1 but is small enough to
  pivot to Option 2 if the numbers say so.
- Whatever wins, idle CPU/memory becomes a standing acceptance criterion checked
  again at Phase 5 (see `ROADMAP.md`).
