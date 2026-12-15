# M0 — Foundations

**Goal:** a repository others can build on: two useful modules, tests that run without the game, and a manual.

**Exit criterion:** both modules pass their offline tests; every public function is in the manual.

*State (2026-12-15): done. Not released; nothing has run in the game client.*

### M0.1 — Offline tests
- Scope: a small mock client in Lua 5.1 (lupa), with the real LibStub, ChatThrottleLib and AceComm-3.0 of Ace3 r1403; CI.
- Done when:
  - [x] A test starts on a fresh client and fails when an error reaches the game's error handler.

### M0.2 — Bus
- Scope: events inside one addon: an instance for each addon, owners, errors that stop nobody.
- Done when:
  - [x] A listener removed during a delivery does not run any more; one added during it runs from the next.
  - [x] A newer `MINOR` serves the buses already made.

### M0.3 — Comm
- Scope: long messages in the wire format of AceComm-3.0; one at a time for each destination; limits on what arrives.
- Done when:
  - [x] Two long messages of different priorities both arrive; a test shows that without lanes they do not.
  - [x] Unfinished messages expire, too long ones are refused, and no copy of them stays in AceComm.
  - [x] AceComm reads what Comm sends, and the other way round.

### M0.4 — Documentation
- Scope: README, licence (MIT), manual in `docs/wiki/` published to the GitHub wiki, this roadmap, the decisions.
- Done when:
  - [x] Every page is in the sidebar, every link resolves, and the Lua examples compile (`tools/check_docs.py`, `Tests/`).
