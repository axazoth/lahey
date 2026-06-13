# ADR-0003: Project name & license

- **Status:** ACCEPTED 2026-06-10 — name **Lahey**, license **GPL-3.0-only + CLA**. See Decision.
- **Date:** 2026-06-08 (accepted 2026-06-10)
- **Deciders:** operator

## Context

The repo directory is still `rename_me`; the Swift module/product uses the name
`Lahey` (centralized in `Package.swift`). The directory rename to match is a
mechanical follow-up before public release.

## Name — resolved (see Decision: Lahey)

Constraints weighed:
- Should not infringe the "Conky" trademark/identity if we want an independent
  project; "...for Mac" / "Conky-compatible" framing may be safer than baking
  "Conky" into the product name.
- macOS-flavored, memorable, available as a Homebrew formula / GitHub org.
- Avoid leaking local machine/account identifiers (public-release hygiene).

## License — resolved (see Decision: GPL-3.0-only + CLA)

Inputs:
- **Conky** is dual-licensed **GPL-3.0 / BSD-3-Clause** (see `../conky/LICENSE.md`,
  `../conky/LICENSE.BSD`).
- **XRG** is **GPL** (see `../XRG/LICENSE`).

Implications:
- A **fresh Swift rewrite** (ADR-0001 Option 1) that does not copy Conky/XRG code
  — only *learns from* their techniques — has license freedom, but reusing any
  actual source pulls in that source's license.
- The **hybrid** (ADR-0001 Option 2) links Conky's GPL/BSD code → derivative work
  obligations apply.
- Borrowing from XRG (GPL) source pulls in GPL.

Decide the license **jointly with ADR-0001**, since the implementation strategy
determines what code (if any) is incorporated and therefore what licenses bind.

## Decision

**Name: Lahey** (accepted 2026-06-10). The planning loop's suggestions (Vigil,
Argus, Sentinel) were all rejected after an availability spot-check: *Argus* and
*Sentinel* are taken Homebrew formulae **and** established monitoring products
(Argus network monitor; Azure Sentinel), and *Vigil*, while Homebrew-free, is
crowded in the macOS-monitor space (a native-SwiftUI camera/mic "Vigil", a
"PowerVigil" battery monitor, several GitHub monitoring tools).

**Lahey** continues Conky's *Trailer Park Boys* lineage — Conky is the puppet;
**Mr. Lahey is the trailer-park supervisor**, the character who watches over /
surveils the park, a perfect fit for a system monitor — without reusing "Conky".
Vetting: Homebrew `lahey` is **free**; **no** monitoring/macOS app named Lahey
(the domain is clear); GitHub repo/org name open. **Caveat:** *Lahey Computer
Systems* (the Lahey Fortran compiler vendor) is an existing software-named entity,
and *Lahey Health* is a hospital system — both in **different product categories**
(compiler / healthcare vs. a desktop monitor), so confusion/trademark risk is low
for an open-source utility, but noted. Keep "Conky-compatible" to the subtitle —
*"Lahey — a Conky-compatible system monitor for macOS"* — for discoverability.

The codename `NativeConky` has been renamed to `Lahey` throughout the package and
docs.

**License: GPL-3.0-only, plus a Contributor License Agreement (`CLA.md`).**
Chosen 2026-06-10. Although the fresh Swift rewrite (ADR-0001 Option 1) copies no
Conky/XRG source and could therefore use any license, **copyleft is the
deliberate choice** — it keeps the tool free and **un-enclosable**: any
distributed derivative must also stay open (no one can fork it into a proprietary
product and cut the project/community out). Rationale:

- **GPL-3 over GPL-2:** GPLv3 is **compatible with Apache-2.0**; GPLv2 is not.
  Swift itself and a large share of the SwiftPM ecosystem are Apache-2.0, so v3
  keeps those dependencies usable. v3 also adds an explicit patent grant and a
  violation cure period. (Linus's GPLv2 objections target embedded/hardware
  Tivoization, which doesn't apply to a desktop app.) Matches Conky's own GPL-3.0.
- **GPL over permissive (MIT/Apache):** permissive licenses *allow* proprietary
  forks; copyleft prevents them. This matches the project's mission of free,
  open tooling.
- **`-only` (not `-or-later`):** with the CLA granting full copyright, the project
  controls any future-version upgrade deliberately rather than auto-inheriting
  future FSF versions.
- **The CLA** preserves the dual-licensing option: contributors grant the project
  the right to relicense (incl. commercial terms), so the project — and only the
  project — can later sell a proprietary exception. Must be in place from the
  first outside contribution; retrofitting is impractical. (`CLA.md` is a template
  pending legal review.)

**Availability spot-check (done):** Homebrew `lahey` is free, no macOS-monitor
app named Lahey, GitHub org/repo name open (caveats — the Lahey Fortran compiler
vendor and Lahey Health — are in unrelated product categories; low risk). The
only remaining mechanical follow-up is renaming the `rename_me` repo directory.
**License artifacts are in place (2026-06-10):** `LICENSE` (canonical GPL-3.0
text), `CLA.md`, SPDX `GPL-3.0-only` identifiers on all Swift sources +
`Package.swift`.
