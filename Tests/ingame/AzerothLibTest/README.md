# AzerothLibTest

The test addon of AzerothLib: it checks in the game what the offline tests only show on a mock client. For the development of the
library; never distributed. Its report holds no names of characters, realms, guilds or accounts, so it can be pasted in public.

**What the owner runs is [one page, M6](../../../docs/checklists/M6.md): one command, `/aztest go`, then a while of play.** What each line answers is in the checklists of [M1](../../../docs/checklists/M1.md)
(*Bus*, *Comm*, *Timers*), [M2](../../../docs/checklists/M2.md) (*Safe*, *Client*, *Report*), [M3](../../../docs/checklists/M3.md) (*Store*),
[M4](../../../docs/checklists/M4.md) (*Jobs*, *Comm*, the texts of other players) and [M5](../../../docs/checklists/M5.md) (letters and languages).

## Build and install

It needs Python 3 and, the first time, the internet (for Ace3 r1403). From the root of the repository:

```
python tools/build_test_addon.py
```

It prints the two folders it built: `build/AzerothLibTest`, and `build/AzerothLibExample`, the
[example addon](../../../docs/wiki/Example-Addon.md), which the same command makes. Copy the folders into `Interface/AddOns` of the game client, or name that
`AddOns` folder as the argument and the script writes them there:

```
python tools/build_test_addon.py <path to Interface/AddOns>
```

The TOC files of the addon name the interface of WoW Forever. **For another client, retail or Classic, give its number**, or
that client calls the addon out of date. In its game, `/dump select(4, GetBuildInfo())` prints it; then:

```
python tools/build_test_addon.py --interface <number> <path to Interface/AddOns>
```

The number goes into the built copy only, next to that of Forever. It changes with the patches of the game.

Then start the game, or `/reload` if it runs. The chat says `AzLibTest: loaded: /aztest`. For the checks with a second player,
they install it too.

## The whole session: `/aztest go`

