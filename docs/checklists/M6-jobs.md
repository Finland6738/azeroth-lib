# M6.6 and M6.7: the limit of one addon, jobs that wait and groups that stop

For *Jobs* from `MINOR` 2 on ([ADR 0015](../adr/0015-a-limit-for-one-addon-and-frames-without-work.md), [ADR 0016](../adr/0016-groups-of-jobs-that-stop-and-go-on.md)). **Not run yet.** One client, one character, no guild and no group needed. About three minutes, one command and one
fight; no `/reload`. It is apart from [the page of the whole session](M6.md), whose numbers do not change.

**You need** the test addon built from this version ([how](M6.md#1-install)), and only it switched on: another addon with *Jobs* would take a part of the frames.

| # | Where | What you do | What must appear | Result |
|---|---|---|---|---|
| 1 | out of a fight, near a creature that lives for some seconds | type `/aztest limit` and stand still. The game may stutter: that is on purpose | after about ten seconds `NEXT: fight anything for at least five seconds, until it is dead` | |
| 2 | in the fight | hit it, and do not hurry | `NEXT: end the fight, then wait two seconds`. If the fight was too short the first line comes again: fight another one | |
| 3 | after the fight | wait | a window with `Module checks: 9 passed, 0 failed, 0 not run` | |
| 4 | | copy the text of the window, or type `/reload`: then it is saved | | |

If a line failed, do it once more with nothing heavy open on the computer: a second failure counts.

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
