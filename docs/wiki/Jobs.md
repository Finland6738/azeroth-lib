# Jobs

`AzerothLib-Jobs-1.0` runs long work in small slices, so that no frame of the game waits for it. **All the addons that use it share one limit for each frame**: three of
them at the login take no more of a frame than one.

You write a function that does one unit of work and then calls `yield()`. The module runs it until the time of the frame is over, and goes on in the next frame.

```lua
local jobs = LibStub("AzerothLib-Jobs-1.0"):New("MyAddon")
local members, list = { { name = "Ann", level = 60 }, { name = "Bea", level = 12 } }, nil

local function rebuild(yield)
    local new = {}
    for i = 1, #members do
        new[i] = members[i].name .. " (" .. members[i].level .. ")"    -- one unit
        yield()
    end
    table.sort(new)          -- one unit too: it cannot be cut
    list = new               -- shown only when it is whole
end

jobs:Run(rebuild, "list")
```

- Short work ends inside `Run`, without waiting for a frame. Long work goes on by itself.
- **Call `yield()` after every unit**, and keep the units small. With room left it costs almost nothing: it reads the clock.
- **The module cannot cut a unit.** One that takes 30 ms holds the frame for 30 ms, for every addon.

> Checked on WoW Forever with one client: see [What is not known](#what-is-not-known). Its names are kept from `v0.5.0` on.
> The rules, and their reasons, are in
> [ADR 0011](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0011-long-work-in-slices-with-one-limit-for-all-the-addons.md) and, for `maxMs`,
> [ADR 0015](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0015-a-limit-for-one-addon-and-frames-without-work.md), for groups
> [ADR 0016](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0016-groups-of-jobs-that-stop-and-go-on.md).

## Do you need it?

Only if some work of your addon takes more than a millisecond or two. Measure it first, with `debugprofilestop()` before and after. To do something later, every so often, or
when a fight ends, use [[Timers|Timers]].

## Functions

| Call | What it does | Returns |
|---|---|---|
| `lib:New(name [, options])` | the jobs of one addon. `name` is a text, the name of your addon: objects with one name share one part of the time. Keys and priorities are of one object | the object `jobs` |
| `jobs:Run(fn [, key [, options]])` | runs `fn(yield)`, now when there is room, else in the next frames | a handle; `nil` when the client has no frames, and then `fn` is **not** run |
| `yield()` | inside `fn`: goes on in the next frame if the time of this one is over | |
| `yield(seconds)` | gives way in any case, for that long at least; `yield(0)` is the next frame | |
| `handle:Cancel()` | nothing of the job runs any more; from inside, nothing after its next `yield()` that is [not in a `pcall`](#pcall-and-yield) | `true` if it was not over |
| `handle:Waiting()` | | `true` until it has ended |
| `jobs:Cancel(key)`, `jobs:Waiting(key)` | the same for the jobs with that key | `true` or `false` |
| `jobs:Count()` | | how many have not ended |
| `jobs:SetPaused(group, paused)` | `true` stops the jobs of [that group](#stopping-a-group), `false` lets them go on | |
| `jobs:SetMaxMs(ms)` | changes `maxMs`, [the limit of your addon](#a-lower-limit-for-your-addon), also while its jobs work; `nil` takes it away | |
| `jobs:DebugLines()` | | lines of text: what waits, how many slices it had, the last errors |

Options of `New`, all optional:

| Option | Meaning |
|---|---|
| `hold(key, options)` | returns `true`: this job does not work now. It is asked again after half a second at most. See [Holding](#holding-jobs) |
| `maxMs` | a number above 0: the ms of each frame that your addon takes at most. See [A lower limit](#a-lower-limit-for-your-addon) |
| `onError(err, key, stack)` | runs after a job raised |
| `cleanError(err)` | returns the text to keep in `jobs.errors` |
| `quietErrors` | `true`: errors do not go to the game's error handler |
| `onMeasure(ms, key, fn)` | runs after each slice, with the time it took |

Options of `Run`, all optional; you may add fields of your own for `hold`:

| Option | Meaning |
|---|---|
| `priority` | a number, 0 when not given. The higher goes first, among the jobs of your addon |
| `combat` | `true`: works during a fight too |
| `group` | the group of the job, any value but NaN: `jobs:SetPaused` stops all the jobs of a group. See [Stopping a group](#stopping-a-group) |

## The limit

| | All the addons together, in each frame |
|---|---|
| Out of combat | 4 ms |
| In combat | nothing, but for the jobs with `combat = true`: 1 ms |

A frame is held for the limit and one unit at most. You cannot raise the limit: if each addon had its own, they would add up again. You can [take less](#a-lower-limit-for-your-addon).

**The addons take turns by time.** The one that has used the least goes first, so none waits for ever, and one with heavy units waits longer. When others work too,
your job ends later. Addons that do not use the module are not counted.

Without a working `debugprofilestop` there is one unit for each frame: slow, and never frozen. **Do not call `debugprofilestart` in a job**: it starts the clock again
for everybody, and the frame ends there. Measure with the difference of two `debugprofilestop()`.

### A lower limit for your addon

```lua
local jobs = LibStub("AzerothLib-Jobs-1.0"):New("MyAddon", { maxMs = 2 })

SLASH_MYADDONMS1 = "/myaddonms"
SlashCmdList.MYADDONMS = function(text)
    local ms = tonumber(text)
    if ms and ms > 0 then jobs:SetMaxMs(ms) end
end
```

- Your addon then takes 2 ms of a frame at most, and one unit. The rest of the frame is for the others.
- **It only lowers.** In a fight the smaller number counts, 1 ms here; with `maxMs = 10` your addon has the limits of the table above.
- It is of the **name**: one for all the objects with that name, and the last one set counts. `New` without `maxMs` leaves it as it is.
- A change counts from the next slice. 0, a number below it or anything else that is no number raises in your line, and the old limit stays.
- However small it is, your jobs go on: one unit when their turn comes.

### While nothing may run

In a fight without `combat` jobs, while `hold` holds them all, or while they wait for a `yield(seconds)`, the module does not look at your jobs: a frame costs the same with one of them or with two hundred.
They go on in the first frame after the fight or the wait. But each time another job of your addon works, those that wait are gone through again: many of them belong in a [group](#stopping-a-group), which costs nothing at all.

## Order and keys

- The higher `priority` goes first, then the older. A job goes on until it ends before the next one begins, unless one with a higher priority comes.
- **One key, one job that waits.** `Run` with the same key gives the one that waits your new function; it keeps its place and its options, its group too.
- **A job that has begun is not replaced.** The new one begins when it has ended. If the old one is now useless, cancel it first:

```lua
local jobs = LibStub("AzerothLib-Jobs-1.0"):New("MyAddon")

local function show(area)
    jobs:Cancel("area")
    jobs:Run(function(yield)
        for i = 1, 100 do
            -- prepare the part i of this area
            yield()
        end
        print(area .. " is ready")
    end, "area", { priority = 1 })
end

show("The Old Mill")
show("The Harbour")
```

Nothing tells a job that it was cancelled. Whoever cancels puts things in order, or the job builds in a local table that is simply forgotten, as above.

## What changes while a job waits

Between two slices the game goes on: events come and tables change. **These mistakes show only sometimes, with much data.**

| Do not | Do |
|---|---|
| `for key in pairs(shared)` with a `yield()` in it: a new key meanwhile breaks the loop | copy the keys in one unit, then look each one up again |
| use after a `yield()` what you read before it | read it again; it may be gone |
| fill the table that a window shows | build a new one, and put it in place in the last unit |
| go on for a guild or a character that is no longer the one | `Cancel` at that event |

```lua
local jobs = LibStub("AzerothLib-Jobs-1.0"):New("MyAddon")
local people = { Ann = { seen = 5 }, Bea = { seen = 900 } }      -- other parts of the addon change it

jobs:Run(function(yield)
    local names = {}
    for name in pairs(people) do names[#names + 1] = name end      -- no yield() in here
    yield()
    for _, name in ipairs(names) do
        local person = people[name]
        if person and person.seen > 100 then people[name] = nil end
        yield()
    end
end, "clean")
```

**At a logout, a `/reload` or a crash a job is lost**, wherever it was. So saved data must be right at each `yield()`: change it in one unit. A long import marks what is done
in the same unit that does it, and goes on from there at the next login.

## `pcall` and `yield`

Lua 5.1 cannot give way from inside a `pcall`, `xpcall`, a metamethod, the function of `table.sort` or `string.gsub`. There `yield()` raises, and **only when the time of the frame is
over**: you may never see it, and a player with much data does. The module records it with `kind = "yield"`. Put the `pcall` around one unit:

```lua
local jobs = LibStub("AzerothLib-Jobs-1.0"):New("MyAddon")
local plugins = { function() return 1 end, function() error("this one is broken") end, function() return 3 end }

jobs:Run(function(yield)
    for i, plugin in ipairs(plugins) do
        local ok, result = pcall(plugin)      -- no yield inside
        print(i, ok and result or "left out")
        yield()                               -- outside
    end
end)
```

`yield` belongs to its job. Kept and called after the end, or from a coroutine that you made inside the job, it does nothing and is recorded too.

## The same function, in a job and elsewhere

Give it a `yield` that does nothing, and it runs whole:

```lua
local jobs = LibStub("AzerothLib-Jobs-1.0"):New("MyAddon")
local function count(yield)
    local n = 0
    for i = 1, 1000 do
        n = n + i
        if i % 100 == 0 then yield() end      -- the units are tiny: once every hundred
    end
    print(n)
end

if not jobs:Run(count) then count(function() end) end      -- a client without frames
count(function() end)                                      -- now, whole, whatever it takes
```

## Holding jobs

```lua
local settings = { paused = false }
local jobs = LibStub("AzerothLib-Jobs-1.0"):New("MyAddon", {
    hold = function(key, options)
        if settings.paused then return true end
        return IsInInstance() and not (options and options.inInstances)
    end,
})
jobs:Run(function() print("not in an instance") end, "guild")
jobs:Run(function() print("everywhere") end, "raid", { inInstances = true })
```

`hold` is asked for all the held jobs of an object together, twice a second: with two hundred of them that one frame is the dearest. So keep the answer in a variable that an event changes, and do not ask the client
each time. When it lets go, the jobs run in their order.

`hold` must be quick, must not call `yield` and should not ask for jobs: its time is taken from yours. If it raises, the job works and the error is recorded.

## Stopping a group

When an event tells you that some jobs must wait, and another that they may go on, give them a `group` and stop it:

```lua
local jobs = LibStub("AzerothLib-Jobs-1.0"):New("MyAddon")

local function look()
    local inside = IsInInstance()
    jobs:SetPaused("outside", inside)
end
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", look)
look()

jobs:Run(function() print("not in an instance") end, "guild", { group = "outside" })
jobs:Run(function() print("everywhere") end, "raid")
```

- **A paused job costs no frame anything**, however many there are. When only paused jobs are left, the module does not run at all.
- They go on in the next frame, in the place they would have had: priority, then age. `SetPaused` itself runs nothing.
- One that has begun stops at its next `yield()` and goes on from there. The seconds of a `yield(seconds)` go on meanwhile.
- A job asked for while its group is paused waits too, also if it is the first of the group. `Cancel`, `Waiting` and `Count` know all of them, and `DebugLines` says `paused`.
- **With one key the group of the job that waits counts**, not that of the newer call. To change it, `Cancel` first. A new job behind a begun one that is paused waits for it, whatever its own group.
- A group is of one object. The same call twice changes nothing; no group at all, `nil`, raises in your line.
- **If you never let it go on, its jobs wait for ever.** So look at the state again at each event, as above, and not only at the way out.

| | `hold` | A group |
|---|---|---|
| Who decides | the module asks you, for each job | you say it, for all of them |
| For | an answer that can change at any moment, or that no event tells | a change that an event tells: an instance, a setting, a login that is over |
| Goes on | within half a second | in the next frame |
| Costs | a look twice a second, and each time another job works | nothing |

Both may be used together: `hold` is asked only for jobs whose group is not paused.

## With Bus and Timers

```lua
local bus = LibStub("AzerothLib-Bus-1.0"):New("MyAddon")
local timers = LibStub("AzerothLib-Timers-1.0"):New("MyAddon")
local jobs = LibStub("AzerothLib-Jobs-1.0"):New("MyAddon")

bus:On("ROSTER_READY", function(count) print(count, "members") end)

local function read(yield)
    -- read the members, with a yield() after each
    bus:EmitPaced(yield, "ROSTER_READY", 40)      -- a yield() between two listeners
end

-- many events in a burst: one job, a second after the first
local function changed()
    timers:Within(1, function() jobs:Run(read, "roster") end, "roster")
end
changed()
changed()
```

## Errors

A job that raises is over; the others go on. `jobs.errors` keeps the last ten, the newest last, each with `key` and `message` (cut at 160 bytes, also in the middle of a name: for a [[Report|Report]] use `onError` or `DebugLines`), and `kind = "yield"` for the mistakes with `yield`;
`jobs.errorCount` counts them all. The same text goes to the game's error handler once, and at most fifty different ones. Wrong arguments of `New`, `Run` and `yield` raise in your line.

## What to know

- `fn` may have ended when `Run` returns. Inside another job, `Run` never runs anything at once.
- A job that never ends keeps its part of every frame. `DebugLines` shows it by its slices.
- `coroutine.yield()` works inside a job too, but it gives way at each call.
- `yield()` with room takes about 0.2 millionths of a second, and coming back in another frame 5, measured in Lua 5.1 on a computer and not in the game.

## What is promised

From `v0.5.0`, in the sense of [[Versions and Compatibility|Versions-and-Compatibility#what-is-promised]]:

| | |
|---|---|
| Functions | `New`, `Run`, `Cancel`, `Waiting`, `Count`, `SetPaused`, `SetMaxMs`, `DebugLines`, with their arguments and what they return; `yield`; `Cancel` and `Waiting` of a handle |
| Options | of `New`: `hold`, `maxMs`, `onError`, `cleanError`, `quietErrors`, `onMeasure`; of `Run`: `priority`, `combat`, `group` |
| Fields you may read | `jobs.errorCount` and `jobs.errors`, whose entries have `key`, `message` and `kind` |
| Fixed words | `"yield"`, the `kind` of a mistake with `yield` |
| Not promised | every other field of the jobs, of a handle and of the library; the numbers of the limit; the words of `DebugLines` and of the messages; how many errors are kept, and how long a text |

`maxMs`, `SetMaxMs`, `group` and `SetPaused` are promised from `v0.6.0`: they need `MINOR` 2 of the module, so embed that version or a newer one.

## Another library

[LibAsync](https://github.com/Nnoggie/LibAsync) does this too and is used by known addons. Its licence is GPL-2.0, so check that your addon can include it; its limit is of each
addon, not shared.

## What is not known

Seen on WoW Forever with one client (2026-12-27), where every check of the module passed:

- 0.4 s of work in one go made a frame of 409 ms; the same work in slices, 15 ms, against 8 ms with no work;
- two addons with a second of work each had the same time, and no frame held *Jobs* for more than 4.2 ms;
- **no frame was counted during a loading screen**: a job begun at `ADDON_LOADED` does its first slice at once and goes on in the world;
- `yield` inside a `pcall` raises, as said [above](#pcall-and-yield).

Seen in the same way on 2026-12-29, with `v0.6.0`:

- an addon with `maxMs = 1` took 1.0 ms of a frame on average and 1.3 at most, and another one had the rest; with 2 it took 2.1;
- in a fight, 200 waiting jobs cost a frame 0.014 ms on average, and all of them worked in the first frame after it; a job with `combat` kept to the limit of the fight;
- the jobs of a paused group did not work, and the module did nothing;
- when the group went on, its 200 jobs worked in their order, and the one that had begun ended (2027-01-01, `v0.7.1`).

Not checked: a slow computer, several real addons together, a raid.
