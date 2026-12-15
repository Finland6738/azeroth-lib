# M4 — Store

**Goal:** `AzerothLib-Store-1.0`: saved variables that survive the updates of the addon, in both directions.

**Exit criterion:** data written by a newer version of the addon is never changed by an older one; an interrupted or
failed migration leaves the old data as it was.

*State (2026-12-15): proposed. Nothing built.*

**Why:** AceDB-3.0 gives profiles and defaults, and stays the right choice for them. It has no schema number and no
migrations: addons add them by hand, and an older version started by mistake can damage newer data.

### M4.1 — Specification
- Branch: `step/m4-1-spec`
- Scope: a schema number in the saved table, the list of migrations, read-only mode for a newer schema, defaults, repair of
  damaged values, the moment of loading. Use next to AceDB and without it.
- Done when:
  - [ ] An ADR says why this is a module and not a page of advice about AceDB; if the reasons do not hold, the milestone
    ends here.

### M4.2 — Loading and migrations
- Branch: `step/m4-2-migrations`
- Depends on: M4.1
- Done when:
  - [ ] Tests run every step from the first schema to the last, a migration that raises, and data of a newer schema.

### M4.3 — Defaults and repair
- Branch: `step/m4-3-defaults`
- Depends on: M4.2
- Done when:
  - [ ] Values of the wrong type fall back to the default and are reported; unknown keys are kept.

### M4.4 — Manual and check in the game
- Branch: `step/m4-4-manual`
- Depends on: M4.3
- Done when:
  - [ ] A real saved file goes up one schema and the older addon opens it read-only, in the game.

### M4.R — Release `v0.4.0`
