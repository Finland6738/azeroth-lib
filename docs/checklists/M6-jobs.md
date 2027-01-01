# M6.6 and M6.7: the limit of one addon, jobs that wait and groups that stop

For *Jobs* from `MINOR` 2 on ([ADR 0015](../adr/0015-a-limit-for-one-addon-and-frames-without-work.md), [ADR 0016](../adr/0016-groups-of-jobs-that-stop-and-go-on.md)). **Run on 2026-12-29, [8 of 9 passed](#results-of-2026-12-29), and again on 2027-01-01: [9 of 9](v1.md#results-of-2027-01-01).** One client, one character, no guild and no group needed. About three minutes, one command and one
fight; no `/reload`. It is apart from [the page of the whole session](M6.md), whose numbers do not change.

**You need** the test addon built from this version ([how](M6.md#1-install)), and only it switched on: another addon with *Jobs* would take a part of the frames.

| # | Where | What you do | What must appear | Result |
|---|---|---|---|---|
| 1 | out of a fight, near a creature that lives for some seconds and does not attack by itself | type `/aztest limit` and stand still. The game may stutter: that is on purpose | after about ten seconds `NEXT: fight anything for at least five seconds, until it is dead` | |
| 2 | in the fight | hit it, and do not hurry | `NEXT: end the fight, then wait two seconds`. If the fight was too short the first line comes again: fight another one | |
| 3 | after the fight | wait | a window with `Module checks: 9 passed, 0 failed, 0 not run` | |
| 4 | | copy the text of the window, or type `/reload`: then it is saved | | |

If a fight begins before it is asked for, the chat says `NEXT: get out of the fight and stand still`: what the fight spoiled is done again by itself.

If a line failed, do it once more with nothing heavy open on the computer: a second failure counts.

## Results of 2026-12-29

WoW Forever 1.60.1, build 71619; one client, one character, one fight; `v0.6.0`. **8 passed, 1 failed, and the one that failed was a mistake of the check.**

| What | Result |
|---|---|
| An addon with 1 ms, another beside it | 1.0 ms on average, the longest 1.3, no frame of 204 over it; the other one had 3.1 |
| `SetMaxMs(2)` while the work goes on | 2.1 ms, before 1.0 |
| 200 held jobs, when `hold` lets go | all within 0.04 s |
| A frame with 200 held jobs | 0.030 ms on average, the longest 0.67, of 249 |
| A paused group | no job worked, and the frame of the module was hidden |
| **The group goes on** | **not shown: 0 of 200 worked in half a second** |
| 200 jobs stopped and let go | 1.0 ms for both together, a little more than expected |
| A frame of a fight, 200 jobs wait | 0.014 ms on average, the longest 0.058, of 204; none of them worked |
| A job with `combat` and `maxMs` 2 in the fight | 1.0 ms on average, the longest 1.2, no frame of 136 over the limit |
| After the fight | all 200, the first in the first frame |

**The line that failed.** The same words come on the mock client when a fight begins two or three seconds before it is asked for: jobs without `combat` then wait for its end, as they must. The begun job had
done none of its three parts, and outside a fight it does the first at once, so there was a fight already. It was not seen to begin, so this is the explanation that fits and no proof. The check now looks for a
fight and runs again what one has spoiled; it passed in the game on 2027-01-01.

## What the report answers

| Question | Lines | Kind |
|---|---|---|
| Does an addon with 1 ms keep to it, and does another one get the rest? | `an addon with maxMs 1 holds no frame longer …`, `what it leaves of a frame is for another addon` | must |
| Does a change count while the work goes on? | `SetMaxMs(2) gives it more …` | must |
| Do held jobs work soon after `hold` lets go? | `jobs that are held work within half a second …` | must |
| Does a group stop, with nothing left to do in the frames, and does it go on in its order? | `the jobs of a paused group do not work …`, `when the group goes on they work …` | must |
| How long does it take to stop and let go 200 jobs? | `time to stop and let go a group …`: less than a ms is expected | fact |
| Is nothing done in a fight, and all of it after? | `no job without combat works in the fight`, `the jobs that waited work in the first frame after the fight` | must |
| Is the limit of a fight stronger than `maxMs`? | `a job with combat holds no frame of the fight longer …` | must |
| What does a frame cost while 200 jobs wait? | `time of a frame of Jobs in a fight …`, `… with 200 jobs held`: some thousandths of a ms are expected on average, and more in the longest | fact |

The groups have no part in the fight on purpose: what a fight does to them is played by the tests, and one more thing to do in it would make a second fight likely.

**Not shown by it:** the door of a real instance, which Accord's own checks will show; several real addons together, a raid, an older copy of *Jobs* loaded by another addon. That last case is covered by the tests only, in both orders, with the file of `v0.5.0`; to see it, switch on also
Threatwarden `v1.2.0` and look only at the lines on the fight and on held jobs.
