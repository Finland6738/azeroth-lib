# 0017. One rule for the names of players

- Status: Accepted (the owner's rule of 2026-12-31; step M6.8). **Not tried in the game yet**
  Amends [ADR 0007](0007-who-the-player-is-and-what-is-restricted.md): the second line of point 3, which refused the word `Forever`; point 5, where the player's own saved name is now `true`; and what
  *Left to the addon* says of the names of other players
- Date: 2027-01-01

## Context

The owner's addons wrote names in different ways: `Name Surname` with a GUID as the key, `Name-Surname-Forever`, `Name-Surname`, the first name alone. The module's own `PlayerKey` gives `Name Surname-`, a
form that no addon uses. The owner asked for one rule, in every addon and set in the library: **on the screen `Name Surname`, in the files `Name-Surname-Realm`**, with `Forever` as the realm where there is none.

ADR 0007 kept `Forever` out of the keys because it is only improbable as the name of a realm, and because `Anna-Forever` can be read in two ways. Both are still true. The rule wins because:
- four addons already write that form (FDCP, Prestige, Threatwarden, Unspoken), and none has the one of `PlayerKey`;
- the library is made for WoW Forever only, where a name with a realm is never beside one without;
- the last part says from which game a name comes, also in a file that somebody reads;
- what can be read in two ways is not guessed: it gets no answer, and a word that says why.

### Facts

| Fact | Source | Seen in the game |
|---|---|---|
| The client gives the surname as the second result of `UnitName`, and writes the name with a space | ADR 0007, M2.5 | yes, for the player. **How the surname of another player arrives was never seen**: that `UnitName` gives it in the same way is taken from Blizzard's own code |
| In links the separator is a hyphen | `C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator`, in the client's documentation | no |
| A full name is unique in a region | [Blizzard, *Deep Dive Panel Recap*](https://news.blizzard.com/en-us/article/24303313/world-of-warcraft-forever-deep-dive-panel-recap), read on 2027-01-01 | no |
| There are rulesets and not realms: Normal, PvP, Roleplay, Roleplay PvP, Hardcore. No groups across them. A Hardcore character that dies can move to another one | [Blizzard, *Choose Your Ruleset*](https://worldofwarcraft.blizzard.com/en-us/news/24302070), read on 2027-01-01. The page above says the same, without Roleplay PvP | no |
| A battleground may mix the players of several rulesets, but for Hardcore | the same page | no |
| The client says whether Hardcore is active; no function was found that names the other rulesets | `C_GameRules`, in the [public copy](https://github.com/Gethe/wow-ui-source/tree/forever) of build 71619. Its `GetForeverExperiencePreset` is Classic or Enhanced, which is not the ruleset | no |
| `WOW_PROJECT_ID` is `WOW_PROJECT_CAMELOT`, 18, on WoW Forever | `Blizzard_ProjectConstants/Camelot`, in the same copy; three of the owner's addons compare them | by those addons |

### The same text as the addons

The functions that the addons have on their main branch were run next to the module's on 2027-01-01, outside the game: Accord `c5cf0f71` (the screen), Threatwarden `b277be0`, Unspoken `5ddb9fe`, and FDCP (the files).

| Name | The module | The addons |
|---|---|---|
| `Anna Bell`, also with letters such as `É`, an apostrophe, or a surname of two words | `Anna-Bell-Forever`, `Anna Bell` | the same |
| `Anna-Bell-Forever` | the same two | the same |
| `Anna-Bell`, `Anna Bell-Forever`, `Anna Bell-` | the same two | the same, but for Threatwarden, which writes only names made by itself with a space |
| a first name alone; `Anna-Forever` | `nil, "name only"` | no name is completed by anybody. The name stays as it is, FDCP gives `nil` |
| `Anna Forever`, a surname | `Anna-Forever-Forever` | the same in Threatwarden; Unspoken takes it for the first name alone, FDCP for no name |
| one more hyphen: `Anna Moss-Lind`, `Anna-Bell-Hill` | `nil, "unclear"` | **they do not agree:** the surname is `Moss-Lind` in Threatwarden; in Unspoken, FDCP and Accord it is `Moss`, and the rest a realm |

The last row is why the module does not answer there. An addon that moves to the module keeps such a name as it is, or its own reading of it.

## Decision

**Two new functions; `PlayerKey` keeps every answer it has.**

| | Without realms | With realms |
|---|---|---|
| `Client.SavedName([name [, second]])`, for files | `Anna-Bell-Forever` | `Anna-StormHill` |
| `Client.ShownName([name [, second]])`, for the screen | `Anna Bell` | `Anna-StormHill` |

1. **Why not a new answer of `PlayerKey`.** It is promised since `v0.5.0`, and the newest copy serves every addon: one that changed nothing would find its characters gone. It is called the older form, and
   `SavedKey(saved, SavedName(), PlayerKey())` finds what was saved under it. `Listen` still tells that key.
2. **No argument is the player; any argument, also `nil`, is somebody else.** `UnitName("target")` gives `nil` when there is no target: if that meant the player, an addon would write what it knows of a target
   under the player's own name. It is `nil, "wait"`.
3. **What is taken for another player:** `Anna Bell`, `Anna-Bell`, `Anna-Bell-Forever`, `Anna Bell-Forever`, the older `Anna Bell-`, and the two results of `UnitName`. Each function can be given its own answer or the
   other's, also with both results (`ShownName(SavedName())`): `"name only"` as a second argument is the word of these functions and not a surname.
4. **Without an answer: `nil` and why.**

   | Why | When |
   |---|---|
   | `"wait"` | too early, by the rules of point 4 of ADR 0007; or no name was given in a way that can be read: `nil`, a secret, a number, the text for a unit that is not loaded |
   | `"name only"` | a first name alone. Another player may have the same |
   | `"unclear"` | a text that can be read in two ways, such as `Anna Bell-Hill`: a realm may follow the surname |

   `"unclear"` is a new word: after `"wait"` an addon asks again, and for such a text that would never end.
5. **The player without a surname** is `Anna-Forever` and `Anna`, with `"name only"`, as `PlayerKey` does: the addon can wait or refuse. `Anna-Forever` given back is this same answer for that player, and
   `nil, "name only"` for everybody else: it may be a first name as it is saved, or a link to somebody with the surname Forever. That surname is clear in `Anna Forever` and in `UnitName`; it is saved as
   `Anna-Forever-Forever`.
6. **The hyphen is read by what the client is, not by the text.** Without realms `Anna-Bell` has a surname, with them a realm.
7. **With realms a first name alone is `nil, "name only"` too**, though the client leaves out the realm of who shares the player's: one rule on every client. An addon that knows it adds `Client.Realm()`.
   The realm has the one form of point 2 of ADR 0007. None of this can be tried on WoW Forever.
8. **`IsPlayer` answers `true` for the player's own `Anna-Bell-Forever`**, and for `Anna Bell-Forever` and `Anna Bell-`; it was `nil`. That `nil` meant "a realm that cannot be compared". Here the end is known: it is what this
   library and the addons write where there is no realm. ADR 0007 foresaw that such a `nil` may become an answer without breaking anybody. `Anna-Forever` stays `nil`, also for a player without a surname.
9. **The module still writes nothing in an addon's data** (point 6 of ADR 0007). The manual has an example that moves saved names, run by a test. It does not work inside a step of *Store*: that runs at
   `ADDON_LOADED`, when the client has not said yet that there is no realm, so every answer is `"wait"`. The step keeps the copy and leaves a mark; the names are moved when the player's own is known.

### If WoW Forever gives a realm one day

*Foreseen, never seen in the game.* The stored form would be `Name-Surname-Realm-Forever`. Nothing is built for it but a refusal.

1. **How the client is known:** `WOW_PROJECT_ID` equal to `WOW_PROJECT_CAMELOT`. That a realm is missing says only that it is missing.
2. **How a surname and a realm are told apart: not known.** `Surname` says `"none"` as soon as there is a realm, and the second result of `UnitFullName` may be either. So on WoW Forever with a realm the two
   functions answer `nil, "wait"`: an addon saves nothing under a wrong name, and a newer version of the library can answer. `PlayerKey` and `IsPlayer` stay as released, and would have to be looked at.
3. **Whether `Anna-Bell-Forever` is then the same character:** certain only while full names stay unique in a region. If two realms could have one Anna Bell each, both would have that older form, and only the addon's
   own data (a GUID) could tell. `SavedKey` can look for it as an older key. A text such as `Anna-Bell-Hill-Forever` is `"unclear"` today, so it is never read as something else.

### The ruleset is not part of the name

The full name is unique in the region whatever the ruleset, so it adds nothing. It would do harm: a Hardcore character that dies and moves to another ruleset would become another character, and the client has no function that names
the ruleset. An addon that wants to show it keeps it in a field of its own. Not known: whether the players of two regions ever meet.

## Consequences

- An addon calls `SavedName` before it writes a name and `ShownName` before it shows one, and both take what the other gives.
- The forms end in saved data: they cannot change after the version that has them.
- Limits, all in the manual: a realm that the client added to a first name alone would be taken for the surname (never seen); a creature's name of two words looks like a name and a surname, so ask `UnitIsPlayer` first; a surname
  that comes late; a character that changes name.
- What an addon sends to others or signs is not changed by this: that is the addon's, with its own versions.
- The example addon uses the new form for new characters, and goes on with a diary saved under the older key.

## Alternatives considered

- **A new answer of `PlayerKey`**, or an option of it: point 1. An option would leave the older form as the one that is found first.
- **One function with the form as an argument.** A wrong word would be a mistake that nobody sees; two names say what they are for.
- **`nil` as the player**, as for an argument left out: point 2.
- **The first name alone completed from the group or the guild.** A guess, and the list belongs to the addon.
- **To move the data in the module.** It could not undo a mistake.

## To check in the game

`/aztest m2`: the line *Client.SavedName and Client.ShownName give one form from every form of the player's name*, with one client and one character. Another player's surname, a link, and a name inside an instance stay unproved.
