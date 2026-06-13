# ADR-0002: Config-compatibility scope

- **Status:** Accepted — v1 (no-VM conkyrc subset) and v2 (embedded Lua) both shipped
- **Date:** 2026-06-08 (decided); 2026-06-12 (v2 implemented)
- **Deciders:** operator + planning loop

> **Implemented.** v1: the static `conky.config{}` + `conky.text[[]]` subset parser
> (`ConfigParser`), preferring the `lahey.*` table names. v2: embedded Lua (`${lua}`,
> `lua_load`) via the system `liblua` (pkg-config; `brew install lua` build dep, as
> Conky requires). Lua *draw* hooks (Cairo/X11) remain out of scope.

## Context

Conky configs are Lua documents: `conky.config = { ... }` (settings) plus
`conky.text = [[ ... ]]` (a template), and `conky.text` can embed `${lua ...}`
and call user `lua_*` hooks. A huge amount of Conky's value is the enormous
ecosystem of existing `conkyrc` files. The operator's stated preference: *ideally
support conkyrc for full compatibility, and perhaps also accept a newer, more
convenient style.* Details left to planning.

## Options

1. **Drop-in conkyrc only** — match Conky's grammar exactly; existing configs
   run unchanged. Implies **embedding a Lua interpreter** (the config is
   evaluated Lua, not a static document) and faithfully reproducing the `${...}`
   template grammar + object semantics. Max ecosystem value, max effort/fidelity.
2. **Native style only** — a clean macOS-native config (TOML / JSON / a Swift
   DSL). Most pleasant to implement and use; **abandons** the existing ecosystem.
3. **Both** *(preferred)* — a `conkyrc` front-end (Option 1) *and* a native
   front-end, each producing the same internal `Config` + template model. New
   users get the convenient style; existing configs still run.

## Decision

**Adopt Option 3 (both conkyrc compatibility *and* a native format), sequenced
over two phases.** The internal `Config` + `TextTemplate` model is the contract;
both front-ends target it.

**v1 — Lua-subset parser (no VM).** Ship a native primary format (TOML or a Swift
struct initializer) plus a conkyrc compatibility shim: a lightweight
recursive-descent parser that handles the static `conky.config = { ... }` table
literal + `conky.text = [[ ... ]]` long-string pattern with **no Lua VM
required**. All four shipped sample configs fit this pattern; the one config using
`lua_load` is an advanced example the v1 shim should reject gracefully with a
clear error. The `${lua}`/`${lua_read}`/`${lua_bar}`/`${lua_gauge}`/`${lua_graph}`/`${lua_parse}`
template variables and all `lua_*` hooks are unsupported in v1 — documented and
failing with an explicit message.

**v2 — embed Lua 5.4.** Vendor vanilla Lua 5.4 as a SwiftPM C target
(~250–300 KB binary, ~3–5 MB init RSS — inside the ADR-0001 budget) to execute
`.conkyrc` files fully, enabling `lua_load`, the `lua_*` hooks, and the full
`${lua*}` template-variable family. **Do not use LuaJIT** — ARM64 Apple Silicon
support is experimental/unofficial. "Compatible" is defined by a curated corpus
of real `.conkyrc` files that must render correctly (the test fixture set).

**Blocking experiment:** the operator should survey a corpus of community
`.conkyrc` files to confirm the Lua-subset parser covers a large enough fraction
of the ecosystem before finalizing v1 scope (target ≥80% static-only). Procedure
and the `gh search code` query: `docs/PLAN.md §5` (ADR-0002 corpus survey).

## Consequences

- The internal `Config` + `TextTemplate` model is the contract; both front-ends
  target it, so neither front-end leaks into the engine.
- Embedding Lua (if chosen) adds a dependency whose idle/static footprint must be
  weighed against ADR-0001's budget.
- "Compatible" needs a definition of done: a corpus of real `conkyrc` files that
  must render correctly becomes a test fixture set.
