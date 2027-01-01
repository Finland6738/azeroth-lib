# 0016. *Jobs*: groups that an addon stops and lets go on

- Status: Accepted (the owner asked for a solution inside the library and said yes to this step on 2026-12-29; step M6.7). **Tried in the game**: a group stops (2026-12-29) and goes on (2027-01-01, [results](../checklists/v1.md#results-of-2027-01-01)).
  It adds to [ADR 0011](0011-long-work-in-slices-with-one-limit-for-all-the-addons.md) and [ADR 0015](0015-a-limit-for-one-addon-and-frames-without-work.md), whose rules stay
- Date: 2026-12-29

## Context

Accord has two kinds of jobs: some may work in an instance, most must wait until the player leaves it. With `hold` the ones that wait stay in the list of the addon:

- they are asked for twice a second, all in one frame;
- **each time another job of the addon works, they are gone through again.** ADR 0015 left that case as it was, "to look at again if an addon measures that case". Accord measured it: a short job in each frame of an instance,
  with 200 held, costs 32,746 instructions a frame, and 4,379 with its own code of before.

Yet nothing changes between the two doors of the instance, and the addon knows both moments: the client sends an event. `hold` is the right question when the answer can change at any time. Here the addon can *say* when it changes.

## Decision

**A job may name its group, `Run(fn, key, { group = "outside" })`, and `jobs:SetPaused(group, paused)` stops the group or lets it go on.** The jobs of a paused group are in no list that a frame looks at.
When the group goes on they are back in the place they would have had: priority, then age.

| Question | Answer | Why |
|---|---|---|
| Whose is a group? | of one object, as keys and priorities are | the order of the jobs is of the object |
| What names it? | any value but NaN, as for a key. NaN raises, in `Run` and in `SetPaused`, and so does `nil` in `SetPaused` | the manual of `v0.5.0` says "you may add fields of your own" to the options of `Run`. An addon that already has a `group` there, whatever it is, must not get an error from a newer copy |
| `paused` | true or false, as Lua takes them. The same value twice changes nothing | |
| A group without jobs? | may be paused: a job asked for later waits, does not work at once, and `hold` is not asked | an addon may start inside an instance |
| When do the jobs go on? | in the next frame. The call runs nothing | it is called in an event, which must be short |
| A job that has begun? | stops at its next `yield`, and goes on from there. It cannot be cut between two of them | as with `Cancel` |
| `Cancel`, `Waiting`, `Count` | the same as for the others: it has not ended | |
| `DebugLines` | the paused jobs come last, with `paused with <group>` | |
| **One key, another group?** | the job that waits keeps its group, as it keeps its place and its options; the newer gives only its function. To change the group, cancel first | one rule for all the options. Otherwise a job could leave a paused group because of a call that did not mean it |
| A begun job that is paused, and a newer one with its key? | the newer waits until the first has ended, whatever its own group | two halves of one work never mix (ADR 0011, point 4) |

### With the other rules

- **`yield(seconds)`:** the seconds go on during the pause, as they do in a fight. A job whose seconds are over works in the first frame. Without `GetTime` they stand still while the frame of the module is hidden.
- **`hold`** is not asked for a paused job. When the group goes on it decides again: a job that it held before waits for the next look, half a second at most.
- **`combat`:** a group that goes on in a fight waits for its end, but for its jobs with `combat`. The end of a fight lets no paused job go.
- **`maxMs`** and the turns between the addons: as before. An addon that was paused gets no credit for that time.
- **The frame of the module** is hidden when only paused jobs are left, and shown when they go on. ADR 0015 keeps it shown while jobs wait, because hiding it would need an event that could be lost. Here the event is the addon's:
  **an addon that forgets `SetPaused(group, false)` leaves its jobs waiting for ever.** `DebugLines` shows them, and why.

### Called from anywhere

From an event, inside a job of the group or of another one, in `hold`, `onError`, `cleanError` and `onMeasure`. No job is lost and none runs twice. When `hold` changes a group while the jobs are being chosen, the job chosen is looked
at again before it runs, and one behind may go first in that frame. The place for the call is an event.

One defect of before was found with it: a `hold` that cancels all the jobs of its addon and takes the whole frame left the frame of the module shown for ever. Corrected, with a test.

### How it is made

`self.paused` holds, for each group that is paused, the list of its jobs. That is the state and the place at once, so the two cannot disagree. Each job has a number that counts up, its age. Both lists are always in order, so a group comes
back in one walk over them.

### The names

- **`SetPaused` and not `Hold`.** The trial had `jobs:Hold(group, held)`. `hold` is already the name of an option: a function that *the module asks*, about one job. This is the opposite, *the addon says*, about a group. One name for one
  thing ([names](../STRUCTURE.md#names-and-answers)): a job is *held* by `hold` and *paused* with its group. `Set…` with a value is the form of `SetMaxMs`, and of the client's own `SetShown`.
- **One function and not `Pause` and `Resume`:** an event gives a yes or a no, and `jobs:SetPaused("outside", inside)` takes it as it is.
- **`group`** is short, and says that several jobs share it.

### `MINOR` stays 2

`MINOR` rises once between two releases ("a higher MINOR than in the release" is what the tests ask), as *Client* stayed at 2 and *Comm* at 3 over several steps. 2 is on `main` since M6.6 and in no release. Who embeds the module from `main`
between the two steps has a 2 without groups, and LibStub keeps the first 2 that is loaded: on such a computer both addons must be built from the same commit.

An object of `MINOR` 1 has no `paused` and its jobs no number. Absent means "no group is paused" and "older than all that have one". The tests load the real file of `v0.5.0`, use it, load this one over it, and the old one again after it.

## Measured

Instructions of Lua 5.1 for each frame, average / highest of 100 frames of 16 ms, on the mock client, **not in the game**; the module alone, without the addon round it.

| The jobs that may not work | with `hold` (`MINOR` 2 of M6.6) | in a paused group |
|---|---|---|
| Nothing else to do, 10 | 194 / 1,924 | **0 / 0** |
| Nothing else to do, 200 | 1,055 / 30,614 | **0 / 0** |
| A short job in each frame, 10 | 1,767 / 2,861 | 734 / 737 |
| A short job in each frame, 200 | 17,231 / 39,151 | **734 / 737** |
| A long job, 10 | 1,054 / 2,155 | 558 / 558 |
| A long job, 200 | 8,918 / 30,845 | **558 / 558** |

| Stop and let go 200 jobs | Stop | Let go | Both, on a computer |
|---|---|---|---|
| nothing else in the list | 3,872 | 3,861 | 0.2 ms |
| among 200 other jobs | 6,850 | 8,824 | 0.4 ms |

| An addon that uses no group | Before | Now |
|---|---|---|
| A short job that runs at once | 522 | 598 |
| A `yield()` that does not give way | 48 | 48 |
| A job that gives way once in each frame | 705 | 722 |
| A frame of a fight, 200 jobs wait | 111 | 111 |
| A job that waits, in memory | 384 bytes | 384, also in a group; 704 with a group and `combat` |
| The module, loaded alone | 40.7 KB | 44.9 KB |

**The prices:** 4.2 KB, more than the 3 wanted: the trial, weighed in the same way, has 3.4, but it went through 413,440 instructions to let the 200 go among 200 others, and ran a paused job that `hold` had stopped after it was chosen.
And some 75 instructions for each short job, about a millionth of a second (6 µs before, 7 now). A ninth field doubles the table of a job, so the number of its slices is made only when it begins: otherwise each job that waits in a
group would take 704 bytes, and a few hundred of them more than the module. (ADR 0015 weighed the module in another way: 39.3 KB there is 40.7 here.)

**An addon without groups works as before:** the hundred scenes of chance of ADR 0015, against `v0.5.0`, pass as they were. Another 1,200, with `hold`, `onMeasure` and a `maxMs` that changes, were played once on `f40852c` and on this file: each unit
of work ran in the same frame.

## Alternatives considered

Measured in a trial with all of Accord round them (2026-12-29):

- **Two objects with one name, `hold` on one of them.** No change to the library, but two orders: a job that receives went before one that checks, and two begun jobs took turns. Accord's work on its guild data needs one order.
- **To pause a whole object.** The same two orders.
- **A flag, and the jobs stay in the list.** The least code, and 15,482 instructions a frame with 200 jobs and a short one at work, where groups had 3,842.
- **Two lists made by the module itself**, as ADR 0015 thought of: the module cannot know which jobs will not run for long; only the addon can.
- **To ask `hold` less often.** Jobs would go on later in every addon that uses it.
- **Several groups for one job, or a function that names it.** Nobody needs it.

## Consequences

- Jobs that wait for something the addon hears of cost nothing while they wait.
- There are two ways to stop jobs, and the manual says which is for what: `hold` for an answer that can change at any moment or differs for each job, a group for a change that an event tells.
- A job is in one of two places. Whoever changes the module must take it from the right one: `pausedWith` answers which.
- **In the game** (2026-12-29) a paused group did no work and the frame of the module was hidden. On 2027-01-01 it went on: 200 jobs of 200, in their order.

## To check in the game

`/aztest limit`, with one client and one character: [the page](../checklists/M6-jobs.md).
