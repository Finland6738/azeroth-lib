# Example addon

**AzerothLib Example** is a small, whole addon that uses all eight modules, made to be read from top to bottom and copied. It keeps a diary of
your character, a page for each day: minutes in the game, levels, deaths, fights and the seconds spent in them, places and dungeons. It tells
the other copies of itself in your guild which version you have. Its licence is MIT: take it and change it.

The code is in [Examples/AzerothLibExample](https://github.com/Finland6738/azeroth-lib/tree/main/Examples/AzerothLibExample).

> Its tests run on a mock client, like those of the modules. It ran on WoW Forever on 2026-12-27 with no error, with one client. It uses *Store* and *Jobs*, which are not in a release.

## Try it

From the root of the [repository](https://github.com/Finland6738/azeroth-lib), with Python 3 and, the first time, the internet:

```
python tools/build_test_addon.py
```

Copy the folder `build/AzerothLibExample` into `Interface/AddOns` of your client. (`build/AzerothLibTest`, built by the same command, is the
test addon of the library: you do not need it.) For a client that is not WoW Forever, add `--interface` and its number:
`/dump select(4, GetBuildInfo())` prints it.

| Command | What it does |
|---|---|
| `/azexample` | today's page |
| `/azexample all` | all the days together |
| `/azexample guild` | your version, and who else in the guild was heard since the addon loaded (a login or a `/reload`) |
| `/azexample report` | a window with a report to copy, without names |

By itself it writes nothing in your chat and shows nothing.

## How it is put together

```mermaid
flowchart LR
  game[The game] --> Watch
  others[Other copies] --> Guild
  typed[/azexample/] --> Commands
  Watch -->|bus| Diary
  Diary --> Summary
  Summary --> Commands
  Commands --> Window
```

**Everything that comes from outside goes onto the bus:** the events of the game, the changes that *Client* tells, a message that arrives, the
word you type. The work is done by the listeners, by timers and by jobs, and these three give their errors to one function. So an error there
stops nothing else and ends in the report; so does one in a function given to *Comm*. An error while the files load or in a plain frame script goes to the
game's error handler only: that is why those here do as little as they can.

## The files, in the order they load

### The `.toc` and `embeds.xml`

[AzerothLibExample.toc](https://github.com/Finland6738/azeroth-lib/blob/main/Examples/AzerothLibExample/AzerothLibExample.toc) declares one saved
variable and lists the files. `AzerothLibExample_Camelot.toc` is the same file under the name WoW Forever looks for first.
[embeds.xml](https://github.com/Finland6738/azeroth-lib/blob/main/Examples/AzerothLibExample/embeds.xml) is the one of
[[Installation|Installation#load-the-modules]]: LibStub, ChatThrottleLib, then the modules.

### Core.lua: what the others share

[Core.lua](https://github.com/Finland6738/azeroth-lib/blob/main/Examples/AzerothLibExample/Core.lua) makes the [[report|Report]], the
[[bus|Bus]], the [[timers|Timers]] and the [[jobs|Jobs]] of the addon.

- The report gets a **function** for the names to hide: a surname that comes late, or a player heard later, is hidden too.
  [`Client.Names`](https://github.com/Finland6738/azeroth-lib/wiki/Client#names-to-hide) gives your own; the other files add the names they learn with `ns.hide`.
- One `onError` for the three, and for *Comm* in Guild.lua. The bus gets the list of its event names, so that a mistyped one is recorded and not silent.
- `ns` is the table the client gives to the files of one addon. It holds the few things they share: the addon writes no global but its saved
  variable, its command and its two named frames.

### Watch.lua: what happens

[Watch.lua](https://github.com/Finland6738/azeroth-lib/blob/main/Examples/AzerothLibExample/Watch.lua) turns the game into events of the bus
(`PLACE`, `LEVEL`, `DEATH`, `FIGHT`, `MINUTE`). It writes nothing and shows nothing.

- At `ADDON_LOADED` it says `LOADED` first, then asks [[Client|Client]] to tell the changes: the listeners need the saved data.
- What it asks the client, it asks through [[Safe|Safe]]: a zone that is missing or secret gives `nil`, and the line is not written.
- The fights come from `Client.Listen`, which also tells a fight that was going on at a `/reload`.
- One [repetition](https://github.com/Finland6738/azeroth-lib/wiki/Timers#repetitions), each minute, counts the time in the game.

### Diary.lua: the saved data

[Diary.lua](https://github.com/Finland6738/azeroth-lib/blob/main/Examples/AzerothLibExample/Diary.lua) is the only file that touches the saved
variable, with [[Store|Store]].

- **Schema 2, and one step.** Its first shape kept the places of a day as a list, the second as a set. A released step is never changed: a
  third shape would add `STEPS[3]`.
- It opens at `ADDON_LOADED`, fills the one key that is always there, and works on `store.data` only. Newer data is then a copy that is never saved.
- **The pages are under the key of the character**, from [[Client|Client#keys]]. While the key is not known nothing is written, and when it
  comes the diary says `KNOWN`, so that Watch says again where you are. The name alone, such as `Anna-`, waits 10 seconds for a surname, so
  that the diary of one character is not split in two.
- *Fill* looks after the keys that are known beforehand. Under keys that are not, such as a date, the addon looks itself, and keeps with
  `SetAside`, with its whole path, what stood in the way.
- A file that only grows becomes a problem: it keeps 365 pages of a character.

### Summary.lua: the totals

[Summary.lua](https://github.com/Finland6738/azeroth-lib/blob/main/Examples/AzerothLibExample/Summary.lua) adds pages together. One page is done
at once; all of them are a [[job|Jobs]], one page for each unit, so that no frame waits and nothing is counted in a fight.

- The list of the dates is made in one unit, and each page is read again when its turn comes: [the diary changes meanwhile](https://github.com/Finland6738/azeroth-lib/wiki/Jobs#what-changes-while-a-job-waits).
- **Measure before you reach for Jobs.** A few hundred pages are a few milliseconds; here the module is shown on work that grows with the file.

### Guild.lua: the versions

[Guild.lua](https://github.com/Finland6738/azeroth-lib/blob/main/Examples/AzerothLibExample/Guild.lua) is the only file that sends, with
[[Comm|Comm]]. Addon messages are seen by no player.

- **Few messages, and no loop.** A `hello` once for each load of the interface, and one more to a new guild if you change. A `hello` of another
  is answered with `here`, which nobody answers. An answer leaves after 10 seconds and at most once a minute: everybody who asked meanwhile
  gets that one.
- **Think how your messages grow with your users.** Each copy online answers a newcomer: with 50 of them in a guild, one login makes 50 short
  messages. An addon that thousands run should answer less often.
- A delay with [`Within`](https://github.com/Finland6738/azeroth-lib/wiki/Timers#one-call-for-many), then
  [`AfterCombat`](https://github.com/Finland6738/azeroth-lib/wiki/Timers#the-end-of-combat): a version can wait for the end of a fight. The two have
  different keys, because a key is one for all the functions of the timers.
- A closed chat is asked about with `Client.Restricted("chat")`, and asked again later.
- **What arrives is not trusted:** the distribution, the word, and the form and length of the version are checked. A version must start with a
  number, so that another player cannot put a name in your report. `maxBytes` and `maxStreams` bound what a long message can make you keep.
- The names of the senders stay in memory. Nothing of another player is saved, and the report shows only how many have each version.

### Window.lua: the text to copy

[Window.lua](https://github.com/Finland6738/azeroth-lib/blob/main/Examples/AzerothLibExample/Window.lua) is a frame with a box, made the first
time it is asked for. In a box, as in the chat, `|` starts a code of the client: the text is shown [with each one doubled](https://github.com/Finland6738/azeroth-lib/wiki/Report#showing-the-report).
It takes the keyboard only when you have just asked: a window that opens at the end of a fight must not catch the keys that move you, and a
fight that starts takes the keyboard back.

### Commands.lua: the words

[Commands.lua](https://github.com/Finland6738/azeroth-lib/blob/main/Examples/AzerothLibExample/Commands.lua) is the only file that writes in the
chat, and only when asked.

- The report waits for the end of a fight with `AfterCombat`: making it takes some milliseconds.
- When the data is read-only (`store.readOnly`) it says so before every answer. **Your addon should say it at the login**, as
  [[Store|Store]] shows: this example stays quiet unless asked.

## Make it yours

Copy `build/AzerothLibExample`, the built folder: it is a whole addon, with LibStub, ChatThrottleLib and the modules in `Libs/`, which the folder in
the repository does not have. Give it your name, and change what must be your own, or two addons would meet:

| Change | Where |
|---|---|
| the name of the folder and of the two `.toc` files, `## Title`, `## Author` | the folder |
| the saved variable `AzerothLibExampleDB` | both `.toc` files and `Diary.lua` |
| the prefix `AzLibExample`, at most 16 characters | `Guild.lua` |
| `/azexample`, `SLASH_AZEXAMPLE1` and `SlashCmdList.AZEXAMPLE` | `Commands.lua` |
| the frame names `AzerothLibExampleWindow` and `AzerothLibExampleScroll` | `Window.lua` |
| the words the player reads: the chat prefix, the help | `Core.lua`, `Commands.lua` |

Your saved data is new: give `Store:Open` `schema = 1` and `steps = { function() end }`. The second step of the example brings an old shape of
its own up to date, which your addon never had.

**Keep the copied `Libs/` until a release has *Store* and *Jobs*:** the tag `v0.1.0` does not hold them, and its *Client* and *Timers* are older
than the example needs. From then on, take the modules from a [tag](https://github.com/Finland6738/azeroth-lib/tags) with your packager, as in
[[Installation|Installation]], keep only those you use, and take LibStub and ChatThrottleLib as your other externals.

Next: the page of each module, starting from [[Bus|Bus]]; how they are built, in
[How the modules are built](https://github.com/Finland6738/azeroth-lib/blob/main/docs/STRUCTURE.md).
