# Letters and accents

There is no module for this. The game already knows the letters of every language, with `C_Intl`. This page says which function to ask, and has about 60 lines
that you can copy and change: a search that finds `Élodie` when the player types `elodie`, capitals, and a cut that never leaves half a letter.

> The code of this page is run by the tests of the library with a fake `C_Intl`, and passed on WoW Forever with a client in English (2026-12-27). Why it is a page and not a module is in
> [ADR 0014](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0014-no-module-for-languages-letters-and-hashes.md).

## What goes wrong

Lua counts bytes. In the texts of the game, `e` is one byte, `é` and `ж` are two, `中` is three. So:

| You write | What happens |
|---|---|
| `("Attività"):upper()` | `ATTIVITà` where only A to Z change, as on a computer. WoW Forever changed `è` and `ж` rightly (2026-12-27), but on some computers `lower` and `upper` can even break an accented letter: do not count on them |
| `name:lower():find(query:lower(), 1, true)` | does not find `Élodie` with `élodie`, nor `МИР` with `мир` |
| `text:sub(1, 20)` | may end with half a letter, which the game shows as a box or not at all |
| `#text` | the bytes, not the letters |
| `%s`, `%w`, `%a`, `%p`, `%c` in a pattern | they follow the settings of the computer: on Windows `%s` can match the last byte of `à`. Write the characters: `[ \t\r\n]`, `[A-Za-z0-9]` |
| `%f[%w]Zoë%f[%W]`, to find a whole name | `ë` is no letter to it, so a name that ends with an accent is not found, or is found in a longer one. Write `%f[A-Za-z0-9\128-\255]Zoë%f[^A-Za-z0-9\128-\255]`: every byte from 128 up belongs to a letter |

## Who has `C_Intl`

WoW Forever and retail have it in their documentation (looked at on 2026-12-27, versions 1.60.1 and 12.1.7). **The Classic clients do not.** There the code below changes and finds only
A to Z, and says so by its comments. If you need more on Classic, take the library [UTF8](https://github.com/Road-block/UTF8), which has the letters in tables.

## The code

```lua
local Intl = C_Intl      -- nil on a client without it: then only A to Z change

-- A to Z only, by hand: string.lower follows the settings of the computer.
local function low(text) return (text:gsub("[A-Z]", function(c) return string.char(c:byte() + 32) end)) end
local function high(text) return (text:gsub("[a-z]", function(c) return string.char(c:byte() - 32) end)) end

-- Capitals belong to a language: i becomes İ in Turkish, and in Greek the accent goes. Until speak("tr_TR") it is that of the game.
local context
local function speak(locale)
    local ok, made = pcall(function() return Intl.CreateLocaleContext(locale) end)
    context = ok and made or nil
end
local function lower(text) return context and context:ToLower(text) or Intl and Intl.ToLower(text) or low(text) end
local function upper(text) return context and context:ToUpper(text) or Intl and Intl.ToUpper(text) or high(text) end

-- What a text looks like to a search: no capitals, no accents. Never show it to the player.
local OTHERS = { ["ø"] = "o", ["đ"] = "d", ["ł"] = "l", ["ı"] = "i", ["æ"] = "ae", ["œ"] = "oe" }      -- letters of their own, with no accent to take away
local function key(text)
    local open = Intl and Intl.Normalize(text, Enum.NormalizationForm.Nfkd)      -- é becomes e and an accent behind it
    open = open and Intl.FoldCase(open)
    if not open then return low(text) end
    open = open:gsub("\204[\128-\191]", ""):gsub("\205[\128-\175]", "")          -- the accents, U+0300 to U+036F
    return (open:gsub("[\195-\197][\128-\191]", OTHERS))
end

-- At most so many bytes, and only whole letters.
local function clip(text, bytes)
    if #text <= bytes then return text end
    if bytes < 1 then return "" end
    local at = bytes + 1
    while at > 1 and text:byte(at) >= 128 and text:byte(at) < 192 do at = at - 1 end
    return text:sub(1, at - 1)
end

-- At most so many letters.
local function first(text, letters)
    local n = 0
    for at in text:gmatch("()[^\128-\191]") do
        n = n + 1
        if n > letters then return text:sub(1, at - 1) end
    end
    return text
end
```

## A search

Make the key of each row **once**, when the list is made, and the key of what the player types at each change:

```lua
local rows = { { name = "Élodie" }, { name = "Bjørn" }, { name = "МИР" } }
for _, row in ipairs(rows) do row.key = key(row.name) end

local function search(query)
    local wanted, found = key(query), {}
    for _, row in ipairs(rows) do
        if row.key:find(wanted, 1, true) then found[#found + 1] = row.name end
    end
    return found
end

print(table.concat(search("elo"), ", "))        -- Élodie
print(table.concat(search("BJORN"), ", "))      -- Bjørn
print(table.concat(search("мир"), ", "))        -- МИР
```

- `find` has `true` at the end, or a `-` in a name would be read as a pattern.
- `й` is found with `и`, and `ё` with `е`: they are written with an accent. In Swedish `å` is a letter of its own, and here it is found with `a`: right for a search, wrong for a dictionary.
- **Do not save a key, and do not send it to others.** Another version of the game may make another one.
- Two names with one key are not one name. Compare the names themselves when it matters who somebody is.

## Which function for what

| You want | Ask |
|---|---|
| How many letters | `strlenutf8(text)` |
| A list in the order of the alphabet | `strcmputf8i(a, b) < 0`, or `(C_Intl.CompareStrings(a, b, Enum.CollationStrength.Tertiary) or 0) < 0`, which may give nothing and follows the language of the game; with equal names, compare something else too |
| Small letters, capitals | `lower`, `upper` above, after `speak` if your addon speaks another language than the game. A text may become longer: `ß` becomes `SS` |
| A text that fits in a chat line (255 bytes) or in a field of your messages | `clip` |
| A name cut to 12 letters | `first` |
| Where a long text may be broken into lines | `C_Intl.FindBreaks(text, Enum.BreakType.Line)` |

- For text that is typed or shown, `C_Intl.FindBreaks(text, Enum.BreakType.Character)` gives the places between the signs that a player sees, also those made of several letters.
- `clip` and `first` do not know the codes of the game: a link or a colour (`|cff…|r`) can be cut in the middle. Cut the text first, then add the colour.
- A letter written as two (`e` and an accent behind it) and some signs made of several can still be divided. Names of the game are not written so.
- **Secret values** ([[Safe|Safe]]) cannot be cut, searched or used as a key. Ask `issecretvalue` before.
