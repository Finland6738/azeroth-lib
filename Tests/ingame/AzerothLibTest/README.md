# AzerothLibTest

The test addon of AzerothLib: it checks in the game what the offline tests only show on a mock client. For the development of the
library; never distributed. Its report holds no names of characters, realms, guilds or accounts, so it can be pasted in public.

The lines to run before a release, in order: the checklists of [M1](../../../docs/checklists/M1.md) (*Bus*, *Comm*, *Timers*)
and [M2](../../../docs/checklists/M2.md) (*Safe*, *Client*, *Report*).

## Build and install

It needs Python 3 and, the first time, the internet (for Ace3 r1403). From the root of the repository:

```
python tools/build_test_addon.py
```

It prints the folder it built, `build/AzerothLibTest`. Copy that folder into `Interface/AddOns` of the game client, or name that
`AddOns` folder as the argument and the script writes it there:

```
python tools/build_test_addon.py <path to Interface/AddOns>
```

The TOC files of the addon name the interface of WoW Forever. **For another client, retail or Classic, give its number**, or
that client calls the addon out of date. In its game, `/dump select(4, GetBuildInfo())` prints it; then:

```
python tools/build_test_addon.py --interface <number> <path to Interface/AddOns>
```

The number goes into the built copy only, next to that of Forever. It changes with the patches of the game.

Then start the game, or `/reload` if it runs. The chat says `AzLibTest: loaded: /aztest`. For the checks with two clients, install
it on both.

## One client

1. `/aztest check`. It takes a few seconds and holds the game for half a second, on purpose. Nothing is sent. A window opens with
   the report.
2. Fight anything, then `/aztest report`: the combat lines are filled in.
3. Select all (`Ctrl+A`), copy (`Ctrl+C`), paste it where you keep the results.

A line says `[passed]`, `[failed]` or `[not run]`, with what was observed. `[failed]` on a line about the client means the client
does not do what the library's documents say: that is a result too.

## Two clients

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
  sender uses AceComm, `two` is expected to fail: that is the defect Comm avoids.
- **A `/reload` or a logout in the middle of a message:** start `send`, then reload or log out while the 20 KB message leaves
  (about half a minute). Look at the counters in the **other** client's report: the unfinished message, and `expired` two
  minutes after its last piece, or up to 15 seconds later. A client that reloads or logs out forgets its results, and `/aztest listen` must be typed again.
- `/aztest reset` forgets the results, but not the counters of Comm: a `/reload` clears those, and so does `/aztest use comm`
  after `use ace`. Nothing is saved between sessions.

## Safe, Client and Report

A part of its own, with its own command and its own report; the lines above do not change.

| Command | What it does |
|---|---|
| `/aztest m2` | runs the checks of the three modules and, after 3 s, shows their report. Type it also during a fight (no window then), and again after it |
| `/aztest m2 text` | after `/aztest m2`: a report made by the module *Report* from invented lines and your names, to **search for your names on your computer. Never paste it in public** |

From the moment it loads, and without a command, it records in memory the form of what the client answers about your character, the
events of combat and restrictions, and what is restricted then; a `/reload` forgets all of it. Its lines say `module:` when they
check what the library promises and `client:` when they say what the client does.

## Safety

It sends only when you type a command, or, after `/aztest listen`, as a short answer to a test message (at most 30 a minute).
`/aztest listen off` stops. `/aztest m2` sends one short message, under a prefix of its own, on the addon channel of your guild
and of your group, which nobody sees. No report holds what others send: of a test message of M1 it keeps numbers only, of a sender
of the message of `/aztest m2` or of a link in a system message, the form (letters written as `A` and `a`). Somebody who reads your
guild's addon messages could forge an answer and make your report wrong; they can make the addon do nothing else.

For its checks it raises a few errors on purpose, which it catches itself, and during a fight it tries to show an empty, hidden
frame of its own, which the game refuses: it may say that an action of the addon was blocked.
