# Store

`AzerothLib-Store-1.0` opens a saved variable that has a **schema number**. It brings old data to the shape of today, whole or not at all, and
leaves the data of a **newer version** of your addon as it was. It has no profiles, and [works next to AceDB-3.0](#with-acedb-30).

**Open it at your addon's own `ADDON_LOADED`, once.** Not when your files run: the saved data is not there yet. You would get a new table, the client would
then put the saved one in its place, and all the session would be lost. **The module cannot see this mistake.**

```lua
local Store = LibStub("AzerothLib-Store-1.0")
local DEFAULTS = { sound = true, volume = 5, window = { x = 0, y = 0, shown = true } }
local STEPS = {
    function(data) end,                                                -- 1: the first shape
    function(data) data.volume = (data.volume or 0.5) * 10 end,        -- 2: the volume was 0 to 1, now it is 0 to 10
}
local WHY = {
    newer = "MyAddon: your settings were saved by a newer version. Update the addon: until then changes are not saved.",
    failed = "MyAddon: your settings could not be brought to this version. They are safe, but changes are not saved. Please report it.",
    damaged = "MyAddon: your saved settings are damaged. They were left as they are, and changes are not saved. Please report it.",
}
local store, told

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == "MyAddon" then
        store = Store:Open("MyAddonDB", { schema = 2, steps = STEPS })
        store:Fill(DEFAULTS)
    elseif event == "PLAYER_ENTERING_WORLD" and store and store.readOnly and not told then
        told = true
        print(WHY[store.readOnly])      -- now, and not at ADDON_LOADED: the chat may not be ready there
    end
end)
-- everywhere else: store.data.volume = 7
```

- `MyAddonDB` is the name in the line `## SavedVariables:` of your `.toc`.
- **Work on `store.data` everywhere, never on `MyAddonDB`.** With data that must not be saved, `store.data` is a copy: your addon works as always, and
  the file stays as it was. Code that writes in `MyAddonDB` breaks that, and nobody notices until the data is newer.
- **Keep the lines for the player.** Without them a player loses the changes of every session and does not know why. Each reason needs its own words:
  only `"newer"` is solved by an update.

> **Not in a release yet.** Checked on WoW Forever with one client: see [What is not known](#what-is-not-known). Its names are fixed only from `v0.3.0`.
> The rules, and their reasons, are in
> [ADR 0010](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0010-saved-data-that-survives-the-versions-of-its-addon.md).

## Functions

| Call | What it does |
|---|---|
| `Store:Open(name, options)` | opens the saved variable, brings it to `options.schema` and returns the store |
| `store:Fill(defaults)` | puts in `store.data` what is missing, and [replaces what has the wrong type](#defaults) |
| `store:SetAside(path, value)` | keeps a copy of `value` in the list [`setAside`](#what-is-set-aside) of the data; `nil` is not kept |

| Option | Meaning |
|---|---|
| `schema` | required: the number this version of the addon writes, 1 or more |
| `steps` | `steps[n](data, store)` changes data of schema `n - 1` into `n`, in place: [Steps](#steps) |
| `field` | where the number is: `"schema"` when not given, or a path such as `"global.schema"` |
| `unnumbered` | the schema of data [without a number, or with a damaged one](#the-number) |
| `check` | `check(new, old)`, two copies, after the steps: anything but `true` is a failure, and a second result says why |
| `within` | another store: the name is then a table in its data: [Parts](#parts-with-a-number-of-their-own) |

| Field | Holds |
|---|---|
| `store.data` | the table to work on, always |
| `store.readOnly` | `nil`, or why nothing will be saved: `"newer"`, `"failed"`, `"damaged"` |
| `store.why` | after `"failed"`, the step and the error. It may hold a name or a path: clean it with [Report](https://github.com/Finland6738/azeroth-lib/wiki/Report) before you show it |
| `store.found`, `store.schema` | the number found, `nil` for none, and the one of today |
| `store.fresh` | `true` when nothing was saved. A file that the client could not read probably looks the same |
| `store.problems` | what was found wrong, as `{ kind, path, message }`, at most 50. `kind` is `"number"`, `"type"` or `"dropped"` |

Wrong arguments raise in your line; what is in the file never raises. The module does nothing at the logout.

## When to raise the number

Raise `schema`, and write a step, **when an older version of your addon would misread or damage the new data**:

- a value changes its meaning, its unit, its type or its place;
- a list of choices gets a new one that an older version does not know.

**Do not raise it for a new key with a default.** Unknown keys stay where they are, and an older version leaves them alone.

A number raised for nothing has a price: whoever goes back to the older version finds the settings read-only.

**A default that changes** needs a step too, because `Fill` wrote the old one in the file. The step cannot tell the old default from the player's
choice. If you expect to change a default, leave it out of `Fill` and write `store.data.scale or 1` where you read it.

## Steps

`steps[1]` makes schema 1 from data without a number, `steps[2]` makes 2 from 1, and so on. They run in order, on a copy. The file changes only when
all of them went well.

| A step may | A step must not |
|---|---|
| change, add and take out what it wants in `data` | put another table in `store.data`: that is a failure |
| **raise to give up**: `error("no list")` | give up with `return false`: what a step returns is not looked at, so that is a success |
| call `store:SetAside(path, value)` for what it takes away | put functions, frames, secret values, or a table inside itself in the data: a failure |
| call `store:Fill(defaults)` | open a [part](#parts-with-a-number-of-their-own): it raises, so it is a failure |
| put in **new** tables | put in a table of your defaults: a later step would change your defaults with it |
| | read or write `MyAddonDB`: it still holds the old data |

- **Every number needs its step**, also one that does nothing: a missing step is a failure, not something to skip.
- **Do not change a step after a release.** Add a new one.
- Who the player is may not be known at `ADDON_LOADED`: a step should need only its `data`.

```lua
local Store = LibStub("AzerothLib-Store-1.0")
MyAddonDB = { schema = 1, sound = "loud", friends = "Anna,Zoe" }      -- in your addon the client puts it there

local store = Store:Open("MyAddonDB", {
    schema = 2,
    steps = {
        function(data) end,
        function(data, store)
            if data.sound ~= "on" and data.sound ~= "off" then store:SetAside("sound", data.sound) end
            data.sound = data.sound ~= "off"
            if type(data.friends) ~= "string" then error("friends is no text") end      -- the old data stays
            local list = {}
            for name in data.friends:gmatch("[^,]+") do list[#list + 1] = name end
            data.friends = list
        end,
    },
    check = function(new, old) return #new.friends > 0 or old.friends == "", "the friends are gone" end,
})
print(store.data.sound, #store.data.friends, store.data.setAside[1].value)      -- true 2 loud
```

**When a step fails**, `store.readOnly` is `"failed"`, `store.data` is a copy of the old data as it was, and the error goes to the game's error handler.
The next start tries again, so a corrected version of your addon repairs it. Be ready for data of the old shape in that session: call `Fill`, and look at
what you read.

`check` is for a result that can be saved and is wrong. It gets two copies: what it writes in them goes nowhere.

## Defaults

`store:Fill(defaults)`, after `Open`:

- **what is missing** gets a copy of the default; what is there stays, and so do keys you do not name;
- **what has the wrong type** is [set aside](#what-is-set-aside), the default takes its place, and `store.problems` says so. NaN and infinite numbers count
  as wrong;
- **a list** (a default with a `[1]`) is given whole or not at all, so what a player took out does not come back;
- a value that may be `nil`, or of two types, does not go in the defaults: look after it yourself.

Ranges and lists of choices are yours: check them after `Fill`, on `store.data`. So is what stands under keys you do not know beforehand, such as dates or names: `Fill` looks
only at the keys of the defaults. [[The example addon|Example-Addon#diarylua-the-saved-data]] has a function for it, with `SetAside`.

### What is set aside

`store.data.setAside` is a list of `{ path = ..., value = ... }`, at most 10; the oldest goes out. The module never reads a value back: it is there for you,
or for a later step. The name `setAside` in your saved table belongs to the module.

A very large value is kept whole, and makes the file larger: set aside only a part of it.

## Resets

**After a reset call `Fill`.** A reset that empties the data takes the number out too. `Fill` writes it again; without it all the steps would run at the next
start, on data that is already of today.

```lua
local Store = LibStub("AzerothLib-Store-1.0")
local DEFAULTS = { volume = 5, window = { shown = true } }
local store = Store:Open("MyAddonDB", { schema = 2, steps = { function() end, function() end } })
store:Fill(DEFAULTS)

local function reset()
    for key in pairs(DEFAULTS) do store.data[key] = nil end      -- only the keys you know
    store:Fill(DEFAULTS)
    if store.readOnly then print("MyAddon: this reset is not saved either.") end
end
reset()
```

Empty the table; do not put a new one in `store.data` or in `MyAddonDB`. To delete everything, write `MyAddonDB = nil` and ask for a `/reload`.

## The number

- **No number:** the data counts as schema 0 and every step runs. If your first versions wrote no number, write the first step for that data, or
  give their schema as `unnumbered`.
- **A damaged number** (a text, `-1`, 2.5): the data could be newer, so it is not touched and `readOnly` is `"damaged"`. The same for a saved variable that is
  no table. With `unnumbered` it counts as that schema: right only if your steps do nothing on data that is already new.
- **Never move the number to another name.** For an older version that would be data without a number, and its steps would run on it.

## Parts with a number of their own

When one table in your data changes often, give it its own number. If only that part is newer, only it is read-only.

```lua
local Store = LibStub("AzerothLib-Store-1.0")
local store = Store:Open("MyAddonDB", { schema = 1, steps = { function() end } })
local people = Store:Open("people", { within = store, schema = 3, steps = {
    function() end, function() end,
    function(data) data.count = nil end,
} })
people:Fill({ list = {} })      -- the part has its own defaults
store:Fill({ volume = 5 })      -- after the parts are open

if people.readOnly then print("MyAddon: the list of people is not saved:", people.readOnly) end
```

- **Open the parts before the outer `Fill`.** If that gave defaults to a part that is not open, opening it raises.
- Do not put a new table in the place of a part (`store.data.people = {}`): its store would hold one that is not saved. Take its keys out, then `Fill` it.
- A reset of all the outer data would empty the parts too, also a newer one: go over the keys you know.
- When the outer data is read-only, so are its parts.

## With AceDB-3.0

AceDB has no schema number. It also **changes newer data by itself**: at the logout it takes out every value equal to a default it was given, so an
older version can delete a choice of the player. Open the variable with *Store*, and **give AceDB the table, not the name**:

```lua
local Store = LibStub("AzerothLib-Store-1.0")
local AceDB = LibStub("AceDB-3.0")
local STEPS = {
    function(data) end,
    function(data)      -- 2: every profile, as it is in the file
        for _, profile in pairs(data.profiles or {}) do profile.old = nil end
    end,
}

-- at ADDON_LOADED, in OnInitialize for an AceAddon
local store = Store:Open("MyAddonDB", { schema = 2, field = "global.schema", steps = STEPS })
local db = AceDB:New(store.data, { profile = { volume = 5 }, global = {} }, true)

local function resetEverything()
    db:ResetDB()
    db.global.schema = store.schema      -- ResetDB takes the number out, and data.global with it
end
```

- The defaults stay with AceDB: do not call `Fill`, and **do not put the number in AceDB's defaults**, or it would be taken out at the logout.
- A step gets the saved table before AceDB sees it: `data.global`, `data.profiles`. A value equal to its default is not there.
- After `db:ResetDB()` write the number again, as above, through `db.global`: AceDB makes that table when it is read. `db:ResetProfile()` does not need it.
- `AceDB:New` changes nothing in the file when `store.readOnly` is set. Tell the player as in the first example.
- LibDBIcon and others that write by themselves also get a table of `store.data` or of `db`.

## If your addon already has a loader

- **The file does not change.** Give your number as `field` (`"schemaVersion"`, `"global.schema"`) and your own steps. Older versions of your addon still read
  the file.
- Conversions you make at every start go between `Open` and `Fill`, on `store.data`.
- If your loader took a damaged number for 0, `unnumbered = 0` does the same.
- Count your steps: a loader that skips a missing one hides that it is missing.
- Look for every use of the global by its name.

## What is promised

From `v0.3.0`, in the sense of [[Versions and Compatibility|Versions-and-Compatibility#what-is-promised]]:

| | |
|---|---|
| Functions | `Open`, `Fill`, `SetAside`, with their arguments and what they return |
| Options | `schema`, `steps`, `field`, `unnumbered`, `check`, `within` |
| Fields you may read | `store.data`, `store.readOnly`, `store.why`, `store.found`, `store.schema`, `store.fresh`, and `store.problems`, whose entries have `kind`, `path` and `message`. Write only in `store.data` |
| Fixed words | of `readOnly`: `"newer"`, `"failed"`, `"damaged"`; of `kind`: `"number"`, `"type"`, `"dropped"` |
| What is saved | the number where `field` says, and the list `setAside` of `{ path = ..., value = ... }` |
| Not promised | every other field of a store and of the library; the words of `why` and of the messages; how many values are set aside, and how many problems are kept |

## Cost

Data of today is opened as it is, without a copy. Newer data costs one copy at every start, a migration two and a look at each value, once. On a computer
with a fake client, 32,000 values took 6 ms to copy and 29 ms to migrate; 182,000 values 45 ms and 0.18 s. There is no limit in the module.

## What is not known

Seen on WoW Forever with one client (2026-12-27), where every check of the module passed, for the account and for the character:

- the saved data is there at `ADDON_LOADED`, after a login and after a `/reload`;
- newer data, and data whose step raised, came back the same after a `/reload` and after a logout; so did data read through AceDB;
- what the client writes back: numbers and texts as they were; one table met twice as **two tables**; a table inside itself with nothing inside; a function, NaN, an infinite number
  and a **secret value as nothing**. The file can still be read, so such a value is lost and only it. Use `Safe.Value` of [[Safe|Safe]] before you save what the client gave, so that you know;
- a value written at `PLAYER_LOGOUT`, or at `ADDONS_UNLOADING`, is saved;
- a copy of 182,000 values took 104 ms, and a migration of them 867 ms: once, at a start, the game stops for that long.

Not known:

- what your addon gets when its file cannot be read. Probably nothing, as at a first start, and the file is then written over;
- what is left when the client is closed by force. Probably what the last `/reload` or logout wrote.

One client cannot show: a file too large for the client's memory, two clients on one account, a real disconnection, retail, Classic and clients with realms.
