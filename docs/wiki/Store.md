# Store

`AzerothLib-Store-1.0` opens a saved variable that has a **schema number**, brings old data to the shape of today, and leaves the data of a
**newer version** of your addon as it was. It has no profiles, and works next to AceDB-3.0.

```lua
local Store = LibStub("AzerothLib-Store-1.0")
local steps = {
    function(data) end,                                                -- 1: the first shape
    function(data) data.volume = (data.volume or 0.5) * 10 end,        -- 2: from 0-1 to 0-10
}

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, _, name)
    if name ~= "MyAddon" then return end
    local store = Store:Open("MyAddonDB", { schema = 2, steps = steps })
    store:Fill({ volume = 5, window = { shown = true } })
    if store.readOnly then print("MyAddon: changes are not saved in this session:", store.readOnly) end
    -- from here on work on store.data, and never on MyAddonDB
end)
```

> **Not in a release, and not checked in the game yet.** Its names are fixed only from `v0.3.0`. This page is a first version: the whole manual
> comes with step M3.3. Until then every rule, and its reason, is in
> [ADR 0010](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0010-saved-data-that-survives-the-versions-of-its-addon.md).

**Open at your addon's own `ADDON_LOADED`, or later.** Before it the saved data is not there: a new table would be made, the client would put the
saved one in its place, and all the session would be lost. The module cannot see this mistake.

## Functions

| Call | What it does |
|---|---|
| `Store:Open(name, options)` | opens the saved variable, brings it to `options.schema` and returns the store |
| `store:Fill(defaults)` | puts in `store.data` what is missing, and replaces what has the wrong type, which is kept in `setAside`. Call it again after a reset: it also writes the schema number again |
| `store:SetAside(path, value)` | keeps a copy of `value` in the list `setAside` of the data, at most 10; `nil` is not kept |

| Option | Meaning |
|---|---|
| `schema` | required: the number this version of the addon writes, 1 or more |
| `steps` | `steps[n](data, store)` changes data of schema `n - 1` into `n`, in place |
| `field` | where the number is: `"schema"` when not given, or a path such as `"global.schema"` |
| `unnumbered` | the schema of data without a number (0 when not given) or with a damaged one (not touched when not given) |
| `check` | `check(new, old)`, two copies, after the steps: anything but `true` is a failure, and a second result says why |
| `within` | another store: the name is then a table in its data, with a number of its own. Open it before the outer `Fill` |

| Field | Holds |
|---|---|
| `store.data` | the table to work on, always |
| `store.readOnly` | `nil`, or why nothing will be saved: `"newer"`, `"damaged"`, `"failed"`. `store.data` is then a copy |
| `store.why` | after `"failed"`, the step and the error. It may hold a name or a path |
| `store.found`, `store.schema` | the number found, `nil` for none, and the one of today |
| `store.fresh` | `true` when nothing was saved |
| `store.problems` | what was found wrong, as `{ kind, path, text }`: `"number"`, `"type"` or `"dropped"` |

Wrong arguments raise in your line; what is in the file never raises. A step that raises leaves the saved data as it was, and its error goes to
the game's error handler. What a step returns is not looked at: to give up, raise.

With AceDB-3.0, `db:ResetDB()` takes the schema number out: write it again right after.
