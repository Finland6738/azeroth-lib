# 0015. *Jobs*: a limit for one addon, and no work in the frames in which nothing may run

- Status: Accepted (the owner asked for both on 2026-12-28; step M6.6). **Passed in the game on 2026-12-29** ([results](../checklists/M6-jobs.md#results-of-2026-12-29)).
  It adds to [ADR 0011](0011-long-work-in-slices-with-one-limit-for-all-the-addons.md), whose rules stay.
  Added to by [0016](0016-groups-of-jobs-that-stop-and-go-on.md) (2026-12-29): groups, for the case left here, one job at work among many that wait in the same addon
- Date: 2026-12-29

## Context

Accord wants to put its long work on *Jobs* ([its decision](https://github.com/Finland6738/azeroth-accord/blob/main/docs/adr/0061-comm-then-jobs-of-azeroth-lib.md)) and lacks two things:

1. **Its own limit.** It takes 2 ms of a frame today, and a command of its own changes that while playing. On *Jobs* it would take the 4 ms of the common limit.
2. **Nothing to do in a fight.** With 200 jobs waiting *Jobs* looked at every one in each frame: 8,580 instructions of Lua, where Accord's own code has 28.

ADR 0011 refused "a limit chosen by the addon", because an addon could raise its own. A limit that only lowers does not bring that back. It also wrote that jobs waiting for the end of a fight are looked at in
each frame, and that a timer "would cost less, and could be lost". The cost was measured there with time, 45 µs for 300 jobs; the addon that asks has many more frames in a fight than jobs.

*Jobs* is in a released addon, Threatwarden `v1.2.0`, with `MINOR` 1. In the game the newest copy serves everybody, so its objects and its jobs must go on under this one.

## Decision

### 1. `maxMs`: the limit of one addon

`lib:New(name, { maxMs = 2 })`, and `jobs:SetMaxMs(ms)` to change it; `nil` takes it away. `max…` is the word for a limit an addon may set ([names](../STRUCTURE.md#names-and-answers)).

| Question | Answer | Why |
|---|---|---|
| Whose is it? | **of the name**: one for all the objects with that name. The last one set counts; `New` without `maxMs` leaves it as it is | an addon is its name (ADR 0011, point 1). A limit for each object would add up: an addon with ten files would have ten times 2 ms |
| In a fight? | the smaller of the two: with 2 ms the 1 ms of the fight stays; with 0.5 it is 0.5. Jobs without `combat` still wait | it lowers, always |
| Above the common limit? | it changes nothing, and is no error | an addon may let its player choose, and must not know the number of the module |
| A wrong value: 0 or less, no number, NaN | an error in the line of the addon, and the old limit stays | with 0 its jobs would wait for ever, and a wrong value taken as none would give twice the time asked for. `math.huge` is no limit |
| When does a change count? | from the next slice | the slice that runs has its end already; `yield` stays as cheap as it was |
| `Run` at once? | only while something is left of it in this frame; `hold` is not asked then either | otherwise a burst of short jobs would go round it |
| What counts? | all that the common limit counts for this addon: slices, `hold`, `onError`, `onMeasure` | |
| The rest of the frame? | is for the others, in the same frame | |
| Can the addon wait for ever? | no: each frame begins with the whole of it, so there is room for one unit at least, however small the number is; who goes first is still who has used the least | |

The rule stays "the limit and one unit at most": `maxMs` cannot cut a unit. `DebugLines` says the limit in its first line, only when there is one.

### 2. An addon rests

**When a look at the whole list of an addon finds no job that may run, the module writes down until when that is true, and does not look again before.** It is a note on the addon and no new state of a job. A rest ends:

| What happens | How it is seen | When work starts again |
|---|---|---|
| a fight begins or ends | `InCombatLockdown`, asked in each frame, as before | in that frame |
| the first `yield(seconds)` is over, or it is time to ask `hold` again | `GetTime` against the note, asked only when a job waits for a time | in that frame |
| a new job | it is looked at alone, inside `Run`. When it may not run either, the others rest on | at once, or in the next frame when there was no room |
| a job ends or is cancelled | the note is thrown away: one behind it with its key may begin | in the next frame |

When all the addons rest, the frame does nothing else. When one works, the lists of the others are still not looked at.

- **The seconds.** A frame of rest adds nothing to `lib.time`; the next frame with work adds all that passed, from `GetTime`. So a wait of 5 seconds is 5 seconds, over a fight too.
- **`hold` is asked for all the held jobs of an object together**, half a second after the first of them. A job held later is asked for sooner than half a second. Before, each had its own half second:
  jobs that came one by one ended the rest in nearly every frame. It has a second good: when `hold` lets go, they run in their order.
- **A client without `GetTime`, or with one that stands:** nobody rests, and each frame looks at the jobs as before. Without a clock (`debugprofilestop`) the rest works. No event and no timer is needed.
- **The frame of the module stays shown** while jobs wait. Hidden, it would cost nothing, and would need an event for the end of the fight and a timer for the rest: two more things that a client may not have, or may lose.

### The highest single frame

When 200 held jobs are asked for together it is the most expensive frame of all. **It stays as it was**, for three reasons:

- three quarters of it are the addon's own `hold` (below), which the module cannot make shorter;
- it is under a limit already: `hold` is stopped by the time of the frame, and now by `maxMs` of its addon, and the next frame goes on from there;
- to ask for 20 jobs in each frame would lower it, and a job that may run would wait up to ten frames behind those that may not, in all the addons that use `hold` today.

What helps is on the page of the manual: a `hold` that reads a value kept by an event, and does not ask the client each time.

### A newer copy over MINOR 1

`MINOR` is 2. The new fields are absent in the objects of MINOR 1, and absent means "look at the jobs" and "no limit". `New`, `Run` and `yield` have the same arguments and answers. A function of MINOR 1 that
an addon has kept in a local works on the same lists without knowing of the rest: the note holds the number of jobs, so one that it adds is seen. The tests load the real file of `v0.5.0` before and after the new one.

## Measured

Instructions of Lua 5.1 for each frame, on the mock client, **not in the game**. 100 frames of 16 ms.

| | `v0.5.0` | Now |
|---|---|---|
| A fight, 1 job waits | 301 | **97** |
| A fight, 200 jobs wait | 5,077 | **97** |
| … the first frame of it, when the jobs were there before | 5,877 | 5,341 |
| … on a client that has the three checks for secret values | 5,173 | 130 |
| 200 jobs of one addon wait in a fight, another addon works in each frame | 10,208 | 784 |
| 200 jobs wait for `yield(5)` | 4,875 | 223 on average, 145 in most frames |
| 200 held, a `hold` that only answers | 5,565 on average, 27,875 at most | 1,085 on average, 145 in most frames, 31,418 at most |
| 200 held, a `hold` of 400 instructions | 7,365 on average, 87,875 at most | 2,885 on average, 145 in most frames, 91,418 at most |
| A `yield()` that does not give way | 41 | 41 |
| A short job that runs at once | 441 | 518 |
| One job that gives way once in each frame | 574 | 704 |
| 200 wait in a fight, and one more **of the same addon** works in each frame | 10,178 | 10,710 |
| The module, loaded alone | 33.1 KB | 39.3 KB |

Accord's measure of 8,580 was made with its own code round the module, so it is not in the first column.

**The prices:** 6 KB, some 80 to 130 instructions for each short job and each frame with work, and 4 % more in the highest frame.

## Alternatives considered

- **A limit for each object.** It would add up inside one addon.
- **`limit` as the name of the option.** The names of the limits an addon sets begin with `max`, and `limit` is already the word for the common one.
- **A part of the common limit, such as a half.** An addon that measures in ms wants ms, and the common number may change.
- **An event for the end of the fight and a timer for the rest.** [Above](#2-an-addon-rests).
- **One note for the whole module and not for each addon.** One addon that works in a fight would make the module look at the lists of all the others.
- **Two lists, the jobs that may run and those that may not.** It would also help the case that stays as dear as before, one job at work among 200 that wait in the same addon. It is a second place where a job can be
  lost, and a copy of MINOR 1 would not know of it. To look at again if an addon measures that case in the game.
- **To ask `hold` once for all the jobs.** It gets the key and the options because its answer may differ for each.

## Consequences

- An addon can be more modest than the common limit, and no addon can take more.
- A `hold` that changes its answer is still seen after half a second at most, and not at once.
- A new reason for a job not to run must say when it ends, in `ready`; one that is forgotten there would leave jobs waiting. The tests play a hundred scenes of chance on the file of `v0.5.0` and on this one, and each unit of
  work must run in the same frame.
- **In the game** (2026-12-29) every line of its check passed. Not checked there: several real addons together, a raid.

## To check in the game

`/aztest limit`, with one client and one character: [the page](../checklists/M6-jobs.md).
