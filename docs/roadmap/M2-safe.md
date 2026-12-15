# M2 — Safe

**Goal:** `AzerothLib-Safe-1.0`: ask the client something without knowing if the function exists, raises, or answers with
a secret value.

**Exit criterion:** an addon using it reads the client with no Lua error on every client checked, and always learns
which of the three happened.

*State (2026-12-15): proposed. Nothing built.*

**Why:** the clients of the game do not have the same functions, and the newest ones return *secret values* that raise an
error when compared or joined. Every addon wraps this again.

### M2.1 — Specification
- Branch: `step/m2-1-spec`
- Scope: the functions, with their names and results: find a function by its path (`"C_ChatInfo.SendAddonMessage"`), call it and
  get a state before the values (done, missing, raised, secret), ask if a value is secret, read a value or nothing. What a
  call costs, and which forms are not for code that runs every frame.
- Done when:
  - [ ] An ADR says what the module promises and what it leaves to the addon. **No list of client functions** goes in: it
    would be old at the next patch.

### M2.2 — The module
- Branch: `step/m2-2-module`
- Depends on: M2.1
- Done when:
  - [ ] Tests cover a missing function, a missing table on the path, an error, a secret among several results, `nil` results.
  - [ ] No function of the module raises, whatever it is given.

### M2.3 — Manual and check in the game
- Branch: `step/m2-3-manual`
- Depends on: M2.2
- Scope: the wiki page with examples; the checks added to the test addon.
- Done when:
  - [ ] The checks ran on at least two different clients of the game.

### M2.R — Release `v0.2.0`