Everything one client can check, over the starts it needs. It is [`/aztest session`](#checks-over-several-starts) with the parts of `Go.lua`:

| Part | What it does |
|---|---|
| `whole` | `/aztest all` with its fight, without the window. A `/reload` in the middle makes it begin again, three times at most |
| `example` | the [example addon](../../../docs/wiki/Example-Addon.md): it is on, it finds its diary again after a `/reload` and a login, its report has no error |
| `again` | `/aztest m2` after a `/reload`; the text that *Report* made is saved, if no name of the player was found in it |
| `cut` | a long message leaves while the player types `/reload`; after it a short one must arrive whole, once |
| `errors` | the errors of the library that reached the game's handler, and those of the test addon |

It opens no window, and says one line `NEXT:` at a time; typed again it only repeats that line. **When the checks are finished the owner plays**, and `Play.lua` goes on by itself until `/aztest reset`:
at each exit it asks the example addon for its report with its own command and saves it (the last 12), it runs `/aztest m2` once in each kind of instance and after a boss,
and after each change of map it checks that *Client* did not tell a player in a guild that there is none (kept as `loading`, with what came at the loading screen).
Its line `NEXT:` says what is still missing: a loading screen, or minutes until half an hour with the example addon on.

`Meter.lua` measures the frames meanwhile (kept as `meter`, the last 12 starts): how many took over 20, 50, 100 and 250 ms, away from and near a loading screen, in a fight, in an instance, and the longest.
In a frame it only adds to numbers: no table and no text is made. Of the two addons it keeps what the client's `C_AddOnProfiler` says, and after each frame over 50 ms how much of it they had in the frame before.
A module's own frames and timers count to the addon whose copy is in use, here the example, which loads first. Where the client has no profiler, the entry points of the two addons are timed instead: the handlers
of the test addon, the events of the example and the scripts of the modules' frames. What a module does from a timer of its own, before it tells anybody, is not seen then.
While `go` or the play lasts, an error handler is put in front of the game's: it keeps the errors that name a file of AzerothLib, without names (the first 20), and passes every one on.

After the game is closed, this reads the file:

```
python -I -X utf8 tools/read_game_report.py "<the folder of the game>"
```

## Everything in one start: `/aztest all`

Out of combat, with a character in a guild: `/aztest all`, then fight anything for a few seconds. It runs, one after the other,
`/aztest check`, `/aztest m2` and `/aztest solo`, records the fight, runs `/aztest m2` once more, and after about 6 minutes
opens one window with everything. `/aztest all report` shows it again.

## Where a report goes

Each report of `go`, `all`, `solo`, `check`, `report`, `m2`, `session` and `hands` is kept in the saved variable `AzerothLibTestDB`, with the build of the
client and the seconds since the addon loaded: the latest of each and the one before. The chat says `report ready: …` with its
counts and its bytes. **The next `/reload` or logout writes it to disk**, in the folder of the game:
`WTF\Account\<your account's folder>\SavedVariables\AzerothLibTest.lua`. Nothing of `/aztest m2 text`, which may hold names,
is saved by that command; `/aztest go` saves that text, as `made`, when it was searched for the player's names and none was found.

The window is the second way: select all (`Ctrl+A`), copy (`Ctrl+C`), paste it where you keep the results. It writes the sign
`|` twice, so that the client shows it instead of reading a code; the saved file holds it once. If the box holds less than it
was given, or fails, the chat says so. A frame after the box was given its text, what it holds, its size and whether it is
visible are saved with the report, as `window`: an empty window can then be explained from the file.

**Errors.** The client hides Lua errors by default. What the addon's own code raises (commands, timers, events, the window) is
caught, said once in the chat as `an error of the test addon`, and kept without names in the saved variable, under `errors`
(the last 20), and at the end of the reports made afterwards. The game's error handler is not touched, but by `/aztest go`. With the other commands, errors in the library
itself show only with `/console scriptErrors 1`.

## The commands

| Command | What it does |
|---|---|
| `/aztest check` | the checks of *Bus*, *Timers* and *Comm* inside this client; holds the game for half a second, on purpose; nothing is sent |
| `/aztest solo` | the messages, sent to your guild: the client gives them back, and length and checksum are compared with what left |
| `/aztest report` | the window of `check` and `solo` (and of the checks with a second player); after a fight, the combat lines are filled in |

`/aztest solo` sends six single pieces around 255 bytes; 1, 5 and 20 KB of the three priorities with *Comm* and then with
AceComm-3.0, each read by both libraries; two long messages at once with each (AceComm can lose them: how many arrive is a
fact of the report, [ADR 0001](../../../docs/adr/0001-independent-modules-next-to-ace3.md)); one replaced
and one cancelled; a whisper to yourself; the first pieces of a message that never ends, which *Comm* must forget after its
`timeout` of 120 s; and, if you are in a group, one message to it. It says in the chat what it is doing. It gives up after 10 s
when nothing comes back, and sends nothing when you are in no guild. A `/reload` stops it and forgets its results.

A line says `[passed]`, `[failed]`, `[not run]` or `[fact]`, with what was observed. `[failed]` on a line about the client means
the client does not do what the library's documents say: that is a result too.

## With a second player

Optional: what these show and one client cannot is in [the checklist of M1](../../../docs/checklists/M1.md#only-with-a-second-player).
On the **other** client, type `/aztest listen`: without it, that client answers nothing. On the **sending** client:

| Command | What it sends |
|---|---|
| `/aztest send <where>` | 1 KB (`ALERT`), 5 KB (`NORMAL`), 20 KB (`BULK`), one after the other |
| `/aztest two <where>` | 20 KB `BULK` and 5 KB `ALERT` at once |
| `/aztest queue <where>` | four messages of 5 KB: one is replaced and one cancelled while they wait |
| `/aztest probe <where>` | single pieces of 245 to 256 bytes, to find what the limit of 255 counts |

`<where>` is `party`, `guild`, `raid`, or `whisper <name>` (the name may hold spaces). Wait about a minute, then `/aztest report`
on **both** clients: the sender's says what arrived, the receiver's what it saw.

- **AceComm-3.0 on one side:** `/aztest use ace` on that client (`/aztest use comm` to go back). `queue` needs `comm`. When the
  sender uses AceComm, `two` may fail: its two messages can mix, the defect Comm avoids.
- **A `/reload` or a logout in the middle of a message:** start `send`, then reload or log out while the 20 KB message leaves
  (it takes more than a minute). Look at the counters in the **other** client's report: the unfinished message, and `expired` two
  minutes after its last piece, or up to 15 seconds later. A client that reloads or logs out forgets its results, and `/aztest listen` must be typed again.
- `/aztest reset` forgets the results, but not the counters of Comm: a `/reload` clears those, and so does `/aztest use comm`
  after `use ace`. Only the reports are saved between sessions: nothing of them is read back by the addon.

## Safe, Client and Report

A part of its own, with its own command and its own report; `/aztest all` shows it under the other one.

| Command | What it does |
|---|---|
| `/aztest m2` | runs the checks of the three modules, and of what *Bus* and *Timers* gained with them, and, after 3 s, shows their report. Type it also during a fight (no window then), and again after it |
| `/aztest m2 text` | after `/aztest m2`: a report made by the module *Report* from invented lines and your names, to **search for your names on your computer. Never paste it in public** |

From the moment it loads, and without a command, it records in memory the form of what the client answers about your character, the
events of combat and restrictions, and what is restricted then; a `/reload` forgets all of it. Its lines say `module:` when they
check what the library promises and `client:` when they say what the client does.

## Checks over several starts

Some questions need a `/reload` or a login in the middle: what comes back from the saved files, for example.

| Command | What it does |
|---|---|
| `/aztest session` | starts these checks, out of combat. **Type it once, then do what the line `NEXT:` in the chat says**: `/reload`, or log out and in. After each start the addon goes on by itself, and at the end shows the report |
| `/aztest session report` | what is known so far |
| `/aztest store`, `/aztest jobs`, `/aztest comm`, `/aztest texts`, `/aztest letters` | the same for one part only, by its key: for what must be run again |
| `/aztest limit` | optional: the limit of one addon of *Jobs*, a group of jobs that stops and goes on, and 200 jobs that wait. Ten seconds out of combat, then one fight; no `/reload`. [What to do](../../../docs/checklists/M6-jobs.md) |
| `/aztest hands` | optional: the game ended by force, and a file that cannot be read. [M3](../../../docs/checklists/M3.md) says what to do |
| `/aztest reset` | also forgets these checks, and empties their variables |

What is known, and what comes next, is in `AzerothLibTestDB.run`, saved at each exit. A `/reload` too early only makes one more start necessary. The invented data of
*Store* is in variables of its own, emptied at the end. Values that may spoil a file are only in the file of the character, which holds no report.
The checks of *Jobs* hold the game for half a second at the command, on purpose, and are in the same `/reload` and login.

Two errors are raised on purpose: with `/console scriptErrors 1` a window says `on purpose: the answer to a message raises` at the command, and `on purpose: a step of the checks of Store` after the first `/reload`.

### A new part of the session

A module that needs a `/reload` or a login adds a **part**, in a file of its own, and changes no other part. The starts are the same for all: a new part costs the
player nothing when two `/reload`, one login and one more `/reload` are enough for it.

1. Write `M4Parcels.lua` (the name is yours), and add it to both TOC files after `Session.lua`, with its saved variables if it needs them.
2. Call `ns.session.add` once:

```lua
local _, ns = ...
local session = ns.session
local STAYS = "module: the work goes on after a /reload"

session.add({
	key = "parcels",                   -- also its command, /aztest parcels, which runs it alone
	title = "Parcels",
	titles = { STAYS },                -- every line it may write, in order: one never written says [not run]
	begin = function(state, done)      -- at the command. Call done() when ready, also later
		state.starts = 0
		done()
	end,
	loaded = function(state) state.starts = state.starts + 1 end,      -- at ADDON_LOADED of each later start; nothing slow
	arrived = function(state, how) end,                                -- at PLAYER_ENTERING_WORLD: "reload" or "login"
	work = function(state, done)                                       -- 3 s after it, out of combat. Call done()
		session.check(state, STAYS, state.starts == 1, "1 start", state.starts .. " start(s)")
		done()
	end,
	leaving = function(state, event) end,                              -- at PLAYER_LOGOUT and ADDONS_UNLOADING
	needs = function(state) return state.starts == 0 and "any" or nil end,      -- "reload", "login", "any"; nil: finished
	over = function(state) end,                                        -- once, at the end: empty your variables
})
```

- Only `key`, `title`, `begin` and `needs` are required. `limit` is how many seconds `begin` or `work` may take (120).
- **`state` is saved**: a table of yours, with nothing in it that a file cannot hold. Do not use its fields `lines`, `begun` and `done`.
- `session.check(state, title, ok, expected, came)`, `session.fact(state, title, value)`, `session.skip(state, title, why)` write a line; a failure is not taken back
  by a later start. **No names in them**: use `ns.m2.outline(text)` for a text of the client or of an error.
- `work` runs again at every start until `needs` says `nil`. After a `/reload` too early `begin` may run twice.
- A part that raises or never calls `done` gets a `[failed]` line, and the others go on. `optional = true` keeps it out of `/aztest session` and `/aztest go`, `guided = true` only out of the first.
  `limit = false`: it may wait for the player as long as it takes. A fight that is on when `begin` or `work` is due ends first.
- `session.tell(text)` says a line `NEXT:` while the part works.
- The function `computer` in `Tests/test_ingame.lua` plays a whole session, with the files written and read again as text.

## Safety

It sends only when you type a command, in what that command begins (`/aztest go` goes on over the starts), or, after `/aztest listen`, as a short answer to a test message (at most 30 a minute).
`/aztest listen off` stops. `/aztest go` sends about 180 KB in all, over some minutes; in the play after it, one short message for each `/aztest m2` it runs. `/aztest solo`, and so `/aztest all`, sends about 110 KB of test messages to your guild, at the
pace ChatThrottleLib and the client allow, under prefixes of its own: nobody sees them, and the clients of others ignore them. `/aztest m2` sends one short message, under a prefix of its own, on the addon channel of your guild
and of your group, which nobody sees. No report holds what others send: of a test message of M1 it keeps numbers only, of a sender
of the message of `/aztest m2` or of a link in a system message, the form (letters written as `A` and `a`). Somebody who reads your
guild's addon messages could forge an answer and make your report wrong; they can make the addon do nothing else.

For its checks it raises a few errors on purpose, which it catches itself, and during a fight it tries to show an empty, hidden
frame of its own, which the game refuses: it may say that an action of the addon was blocked.
