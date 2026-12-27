# M4 — Long work and messages

**Goal:** long work that does not freeze the game (*Jobs*), and messages that wait for the right moment to leave (*Comm* and a page of
the manual) and are refused when they arrive damaged (a page of the manual).

**Exit criterion** (met offline; checked in the game in M6.3, without a lockdown, which was not seen): a job of one second of work never holds a frame longer than its limit plus one unit of work; a queued message
survives a lockdown and a logout, with the queue of the manual; a message with a piece missing, doubled or changed is refused with a reason, or the manual says
why the module is not needed.

*State (2026-12-27): M4.1 and M4.2 done together: the module Jobs is built, with its manual and its checks for the game, which are
run at the end. M4.3 and M4.4 done together: no module Outbox, a page of the manual with a tested queue instead, and Comm corrected.
M4.5 to M4.7 done together: no module Codec, a page of the manual with tested code instead, and its checks for the game. Those checks passed on 2026-12-27 in the session of M6.3.*

### M4.1 — Jobs: specification
- Branch: `step/m4-1-jobs-spec`
- Scope: how a job gives way (`yield()` between units of work), one queue for each addon with priorities, the limit per frame and in
  combat, a condition that holds the queue, waiting some seconds inside a job, a key that replaces a waiting job with a newer one,
  running at once when there is room, cancelling, errors. How several addons with the module share a frame. The limit of Lua 5.1: a
  job cannot give way from inside a `pcall`.
- Done when:
  - [x] An ADR chooses between one limit for each addon and one for all of them, with the reasons: one for all
    ([ADR 0011](../adr/0011-long-work-in-slices-with-one-limit-for-all-the-addons.md)).

### M4.2 — Jobs: the module
- Branch: `step/m4-2-jobs`
- Depends on: M4.1
- Done when:
  - [x] Tests with a clock under control show the limit kept, the order of the jobs, the replacement by key and the cancelling.
  - [x] A job that raises does not stop the others, and the frame that drives them hides when nothing waits.

### M4.3 — Outbox: specification
- Branch: `step/m4-3-outbox-spec`
- Scope: the queue that two addons keep above their sending code: a key that replaces a message, a time after which it is useless,
  a limit to the queue, a pause between messages of a channel and a rate for each kind, a condition that holds it (lockdown,
  encounter, no group), a new try after a refusal, what is saved at logout and what is dropped at login. A limit on what one sender
  can make an addon decode. The module gets its sending function from the addon: it works with *Comm* and without it.
- Decided: [ADR 0012](../adr/0012-no-outbox-and-few-pieces-at-a-time.md). No module, because one released addon needs it.
- Decided there too, no: a function that *Comm* calls at each answered piece, `(refused)`. A queue learns of a refusal only when the whole
  message is answered; the first addon does without it, and an optional argument can be added later without breaking anybody.
- Settled there too, in *Comm*: long or many messages waiting on one prefix could hold another back for more than 120 seconds, and it
  ended as `"stalled"`; what was left of it could still leave later.
- Done when:
  - [x] An ADR says what belongs to *Comm*, to the queue and to the addon.

### M4.4 — Instead of Outbox: *Comm* corrected, a page of the manual
- Branch: `step/m4-4-outbox`
- Depends on: M4.3
- Done when:
  - [x] Tests cover each rule, and an empty queue costs nothing: no timer runs. They run the queue of [the page](../wiki/Send-Queue.md) as it is written there.

### M4.5 — Codec: is it needed?
- Branch: `step/m4-5-codec-feasibility`
- Scope: *Comm* has no checksum, so a lost piece gives a wrong text. Compare what exists: AceSerializer-3.0, LibSerialize with
  LibDeflate, and the client's own `C_EncodingUtil`, which the addons compared already use. Size, time, how each one treats a
  damaged text, and whether the size can be limited before the memory is used.
- Done when:
  - [x] A table with measured numbers, and a decision: a small layer (version, checksum, limits on size and depth) over one of them,
    or a page of the manual that says which to use and how. It is a page
    ([ADR 0013](../adr/0013-no-codec-and-a-page-on-texts-of-other-players.md)): the client packs, compresses and has a CRC-32, and one released addon needs it.

### M4.6 — Instead of Codec: a page of the manual
- Branch: `step/m4-6-codec`
- Depends on: M4.5
- Done when:
  - [x] Tests take a byte or a piece out of a message at every position, and no damaged text is accepted. They run the code of [the page](../wiki/Texts-From-Others.md) as it is written there
    (`Tests/test_texts.lua`), with texts made to do harm too.
  - [x] The texts of the addons' released versions can still be read: by their own reader, next to the new one, because no module replaces it (`Tests/test_adoption.lua`).

### M4.7 — Manual and checks for the game
- Branch: `step/m4-7-manual`
- Depends on: M4.2, M4.4 and M4.6
- Done when:
  - [x] The test addon measures the longest frame with and without *Jobs*, checks the order of *Comm*, and runs the code of the page on the client's functions ([M4](../checklists/M4.md)). The whole session is played offline
    in `Tests/test_ingame.lua`. In the game it ran in the session of [M6.3](M6-stable.md), on 2026-12-27.
  - [x] The manual has *Jobs*, *Comm* as it is now, [the send queue](../wiki/Send-Queue.md) and [the texts of others](../wiki/Texts-From-Others.md); every example runs in the tests.

### M4.R — Release
Done with the other milestones, after the check of [M6.3](M6-stable.md): [`v0.5.0`](https://github.com/Finland6738/azeroth-lib/releases/tag/v0.5.0).
