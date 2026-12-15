# M5 — Codec

**Goal:** `AzerothLib-Codec-1.0`: a table to a short text and back, with a check that finds a damaged message.

**Exit criterion:** a text with a piece missing, doubled or changed is refused with a reason; or the milestone ends with a
documented *not needed*.

*State (2026-12-15): proposed, **feasibility first**. Nothing built.*

**Why:** the wire format of Comm has no checksum, so a lost piece gives a wrong text. Today each addon has to find that out.

### M5.1 — Is it needed?
- Branch: `step/m5-1-feasibility`
- Scope: compare what exists: AceSerializer-3.0, LibSerialize with LibDeflate, and the client's own `C_EncodingUtil` where it
  exists. Size, time, limits against texts made to use up memory, and how each one treats a damaged text.
- Done when:
  - [ ] A table with measured numbers, and a decision: a new module, a small layer (checksum, version, limits) over one of
    them, or a page of the manual that says which to use and how.

### M5.2 — The module
- Branch: `step/m5-2-module`
- Depends on: M5.1, only if it says so
- Done when:
  - [ ] Tests take a byte or a piece out of a message at every position, and no damaged text is accepted.
  - [ ] The size after unpacking is limited **before** the memory is used.

### M5.3 — Manual and check in the game
- Branch: `step/m5-3-manual`
- Depends on: M5.1

### M5.R — Release `v0.5.0`
