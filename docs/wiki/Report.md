# Report

`AzerothLib-Report-1.0` keeps **the last errors** of your addon, with their count, and **a short log**, and makes from them a report in
plain text **that a player can post in public**. It shows no window: the text goes to your addon.

```lua
local Report = LibStub("AzerothLib-Report-1.0")

local report = Report:New("MyAddon", { version = "1.4.0" })
report:Log("login")
report:Add("Settings", function() return { "sound = on" } end)

local text = report:Text()      -- put it where the player can copy it
```

```
MyAddon 1.4.0
client 1.60.1, build 71619, interface 16001

== Errors: 1 different, 2 in all ==
x2 from 12 s to 31 s: Interface/AddOns/MyAddon/Core.lua:40: <name 1> did not answer
    [Interface/AddOns/MyAddon/Core.lua]:40: in function <Interface/AddOns/MyAddon/Core.lua:38>

== Settings ==
sound = on

== Log ==
[3 s] login
```

> Checked on WoW Forever with one client: see [What is not known](#what-is-not-known). **Its names are fixed only from `v0.2.0`**:
> until then they may change. The rules, and their reasons, are in
> [ADR 0008](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0008-a-report-that-can-be-posted-in-public.md).

## What a report does not hold

- The name of the game account and of the user of the computer, **in a path**.
- Any path outside the addons' folder.
- The names of characters, realms and guilds **that you give it**.
- BattleTags, player GUIDs, and the names inside links to players and inside the codes the game draws as Battle.net names.

**It cannot promise more.** The module reads text; it does not know who anybody is. These stay in a report:

- **a name you did not give it**, in a free text: another player in a line of chat, or the account or the user of the computer outside a path;
- another way of writing a name you gave: a nickname, a short form, an accented or other non-ASCII letter in another case, a name glued to
  other letters (`AnnaFrame`), a name of one letter;
- a part of a path without a slash, a relative path outside the addons' folder that does not go through `WTF/Account`, and a path such as
  `/My Games/x` whose first folder has a space;
- anything private that is no name: what a player wrote, a note, an amount. **Do not log it.**

Between losing a word and showing a name, the module loses the word.

## Functions

`Report:New(name, opts)` gives the report of your addon. Keep it: the others are called on it, with a colon. **No function raises**,
whatever you give it.

| Call | Returns |
|---|---|
| `report:Error(err, stack)` | how many times this error has come; `stack` is optional |
| `report:Log(text)` | nothing |
| `report:Add(title, fn)` | `true`; `false` for a wrong title or function |
| `report:Count()` | how many different errors are kept, and how many came in all |
| `report:Errors()` | the errors kept, [as a list](#the-errors-as-a-list), without paths and names |
| `report:Clean(text)` | the text without paths and names |
| `report:Text()` | the report |

| Option | Default | |
|---|---|---|
| `version` | none | the version of your addon |
| `names` | none | the names to hide: see below |
| `keep` | none | words that are no name in the place of a realm: [see below](#a-word-of-yours-for-no-realm) |
| `maxErrors` | 10 | different errors kept, up to 100 |
| `maxLines` | 100 | lines of the log, up to 1000; 0 for no log |
| `maxBytes` | 30000 | bytes of the whole report, 1000 to 200000 |

## Names

Give a list, or better a **function that gives one**: it is asked each time a report is made, so a realm that comes late is hidden too.

```lua
local Client = LibStub("AzerothLib-Client-1.0")

local function names()
    local list = {}
    local function add(name) list[#list + 1] = name end      -- adding nil adds nothing
    add((Client.Name()))                                     -- parentheses: the first result only
    add((Client.Surname()))
    local realm, written = Client.Realm()
    if realm then add(realm) add(written) end                -- else the second result is "wait" or "none"
    local ok, spaced = pcall(GetRealmName)                   -- the realm with its spaces, which Client does not give
    if ok then add(spaced) end
    local guild, _, guildRealm = Client.Guild()
    if guild then add(guild) add(guildRealm) end
    -- and every other character, realm and guild your addon knows: your roster, your saved data
    return list
end

local report = LibStub("AzerothLib-Report-1.0"):New("MyAddon", { names = names })
```

- **A function that raises, or returns no table, withholds the whole report**: without your list it would look clean and not be. The report
  then says why: `the function gave no list`, for example. Return `{}` when you have no name yet.
- **Before the login is over** `Client` says `"wait"` for a surname, though the client may give it already. If your report can be asked that early, add
  the plain answers of the client too: `Safe.Get("UnitName", "player")`, both results.
- A set `{ [name] = true }` works too.
- `Name-Realm` and `Realm/Guild` are cut in their parts. Each is found in any case of its ASCII letters, also without spaces and apostrophes.
  **Not the other way round:** a realm you give without spaces is not found where it is written with them.
  The words of a name with spaces are found on their own when they start with a capital.
- A name is found where no letter follows it: `Anna` is found in `Anna's`, not in `Annamaria`.
- A word written next to a name, like a surname or a realm, goes with it; so does the word before it when a hyphen joins them, like another
  player's name before your realm.
- **A name that is a common word is hidden everywhere.**
- **At most 20,000 names.** A longer list withholds the report, which says so. So many take more than half a second on a computer. An entry of more than 500 bytes is no name and is not looked for.
- Each name becomes `<name 1>`, `<name 2>`, ...: the same name has the same number in one report.

**Pass your texts as they are.** The report cleans everything itself; a text you cleaned on your own has numbers of its own.

### A word of yours for "no realm"

If your keys hold a word where there is no realm, such as `Anna-Forever` or `Forever/The Lamps`, and you give those keys as names, that word would be hidden
everywhere. Say that it is no name:

```lua
local keys = { ["Anna-Forever"] = {}, ["Zoe-Forever"] = {} }      -- your saved data
local function savedNames()
    local list = {}
    for key in pairs(keys) do list[#list + 1] = key end
    return list
end
local report = LibStub("AzerothLib-Report-1.0"):New("MyAddon", { names = savedNames, keep = { "Forever" } })
print(report:Clean("WoW Forever: Anna is here"))      -- WoW Forever: <name 1> is here
```

The word stays only because it is at the place of the realm: after the last `-`, or before the first `/`. A character or a guild with that name, given
on its own, is hidden. The name of another player before it is hidden too: `Carl-Forever` becomes `<name 1>-Forever`.

### Ids that look like a BattleTag

`quest#55012` becomes `<battletag>`: nothing tells it from the BattleTag of a player with that name, and in doubt the report hides. There is no option
against it. Write `quest 55012` or `quest:55012`.

## Errors

**The module does not replace the game's error handler** and listens to no event. Pass it your errors:

```lua
local report = LibStub("AzerothLib-Report-1.0"):New("MyAddon")
-- Bus and Timers call it while the stack is still there; Jobs gives the stack of the job
local function onError(err, _, stack) report:Error(err, stack or debugstack and debugstack()) end

-- the errors of your listeners, timers and jobs
local bus = LibStub("AzerothLib-Bus-1.0"):New("MyAddon", { onError = onError })
local timers = LibStub("AzerothLib-Timers-1.0"):New("MyAddon", { onError = onError })
local jobs = LibStub("AzerothLib-Jobs-1.0"):New("MyAddon", { onError = onError })

-- and of a call of your own
xpcall(function() error("boom") end, onError)
```

If you also want the errors the game raises in your files, you can wrap its handler yourself:

```lua
local report = LibStub("AzerothLib-Report-1.0"):New("MyAddon")

if seterrorhandler then
    local previous = geterrorhandler()
    seterrorhandler(function(err, ...)
        local secret = issecretvalue and issecretvalue(err)      -- a secret cannot be searched
        if not secret and type(err) == "string" and err:find("AddOns/MyAddon/", 1, true) then
            report:Error(err, debugstack and debugstack())
        end
        return previous(err, ...)
    end)
end
```

Think twice: other addons wrap it too, and a wrapper may make the client name **your** addon for work that is not yours.

- The same text counts once, with its number and the times of the first and of the last, in seconds since `New`.
- A secret error is counted as `<secret>`: its text is not read.
- Pass a stack, not `debuglocals`: the values of variables are what a public text should not hold.

### The errors as a list

For a window or a chat command of your own, `report:Errors()` gives the errors kept, the latest first, cleaned as in the report:

```lua
local report = LibStub("AzerothLib-Report-1.0"):New("MyAddon")
report:Error("did not answer")
for _, e in ipairs(report:Errors()) do print(e.count .. "x " .. e.message:gsub("|", "||")) end
```

Each entry has `message`, `count`, `first` and `last` (what `GetTime` said, or `nil`) and `stack` (or `nil`). A name has the same number in the whole list. The
table is yours to change. When your `names` cannot be had, the texts are `<withheld>`.

## Log

`report:Log(text)` keeps the last lines, without levels. It costs very little and makes nothing when the report is never asked. It takes one
text: build the line yourself, and only if the building is cheap.

## Sections

```lua
local report = LibStub("AzerothLib-Report-1.0"):New("MyAddon")
local bus = LibStub("AzerothLib-Bus-1.0"):New("MyAddon")

report:Add("Events", function() return bus:DebugLines() end)
report:Add("Switches", function() return "sound = on\nwindow = closed" end)
```

The function returns a list of lines or one text. `nil` leaves the section out, `{}` shows `(nothing)`, an error shows in place of the
lines. Sections keep the order of `Add`; adding a title again replaces its function.

## The report

The header is your addon's name and version and the client's. **Nothing about the player goes in by itself.** Then the errors, the latest
first, your sections, and the log, which takes the room that is left, newest lines first.

It is plain text for the clipboard, in English.

## Showing the report

The module shows nothing. The usual way is a box that the player copies from: an `EditBox` with `SetMultiLine(true)`, its text selected with
`HighlightText()`. In a box, as in the chat, `|` starts a code of the client, and a text with a lone one may be shown in part or not at all:
**double each one** when you show the text.

```lua
local report = LibStub("AzerothLib-Report-1.0"):New("MyAddon")
local box      -- your EditBox
local function show()
    if box then box:SetText((report:Text():gsub("|", "||"))) end
end
show()
```

A whole window of some twenty lines is in the [[Example addon|Example-Addon#windowlua-the-text-to-copy]]. Making the report takes some
milliseconds: not at each frame, and better not in a fight.

## Paths

| In the text | In the report |
|---|---|
| `...\Interface\AddOns\MyAddon\Core.lua:3:` | `Interface\AddOns\MyAddon\Core.lua:3:` |
| `cannot read /Users/<name>/a.txt: denied` | `cannot read <path>: denied` |
| `D:/Games/Jane Doe/a.txt is bad` | `<path> is bad` |
| `cannot open D:/Games/Jane Doe/My Stuff and stop` | `cannot open <path>` |
| `WTF/Account/JANE/SavedVariables/MyAddon.lua` | `WTF/Account/<account>/SavedVariables/MyAddon.lua` |

A path outside the addons' folder ends at a file name, a `:` or a quote. **A folder that none of these ends takes the rest of its line with
it**: put your message before such a path, or the path in quotes.

## What is promised

From `v0.2.0`, in the sense of [[Versions and Compatibility|Versions-and-Compatibility#what-is-promised]]:

| | |
|---|---|
| Functions | `New`, `Error`, `Log`, `Add`, `Count`, `Errors`, `Clean`, `Text`, with their arguments and what they return |
| Options | `version`, `names`, `keep`, `maxErrors`, `maxLines`, `maxBytes` |
| Fields you may read | those of the entries of `Errors`: `message`, `count`, `first`, `last`, `stack` |
| What is hidden | all that is said in [What a report does not hold](#what-a-report-does-not-hold); a later version may hide more |
| Not promised | the text of a report, `<name 1>` and `<withheld>` included: do not read it with code; every field of a report and of the library |

## If your addon already has a report

- **Your rules for paths and names can go.** Give the names with `names`.
- **Your ring of errors can go.** Equal texts count once, also when another error came between them.
- **A wrapper of the game's error handler stays yours**: let it call `report:Error`.
- **Your sections** that give a title and lines go to `report:Add`.
- **Your header** keeps what you add to it as a section. Look at what your sections write: the module hides names and paths, not the rest.
- **Your log with levels** can stay: pass to `report:Log` the lines you want in a report.
- Names become `<name 1>`, not `<realm>` or `<guild>`: a test that compares exact texts will see it.

## What is not known

Seen on WoW Forever with one client (2026-12-27), where every check of the module passed:

- errors and stacks name a file from `Interface` on, never with an absolute path; a long path begins with `...`;
- `debugstack` works from inside `onError` of *Bus* and *Timers* and from an `xpcall` handler;
- no name of the character or of its guild, given as above, was left in a report;
- `report:Text()` took 8 ms for 15 kB, with a full log, 10 errors and 78 names. On a computer it took 200 ms for a very large one, with
  a thousand names: `Clean` and `Text` build the list of names each time, so call them when the player asks, not at each frame.

Not checked:

- a client with realms;
- `Errors`, `keep` and the word before a name, which are newer than that check;
- the error of a saved variables file that cannot be read, and whether any other error holds an absolute path;
- a line of chat of the game that holds a link to a player.
