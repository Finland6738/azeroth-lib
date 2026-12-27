# Languages

There is no module for this. For most addons AceLocale-3.0 is enough; for a language that the player chooses there is a library already. This page helps you to choose, and has
about 60 lines for one case that neither covers: **many languages, chosen by the player, with only English and the one in use kept in memory**.

> The code of this page is run by the tests of the library with a fake client. It was not run in the game as it is; its plurals were, with the locale written `ru_RU` (WoW Forever, 2026-12-27). Why it is a page and not a module is in
> [ADR 0014](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0014-no-module-for-languages-letters-and-hashes.md).

## Which one do you need?

| Your addon | Take |
|---|---|
| Speaks the language of the game | [AceLocale-3.0](https://www.wowace.com/projects/ace3/pages/api/ace-locale-3-0). It keeps English and the language of the client, nothing else |
| Lets the player choose, and changes at once with no `/reload`, or needs fonts for other alphabets | [LibLocaleOverride](https://www.curseforge.com/wow/addons/liblocaleoverride) (MIT). It keeps every language in memory |
| Lets the player choose among many languages, and a `/reload` after the choice is no trouble | the code below |

AceLocale cannot let the player choose for one addon: it decides while the files load, and your saved settings arrive after them. Its `GAME_LOCALE` changes **every** addon that uses it.
How much memory it is: 25 languages of 1,400 texts took 5.5 MB with every table kept, and 0.6 MB with the code below (Lua on a computer, not in the game).

## The code

```lua
-- Languages.lua, in the TOC before the files of the languages
local _, ns = ...

local BASE = "enUS"                                                      -- the language that has every text
local SAME = { enGB = "enUS", esMX = "esES", ptPT = "ptBR" }             -- clients that read the texts of another
local make, base, own, context = {}, nil, nil, nil
local function english() base = base or make[BASE]() return base end
ns.Languages = {}                                                        -- for your settings: { code, name }, in the order of the TOC

function ns.Language(code, name, fn)
    make[code] = fn
    ns.Languages[#ns.Languages + 1] = { code = code, name = name }
end

-- ns.L.KEY: the text in the language in use, or in English, or the key itself, so that a missing one is seen.
ns.L = setmetatable({}, { __index = function(_, key)
    local text = own and own[key]
    if text == nil then text = english()[key] end
    return text == nil and key or text
end })

-- Once, at ADDON_LOADED. choice is what the player saved, nil for the language of the game. Gives the language in use.
function ns.UseLanguage(choice)
    local code = BASE
    for _, try in ipairs({ choice or GetLocale(), GetLocale() }) do
        try = SAME[try] or try
        if make[try] then code = try break end
    end
    english()
    if code ~= BASE then
        local ok, made = pcall(make[code])
        if ok and type(made) == "table" then own = made                  -- a broken file: English, and the error is seen
        else code = BASE geterrorhandler()(ok and "a language that returns no texts" or made) end
    end
    make = {}                                                            -- the others go, with their texts
    local ok, made = pcall(function() return C_Intl.CreateLocaleContext(code:sub(1, 2) .. "_" .. code:sub(3)) end)
    context = ok and made or nil
    return code
end

-- 1234.5 as the language in use writes it. Without C_Intl: 1234.5
function ns.Number(n)
    return context and context:FormatNumber(n, Enum.NumberStyle.Decimal) or tostring(n)
end

-- The text for a count: KEY_one, KEY_few, KEY_many, whichever the language has, and KEY_other, which must be there. %s is the number.
function ns.Count(key, n)
    local texts, form = english(), n == 1 and "one" or "other"
    if own and own[key .. "_other"] then
        texts, form = own, context and context:SelectPlural(n, Enum.PluralType.Cardinal) or form
    end
    -- an English sentence in another language gets no signs: 1.200 would be read as 1.2
    local number = (texts == own or not own) and ns.Number(n) or tostring(n)
    return (texts[key .. "_" .. form] or texts[key .. "_other"] or key):format(number)
end
```

A file for each language. The texts are inside a function, so they are made only if they are needed:

```lua
-- enUS.lua
local _, ns = ...
ns.Language("enUS", "English", function() return {
    TITLE = "My addon",
    HELLO = "Hello!",
    WOLVES_one = "%s wolf",
    WOLVES_other = "%s wolves",
} end)
```

```lua
-- ruRU.lua: a text that is missing here is shown in English
local _, ns = ...
ns.Language("ruRU", "Русский", function() return {
    HELLO = "Привет!",
    WOLVES_one = "%s волк",
    WOLVES_few = "%s волка",
    WOLVES_many = "%s волков",
    WOLVES_other = "%s волка",
} end)
```

```lua
-- Main.lua, after them
local addonName, ns = ...
local L = ns.L
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, _, name)
    if name ~= addonName then return end
    MyAddonDB = MyAddonDB or {}
    ns.UseLanguage(MyAddonDB.language)
    print(L.TITLE, L.HELLO, ns.Count("WOLVES", 3))
end)
```

## The rules

1. **Read `L` when you draw, not while the files load.** Before `UseLanguage` it answers in English, and `local TITLE = L.TITLE` at the top of a file stays English for ever.
2. **Never write over the choice of the player.** If the language cannot be used today, because its file is missing, `UseLanguage` takes another one and what is saved stays: when the file is back, so is the
   language. Two addons lost the choice at every login before they learned it.
3. **A change needs a `/reload`**, because the other languages are gone. Save the choice, and say so next to the setting. Show in the menu the names of `ns.Languages`, each in its own language.
4. **A font may not have the letters.** With a Russian text on an English client you may see boxes. This code does not help: give your own font, or take LibLocaleOverride.
5. **Do not join pieces of sentences.** Another language has another order. Write `"%1$s gives %2$s"`, and give each language the whole sentence.

## Counts and numbers

- Russian has one text for 1, 21 and 31, another for 2 to 4, another for 5; Korean has one for all. The game knows the rule of each language (`SelectPlural`), so there is no table of rules to write. **Without `C_Intl`**, as on the
  Classic clients, the code only tells 1 from the rest.
- `|4wolf:wolves;` inside a text also chooses a form, and needs no code. It is the game that chooses, by the text that it draws, and it was not tried what it does when your addon speaks another language than the game.
- Dates change with the language too. The documentation of the client has `FormatDate`, `FormatTime` and `FormatDateTime`, also on a context as the one of this code. They were not tried.
- `BreakUpLargeNumbers` writes the signs of the client, not those of your language.

To search and to write in capitals in any language see [[Letters and accents|Letters-And-Accents]]: its `speak` takes the same `tr_TR` as the context here.
