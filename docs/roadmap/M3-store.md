# M3 — Store

**Goal:** `AzerothLib-Store-1.0`: saved variables that survive the updates of the addon, in both directions.

**Exit criterion:** data written by a newer version of the addon is never changed by an older one; an interrupted or
failed migration leaves the old data as it was.

*State (2026-12-26): proposed. Nothing built.*

**Why:** AceDB-3.0 gives profiles and defaults, and stays the right choice for them. It has no schema number and no
migrations: addons add them by hand, and an older version started by mistake can damage newer data. All six addons compared have
their own loader; in two of them a migration that fails leaves the live data half changed.

### M3.1 — Specification
- Branch: `step/m3-1-spec`
- Scope: what the loaders of the six addons do, and what the module keeps of it:
  - several saved variables, for the account and for the character, each with its own schema number and read-only state;
  - the name of the field that holds the number, because the addons already use different ones;
  - migrations on a copy, written back into the same table only when all succeeded; a missing step is a failure;
  - a check after the migration; whether a copy of the old data is kept, and for how long;
  - defaults, and values of the wrong type set aside with a limit, never thrown away in silence;
  - reading and writing by path with a check, a change event, several changes in one;
  - the reason of the read-only mode, the first start, the list of problems, an estimate of the size;
  - use next to AceDB and without it.
- How long an addon keeps its data stays with the addon.
- Done when:
  - [ ] An ADR says why this is a module and not a page of advice about AceDB; if the reasons do not hold, the milestone
    ends here.

### M3.2 — Loading and migrations
- Branch: `step/m3-2-migrations`
- Depends on: M3.1
- Done when:
  - [ ] Tests run every step from the first schema to the last, a migration that raises, a missing step, and data of a newer schema.

### M3.3 — Defaults and repair
- Branch: `step/m3-3-defaults`
- Depends on: M3.2
- Done when:
  - [ ] Values of the wrong type fall back to the default, are set aside and reported; unknown keys are kept.

### M3.4 — Manual and check in the game
- Branch: `step/m3-4-manual`
- Depends on: M3.3
- Done when:
  - [ ] A real saved file goes up one schema and the older addon opens it read-only, in the game.

### M3.5 — Adoption
- Branch: one for each addon, in its repository
- Depends on: M3.3
- Scope: the order in [adoption](adoption.md), one addon at a time, because the data of the players is at stake.
- Done when:
  - [ ] For each addon, a saved file of its last release loads with the module and gives the same values as with the old loader.

### M3.R — Release `v0.3.0`
