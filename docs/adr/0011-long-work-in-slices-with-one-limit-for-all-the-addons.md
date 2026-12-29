# 0011. Long work in slices, with one limit for all the addons

- Status: Accepted (steps M4.1 and M4.2, specified and built together; [checked on WoW Forever](#in-the-game-2026-12-27) with one client on 2026-12-27).
  Amended by the [review M6.1](../STRUCTURE.md#side-by-side) (2026-12-27): `New` raises when the name is no text or is empty, and when the options are no table.
  Added to by [0015](0015-a-limit-for-one-addon-and-frames-without-work.md) (2026-12-29): a lower limit for one addon, and no work in the frames in which no job may run;
  and by [0016](0016-groups-of-jobs-that-stop-and-go-on.md): groups of jobs that an addon stops
- Date: 2026-12-27

## Context

While an addon works, the game draws nothing. A list of a thousand members read in one go is a stutter; more is a frozen game, or an
addon stopped by the client. The remedy is known: a coroutine that gives way when the time of the frame is over. The question of
[rule 3](../../ROADMAP.md#rules-for-every-step) is whether that is worth a module.

Read for it, on the main branches of 2026-12-27 and by reading only: Accord, Threatwarden and Unspoken, which are released and in use, then
Prestige and Finland Dragon Credit Points (FDCP); their changelogs and issues; the libraries of others. The addons are GPL-3.0: their needs
were taken, not their code.

### The same thing, written again and again

| | Accord | Threatwarden | Unspoken | Prestige |
|---|---|---|---|---|
| Places with a coroutine and a driver of their own | 4: a queue, and three outside it | 5, over one queue of frames | 1, for two kinds of work | 2 |
| How much in a frame | 2 ms; outside the queue so many records, whatever they take | so many rows (800 to 5,000), whatever they take | 4 ms | 4 ms and 50 entries; 8 ms |
| In combat | nothing | the summaries and the comparison wait, a report goes on | nothing | nothing |
| Several jobs | three queues in order | in turn, one slice for each frame | one goes before the other | one after the other |
| A newer job | replaces the one that waits with its key | the caller drops the old one | drops the one in progress | is left out |
| Small work | at once | at once | at once | next frame |

FDCP has none: its work is short. Accord's own queue does most of what follows, and is the best of them.

### What went wrong

| What the player had | Where |
|---|---|
| Frames of 30 to 110 ms after a login and during an evening; the client said "exceeded its execution time limit" | [Accord 618](https://github.com/Finland6738/azeroth-accord/issues/618), its SPEC-28; the reason of its queue |
| Every read in slices that another change interrupted was done again whole, in one frame | [Accord 669](https://github.com/Finland6738/azeroth-accord/issues/669) |
| The queue was there, and a reader made the whole list by itself: up to 32 ms | [Accord 685](https://github.com/Finland6738/azeroth-accord/issues/685) |
| One unit of a job was a whole provider: up to 22 ms with a limit of 2 | [Accord 686](https://github.com/Finland6738/azeroth-accord/issues/686), [671](https://github.com/Finland6738/azeroth-accord/issues/671) |
| Work that waits for a fight or an instance to end was given up after a minute, and lost | [Accord 672](https://github.com/Finland6738/azeroth-accord/issues/672) |
| Each job cut well, and two of them in one frame added up | Threatwarden, its ADR 0022: the reason of its queue |

Two lessons for a module: **a limit cannot cut a unit** (the author must), and **what adds up is what the player feels**. The second is
true between addons too, and no addon can solve it alone.

### Facts about the client

| Fact | Source | Checked in the game |
|---|---|---|
| `debugprofilestop` gives milliseconds with decimals; any addon can start it again with `debugprofilestart`, so only differences count | [wiki](https://warcraft.wiki.gg/wiki/API_debugprofilestart) | that it answers: **yes**, Accord measures with it |
| `GetTime` does not change during a frame | [ADR 0005](0005-timers-with-a-handle-of-the-library.md) | **yes**, M1.7 |
| `OnUpdate` runs for each frame drawn, and not on a hidden frame | [wiki](https://warcraft.wiki.gg/wiki/UIHANDLER_OnUpdate) | no |
| No `OnUpdate` during a loading screen | guess: nothing is drawn. The wiki says so of its `elapsed`, and asks for a source | no |
| `InCombatLockdown` is one frame late at the start of a fight | ADR 0005 | **yes**, M1.7 |
| A script that runs too long is stopped. How long that is | Accord 618 for the fact; "about 100 ms" for fights in dungeons and raids of retail, says the page of LibAsync | the fact: **yes**. The number: no |
| `coroutine.yield` raises inside `pcall`, a metamethod, `table.sort` or `gsub` | Lua 5.1; tried offline | no |

### What else exists

| Library | Why it does not do the job here |
|---|---|
| [LibAsync](https://github.com/Nnoggie/LibAsync) | the best known: the way of WeakAuras, used by Mythic Dungeon Tools. **Its licence is GPL-2.0**, which an addon with the GPL-3.0, as the owner's, cannot embed, nor one with another licence. In its code (`MINOR` 5, read, not run): the limit, 40 ms by default, is of each handler, so of each addon; each round resumes every job, and looks at the clock only between two rounds; no order; outside instances a fight changes nothing; a new job with the same name drops the one in progress |
| [OmniFlow](https://www.curseforge.com/wow/addons/omniflow) | asks not to embed it; all rights reserved |
| WoWThreads, ThreadLite | an addon to install apart; abandoned. Known from their pages only |
| Ace3 | has nothing for this |
| The client's `C_Timer.After(0, …)` | the next frame, and no more: the rest is what everybody writes again |

## Decision

### A module

**`AzerothLib-Jobs-1.0` is worth writing: about 310 lines of code, one frame for all the addons, shown only while something waits.**

1. Three released addons and Prestige have it in twelve places, with different rules in each.
2. A limit shared by addons that know nothing of each other cannot be a page of advice. It needs one place, and LibStub gives it.
3. What exists cannot be embedded, or has a limit for each addon.

**What the three released addons would gain, honestly:**

- **Threatwarden: the most.** Its slices are counted in rows, tuned offline; how long 5,000 rows hold a real frame nobody has measured. With a
  limit in milliseconds a slow computer gets smaller slices. In exchange its units must become smaller.
- **Accord: little by itself.** Its queue already does this. It would lose most of 300 lines, and its three drivers outside the queue would
  come under the limit.
- **Unspoken: almost nothing by itself.** Some 60 lines.
- **A player with two or three of them: one limit instead of three.** That is the reason that no addon can have alone.

### The functions

```lua
local jobs = LibStub("AzerothLib-Jobs-1.0"):New("MyAddon", opts)
```

| Name | Meaning |
|---|---|
| `lib:New(name, opts)` | the jobs of one addon |
| `jobs:Run(fn, key, options)` | runs `fn(yield)`: now when there is room, else in the next frames. Returns a handle |
| `yield()`, `yield(seconds)` | inside `fn`, between two units |
| `handle:Cancel()`, `handle:Waiting()` | |
| `jobs:Cancel(key)`, `jobs:Waiting(key)` | the same by key |
| `jobs:Count()` | how many have not ended |
| `jobs:DebugLines()`, `jobs.errors`, `jobs.errorCount` | as in *Bus* and *Timers* |

`options`: `priority`, `combat`. `opts`: `hold`, `onError`, `cleanError`, `quietErrors`, `onMeasure`.

### 1. One limit, shared by all the addons

Three addons start one second of work each at the login, with 60 frames a second (16.7 ms for each):

| | A limit of 4 ms for each addon | 4 ms for all |
|---|---|---|
| Work in a frame | up to 12 ms: most of the frame. The game goes down to some 35 to 40 frames a second | 4 ms, as with one addon |
| It lasts | 250 frames, about 6 s | 750 frames, about 13 s |
| With a fourth addon | 16 ms | 4 ms |

The player feels the first and not the second: nobody waits at the login for a list to be ready three seconds earlier. **So the limit is
shared.** The price is said: each addon ends later when others work too.

**No addon starves another.** The module counts the milliseconds each addon has used, and the one with the least goes first.

- An addon with units of 30 ms pays for them: the others get as much time before its turn comes back.
- An addon that asks without end, with any priority, gets its part and no more. Priorities count only inside one addon.
- One that did nothing, or was held, for ten minutes starts from the present and has no credit to spend. After a frame with time left, or
  when nobody waits, what was used before is forgotten.
- **An addon is its name**: the objects made with one name share one part, and take turns inside it. Priorities and keys are
  of one object, so an addon that wants them for all its work makes one object. Otherwise an addon with an object for each of its
  files would get as many parts. Names chosen to cheat are not stopped.
- A short job among long ones: with three addons at work it gets one frame in three.

What the module cannot stop: a unit that is too long. The frame is lost for everybody, whoever wrote it.

### 2. The limit of a frame

| | |
|---|---|
| Out of combat | **4 ms**: what Unspoken and Prestige use. Accord has 2 as a starting point |
| In combat | **nothing runs**, but for the jobs with `combat = true`, which have **1 ms** together |
| Loading screen | the same 4 ms, for what is asked at `ADDON_LOADED` or `PLAYER_LOGIN`; the rest goes on with the first frames. Nothing special is done: while nothing is drawn there is no `OnUpdate` to work in, and the first frames after it are already the longest. Work that must be ready before the world is drawn is not a job: do it there, whole |

- **The rule: a frame is held for the limit and one unit at most.** The clock is read at each `yield()`, so the unit that passes the limit is
  finished, and the next one begins in another frame.
- What is asked in the events of a frame and what its `OnUpdate` does share the same limit: `GetTime` says that it is the same frame. The
  time spent choosing, in `hold`, in `onError` and in `onMeasure` counts too, and is paid by the addon it belongs to. When `hold` alone fills the limit the
  next frame goes on asking from there. Without a clock nothing
  can stop a slow `hold`.
- The numbers are of the module, and not of each addon: an addon that could raise its own would be back to the first column above. A
  newer version may change them after measures in the game.
- **Combat** is asked once for each frame. A slice may run in the one frame in which the lockdown is late: it shows nothing protected by
  itself. After the fight the work goes on at the next frame.

**The clock** is `debugprofilestop`, asked again for each frame:

| It | Then |
|---|---|
| is missing, raises, gives no number, or says the same in two frames | **one unit for each frame**: slow, and never frozen |
| goes back between two looks at it, because somebody started it again | the frame is over |
| says the same at more than 50 looks in a frame: it is coarse, or moves only between frames | the frame is over |

A unit that starts the clock again each time, and takes exactly as long each time, would look like the last case; so it is 50 units at most. If each takes a
little longer than the one before, the module cannot tell it from a clock that works.

The seconds of `yield(seconds)` are those of `GetTime`; if it is missing or stands still, they are added up from the `elapsed` of `OnUpdate`, and a job may
wait one frame more or less.

### 3. How a job gives way

`fn` is a coroutine and gets `yield`.

- `yield()` returns at once while there is room, for the price of reading the clock. So it goes after **every** unit, and the unit is
  small: a record, a listener, 64 bytes of a hash.
- `yield(0)` gives way in any case: before a unit known to be heavy, or for one thing in each frame. `yield(5)` goes on after five seconds
  or more. While a job waits so, the others of its addon work, also those behind it.
- A function that can be called from a job and from elsewhere takes `yield` as an argument and is given `function() end` elsewhere.

**What Lua 5.1 does not allow.** A coroutine cannot give way from inside `pcall`, `xpcall`, a metamethod, the function of `table.sort` or
`gsub`, or an iterator written in C. Lua raises there, and only when the time is over, so the author may never see it: inside a `pcall` the
error is swallowed and a part of the work is missing, now and then. **The module sees it** at the next `yield()` that gives way, or at the end of the job, and
records an error with `kind = "yield"`. It cannot make it work: such a job holds the frame. The remedy is the author's: `pcall` around
one unit, and `yield()` outside it.

Two more mistakes get the same kind of error, once for each job: `yield` called from a coroutine inside the job, and `yield` kept and
called after the job. Both do nothing.

`coroutine.yield()` by itself works too, and is slower: each one is a round through the module.

### 4. Order

1. **Inside one object: the higher `priority`, then the older.** A job goes on until it ends, and only one of a higher priority goes in front
   of it. Threatwarden takes turns instead; to finish one and then the other gives the first result sooner and the last at the same time.
2. **One key, one job that waits.** A newer one gives it its `fn` and gets the same handle; the place, the priority and the options stay.
3. **A job that has begun is not replaced.** The newer waits behind it and begins only when it has ended, whatever its priority: two halves
   of the same work never mix. If the newer makes the older useless, cancel first: `jobs:Cancel("area") jobs:Run(build, "area")`.
4. **At once when there is room**: when no other job of this addon goes first, no other addon has a better right to the frame, and no job is
   running. All three released addons do it, because a small thing should appear without an empty frame. So `fn` may have
   ended when `Run` returns, as in `Timers:AfterCombat`. Inside another job nothing is nested: it waits.
5. **`hold(key, options)`** holds jobs for a reason of the addon: an instance, a pause, a login that is not over. It is asked when a job
   could work, and after `true` again half a second later. It gets the options, so that an addon can write its own words in them. If it
   raises, the job works: held for ever would be lost.
6. **Cancelling** works at every moment, also from inside the job: then the code goes on to its next `yield()`, which does not come back.
   The exception is a job whose every `yield()` is one of the mistakes of [point 3](#3-how-a-job-gives-way): Lua gives no way to stop it.
   There is no code that runs at the end of a cancelled job: whoever cancels puts things in order.
7. **A job that raises is over.** It stops no other. The error is kept and told as in *Bus* and *Timers*; `onError` also gets the
   stack of the job, where the client has `debugstack`.
8. `Run` returns `nil` where the client has no frames; `fn` is then not run, as in *Timers*. Wrong arguments raise in the caller's line.

### 5. What a job may find changed

Between two slices the game goes on: events come, tables are edited, the player clicks. The module cannot help; the manual shows how.

- **`pairs` over a table that others change is not allowed**: a new key while `next` goes on is undefined in Lua, and "invalid key to 'next'"
  is the good case. Copy the keys first, in one unit, and look each one up again: it may be gone.
- **What was read before a `yield()` may be old after it.** Accord counts the changes and reads again what changed; if that keeps coming, it
  must have an end, or the job never ends.
- **Never show half a result.** Build a new table and put it in its place in the last unit.
- What was started for a character, a guild or a window may belong to another one now: cancel at that event.

### 6. Logout

A job is lost at logout, at `/reload` and at a crash, wherever it was, and nothing is told to it. The module does not finish it: a second
of work at the logout is a freeze as any other. So:

- saved data must be right **at each `yield()`**, because the client may write it there. Change it in one unit at the end;
- a long import marks what is done in the same unit that does it, and goes on from there at the next login, as Prestige does;
- something that must be written in any case is not a job. The function can also be called whole, `build(function() end)`.

### 7. Nothing waits, nothing runs

The frame is hidden when no job is left, and is not shown for a job that ends at once. No event, no timer. While jobs wait for a fight to
end, the frame is shown and looks at them: [the cost](#cost) is below. A timer twice a second would cost less, and could be lost.

### 8. A newer copy over an older one

The jobs, the time used by each addon and the state of the frame are in the table of the library. A newer copy fills the methods again and
takes the frame. A job that has begun calls the library's `_Yield`, so it follows the newer rules at its next `yield()`. It may be loaded
inside a job. What cannot change once released: the fields of a job and of an addon, and those named at the top of the file.

### 9. Which module for what

| Need | Module |
|---|---|
| Later, every so often, when a fight ends; short work | *Timers* |
| One event with many listeners, one of the units being a listener | *Bus*: `bus:EmitPaced(yield, "CHANGED")` inside a job |
| Work longer than a millisecond or two | *Jobs* |
| Long work once a burst is over | `timers:Within(1, function() jobs:Run(rebuild, "roster") end, "roster")` |

*Jobs* has no delay before a job, no repetition and no event of the end of combat. `EmitPaced` keeps knowing nothing of frames: it calls what
it is given.

### 10. For the released addons

| Addon | Today | With the module | Can it live with it? |
|---|---|---|---|
| **Accord** | 2 ms for itself | 4 ms, with the others. In the frame it has twice the work when alone | yes; its number was a starting point. To look at in its own measures |
| | three queues in order: write, check, receive | priorities 2, 1, 0 | yes, the same order |
| | nothing in combat; in an instance only what a raid needs | the same, with `hold` and an own option | yes |
| | paused by its guard against overload: new work is refused | `hold` keeps it; to refuse is one `if` before `Run` | yes |
| | 300 jobs in a queue at most, the others are left out and the caller told | `jobs:Count()` before `Run` | yes; its handler of messages keeps the rule |
| | looks again every half second in a fight | at the first frame after the fight | yes, better |
| | `urgent`: whole, at once, also inside another job | `fn(function() end)` | yes |
| | a long check goes to the back of its queue after 10 ms | a lower priority | yes |
| | the longest step of each kind of work, in its report | `onMeasure`, by key: work without a key has no name there | yes; the kind goes in a function of its own |
| | social data and partners: so many records for each frame, also in combat | under the limit; in combat they wait, or `combat = true` | yes, better |
| | a provider that raises is left out and the others go on, with a coroutine inside the job | the same code: the inner one gives way to the outer, which calls `yield()` | yes, tried in the tests |
| **Threatwarden** | rows for each frame; a test counts instructions | milliseconds; `yield()` every 50 or 100 rows | yes, with work: its test gives the module a clock that counts instructions |
| | a report asked in a fight goes on, up to 5,000 rows in a frame | `combat = true`: 1 ms for each frame, so it takes longer | yes; or it waits |
| | the summaries and the comparison stop in a fight | as it is by default | yes |
| | a frame for itself before and after what is heavy | `yield(0)` | yes |
| | several at work take turns | one after the other | yes; the chart of an open report may need a higher priority |
| | the message of a control effect goes out at the next frame, in the same queue as the reports | `timers:After(0, …)`: it is no long work | yes, better: it no longer waits behind a report |
| | a recording deleted, or a switch turned off, ends the build and tells the caller | a look at the start and after `yield()`, or `Cancel` at the event | yes; `Cancel` does not call `done` |
| | a build that raises tells its caller `"error"` | `onError` by key | yes: the callers wait by key, or the job is a coroutine of its own inside |
| **Unspoken** | 4 ms, not in combat | the same, shared | yes |
| | a change of area drops the one in progress | `Cancel(key)`, then `Run` | yes; the half-built area is dropped by the new job, as today |
| | the change goes before the encoding of old texts | priorities | yes |
| | the encoding waits until the login is over | it is asked then | yes |
| | no `yield` while the client loads a folder: files run inside a call of the client | the same rule: `yield(0)` after the folder, never inside | yes; its own guard stays |
| | without frames it works whole, at once | `Run` returns `nil`: call the function | yes |
| all | | **with other addons at work each one ends later** | yes; that is the point |

**Prestige** can use it too: its import waits five seconds for the server inside the job, which is `yield(5)`.

### Left out

| | Why |
|---|---|
| A limit chosen by the addon | [above](#1-one-limit-shared-by-all-the-addons) |
| A maximum of jobs, a function for what is left out | Accord alone; `Count` is enough |
| Several named queues | priorities do it |
| Parts of a job measured by name | Accord alone, for its own report |
| "Finish it now" | for tests and logout only: call the function whole |
| Waiting for a callback of the client, as LibAsync does | nobody has the need: the callback starts the next job |
| A second clock, `GetTimePreciseSec` | no client without `debugprofilestop` is known |

`yield(seconds)` stays, though only Prestige waits some seconds: `yield(0)` is needed by Threatwarden, and it is the same argument.

## Cost

The module of today in Lua 5.1 on a computer, best of 9, **not in the game**:

| | |
|---|---|
| `yield()` with room | 0.2 µs, with the clock |
| A slice: to give way, and to come back in another frame | 5 µs |
| A short job that runs at once | 6 to 7 µs |
| A frame of a fight with 1 job that waits | 2 µs |
| … with 300 jobs that wait | 45 µs |

So a unit should take some 10 µs or more; with less, call `yield()` every ten or hundred.

## Alternatives considered

- **A page of the manual** with the loop of twenty lines. It would do for an addon alone; it cannot share the limit, and Accord's issues show
  what the twenty lines miss.
- **LibAsync**, for who can accept its licence. The manual names it.
- **A limit for each addon**, as everybody does today: [point 1](#1-one-limit-shared-by-all-the-addons).
- **Slices counted in units** (Threatwarden, which refused a limit in time because offline tests could not repeat it). A number of units is
  right on one computer. The tests here repeat exactly, with a clock that they move.
- **A limit that follows the frame rate**: more work with fewer frames would make a slow game slower, less would make the login endless.
- **A turn for each addon, frame by frame**, without counting. Simpler; but who has the longest units would have the most time.
- **Building it on *Timers***: modules do not need each other ([ADR 0001](0001-independent-modules-next-to-ace3.md)), and a timer for each
  slice is more work for the client than one frame.

## Consequences

- Long work of all the addons with the module holds 4 ms of a frame, and the longest unit.
- The library decides for addons that do not know each other: a mistake in `choose` would stop them all. That is why the module is small and
  each rule has a test.
- Addons without the module are not counted: with them the old sum comes back.
- A job that never ends keeps the frame shown and its part of the time for ever. `DebugLines` shows it.

## The second look

Before the module was proposed, a reader who had not written it looked twice for a way to freeze a frame, to starve an addon or to lose a job, and proved each by
running it. What was found is corrected, and has a test:

| Found | Now |
|---|---|
| An addon that measures its units, its short jobs or its `hold` with `debugprofilestart` held a frame for seconds; a clock that moves only between frames did too | the clock must rise from one look to the next |
| An object made for each job, with the same name, took all the time | the time is counted by name |
| A `hold` that cancels the job just chosen: the job ran, and its key was blocked | looked at again before it runs |
| In a fight each `Run` went through all the jobs: 1,000 of them took 69 ms, not counted | only the new one is looked at, and the time counts |
| `yield(0)` and `yield(5)` could come back in the frame that called them | the time of a frame is added when it begins |
| A heavy unit was still paid for minutes later, by a job of an addon that had done nothing since | forgotten after a frame with time left |
| The time of `onError` and `onMeasure` was not counted: 400 small jobs that raise held a frame for 200 ms | counted |
| A slow `hold` over 1,500 jobs took nearly all the time of the other addons, and a job behind them never ran | its addon pays, and the next frame goes on from there |
| An error that cannot be made a text went through; a `hold` that asks for a job each time never ended (the jobs still pile up, frame after frame); a mistake with `yield` gave its kind to another error | corrected |

Not corrected: a job cancelled while each of its `yield()` is inside a `pcall` or in another coroutine goes on (point 3); and if the client stops a script for its length
in the few instructions that write a job in the lists, that key can stay blocked until the next `/reload`.

## To check in the game

In `/aztest session` ([M4](../checklists/M4.md)), one client: the longest frame of the same work with and without the module; the shares of two
addons; the time of a `yield()` and the smallest step of the clock; that a yield inside a `pcall` raises; what `debugstack` says of a job; whether frames are drawn during a loading screen, and how
long the first ones after it are.

Not shown by it: several real addons together, a slow computer, a raid.

## In the game, 2026-12-27

WoW Forever 1.60.1, one client, in the session of [M6.3](../checklists/M6.md). Every check passed.

- **The longest frame:** 8 ms in a second with no work, 409 ms with 0.4 s of work in one go, 15 ms with the same work in slices.
- Two addons with a second of work: no frame held *Jobs* for more than 4.2 ms (limit 4, unit 0.5), and both had 507 ms.
- A yield inside a `pcall` raises, as in Lua 5.1 (`attempt to yield across metamethod/C-call boundary`). A job that raised stopped no other, and its stack names its file.
- A `yield()` with time left costs 0.06 millionths of a second; the clock counts steps of 0.0001 ms. The frame of the module is hidden when nothing waits.
- **No frame was counted between `ADDON_LOADED` and `PLAYER_ENTERING_WORLD`**, after a login and after a `/reload`: a job begun at `ADDON_LOADED` did its first slice at once (16 of 40
  units) and the rest in the world. The first frame in the world was long by itself: 1.6 s after a login.

Not shown: several real addons together, a slow computer, a raid.
