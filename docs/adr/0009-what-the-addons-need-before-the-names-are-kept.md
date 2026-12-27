# 0009. What the addons need, before the names are kept

- Status: Accepted (built in step M2.6; [its lines](../checklists/M2.md#before-v020-what-m26-changed) passed on WoW Forever with one client on 2026-12-27,
  in the session of [M6.3](../checklists/M6.md)).
  Amends point 10 of [ADR 0006](0006-safe-calls-with-a-state.md); points 1, 4, 8, 9, 10 and 12 of [ADR 0007](0007-who-the-player-is-and-what-is-restricted.md);
  "Names" and "The functions" of [ADR 0008](0008-a-report-that-can-be-posted-in-public.md); adds to *Bus* and to [ADR 0005](0005-timers-with-a-handle-of-the-library.md).
  Names amended by the [review M6.1](../STRUCTURE.md#side-by-side) (2026-12-27): `report:List()` is `report:Errors()`, `Client.Find` is `Client.SavedKey`
- Date: 2026-12-27

## Context

From `v0.2.0` the names of *Safe*, *Client* and *Report* are kept, and no addon will have used them by then: the addons move only when the
library is complete ([adoption](../roadmap/adoption.md)). So the modules were held against the code they will replace, by reading only, on the main
branches of 2026-12-27: Accord, Threatwarden and Unspoken, which are released; the eleven requests in Prestige's plan; Finland Dragon Credit
Points (FDCP) where it differs. The addons are GPL-3.0: their needs were taken, not their code.

`Tests/test_adoption.lua` does with the modules what each of the three released addons does today, and compares.

### Facts about the client

| Fact | Source | Checked in the game |
|---|---|---|
| `GetNormalizedRealmName` gives nothing before `PLAYER_LOGIN`, nor during a loading screen; it takes spaces, hyphens and periods out of the realm | [Warcraft Wiki](https://warcraft.wiki.gg/wiki/API_GetNormalizedRealmName), read on 2026-12-27 only as the extract a search engine gives | **no**: it needs a client with realms |
| `InCombatLockdown` is a global function; `C_RestrictedActions` has none, though the client's documentation lists it in that system | the client's documentation gives it an empty namespace ([public copy](https://github.com/Gethe/wow-ui-source/tree/forever)); M1.7 | **yes**: M1.7 |
| What a BattleTag may look like | Blizzard's support page asks for a login, so it was not read | no |

## Decision

### The defect found: a saved key could be missed

`Client.Realm()` gives the realm in one form, then "as the client writes it", for the keys an addon has saved. While `GetNormalizedRealmName` was
silent, that second result was the text of `GetRealmName`: `Storm Hill` in place of `StormHill`. The key of the module does not change with it, so
nobody would have noticed. But Accord keeps its characters under that spelling and Unspoken its relations: asked too early, or during a loading
screen, both would have opened a new, empty table.

1. **The other spelling is never given while the first one is only late.** Before `PLAYER_ENTERING_WORLD`, when the client has
   `GetNormalizedRealmName` and only `GetRealmName` answers, the realm is `"wait"`.
2. **The spelling is remembered**, and used while the function is silent, as long as `GetRealmName` still names the same realm. The module asks for it
   when it loads, at `PLAYER_LOGIN` and at `PLAYER_ENTERING_WORLD`, also without a listener: one question, no timer. This is the only answer of the client that is kept.
3. A client that has no `GetNormalizedRealmName`, or on which it never answers, gets the text of `GetRealmName` as before.

### Each need, and what became of it

**The eleven requests of Prestige.** "Also" names the released addons that have the same need.

| # | Module | Need | Decision |
|---|---|---|---|
| 1 | *Client* | A key of the name alone, told from a sure one | **Met.** `PlayerKey()` gives `Anna-` and `"name only"`; a listener gets it as `why` |
| 2 | *Client* | The parts of the identity in one answer | **Met.** `Client.Identity()`: name, surname, realm, realm as written; or `nil, "wait"`. Also Accord, Unspoken: both keep a form of their own |
| 3 | *Report* | `Forever` is hidden, because it stands in keys | **Met.** The option `keep`, see below. Also Accord and FDCP, whose keys hold the same word |
| 4 | *Report* | `quest#55012` and `12345#6789` are taken for BattleTags | **Refused**, see below |
| 5 | *Report* | `names` that gives no list hides everything and nothing says why | **Met.** The first lines say which of the four things happened, never the text of an error. All stays withheld |
| 6 | *Client* | No timer without a listener | **Met.** What an event said is kept with its time, and ends by the clock |
| 7 | *Client* | The present state from `Listen` | **Met.** `Client.Listen(fn, true)` |
| 8 | *Safe* | `Copy` with a limit of the caller, and why something is missing | **Met.** `Safe.Copy(t, max)`; third result `"limit"`, `"error"` or `"secret"` |
| 9 | *Report* | The kept errors as a list | **Met.** `report:List()`, cleaned. Also Unspoken, which writes them in the chat, one line each |
| 10 | *Bus* | An unknown event told apart by a field | **Met.** `kind = "unknown"` on the entry of `bus.errors` |
| 11 | *Timers* | A repetition that always raises can stop | **Met.** The option `maxFailures`. Also Threatwarden, whose ticks stop at the first error |

**What the three released addons need beyond that.**

| Need | Whose | Decision |
|---|---|---|
| Another player's name before the player's realm, `Someone-StormHill`, is hidden | Threatwarden | **Met:** the word glued with a hyphen before a name that was given goes with it. The module hid only what follows a name |
| `InCombatLockdown` also looked for in `C_RestrictedActions` | Threatwarden | **Refused:** the client has it as a global only (table above) |
| The first active restriction, or the list of them | all three | **Met in another way:** a loop over `Client.Restricted("addon." .. name)`, with the addon's own list or `Safe.Copy(Safe.Find("Enum.AddOnRestrictionType"))`. In doubt: `~= false` is active (Accord), `== true` is not (Unspoken) |
| An error whose words speak of a restriction is "restricted" | all three | **Met in another way:** `Safe.Call` gives the text after `"error"`. The words of a client in another language are not known, so the module does not guess |
| A call with the value alone and why it is missing, with no new table | Threatwarden | **Met already:** the state comes first, and up to 40 results make no table (a test) |
| Names hidden before the login is over | Threatwarden | **Met in another way:** `Client.Surname()` is `"wait"` until it is sure that there is no realm; the raw answers of the client may be added to `names` |
| The realm with its spaces, to show it | Accord | **Met in another way:** `Safe.Get("GetRealmName")` |
| Only a refusal that names this addon counts; refusals that come after the call | Accord | **Refused:** the event can name another addon for a call of this one ([ADR 0006](0006-safe-calls-with-a-state.md), point 9), and a refusal after the call belongs to no call |
| With realms, the guild's name from its community | Accord | **Refused:** the community does not tell the guild's realm, and on connected realms the key would be another guild's |
| A sender compared without looking at capitals; the first name alone is the player on a client without realms | Accord | **Refused:** the client gives the name as it is (M2.5), and another player may have the same first name. `~= false` takes the doubt for the player |
| A doubt about a guild that is gone for a moment; keys of other players; the unit's own combat; what is secret about a unit | one addon each | **Left to the addon:** rules of one addon |
| *Report* asks *Client* for the names itself | — | **Refused:** each module works alone ([ADR 0001](0001-independent-modules-next-to-ace3.md)) |

**FDCP** differs in one thing that matters: it takes every quoted text out of an error. **Refused:** what stands in quotes is often the name of the field
that was `nil`, which is what an error is read for. An addon that wants it changes the text before `report:Error`.

### `keep`: only in the place of a realm

`keep = { "Forever" }` says that this word is no name **where a key has its realm**: the last part after `-`, or the first part before `/`, when
something else stands on the other side. So `Anna-Forever` and `Forever/The Lamps` do not teach the module to hide "Forever". A character, a guild or a
realm that is given as `Forever`, alone or at the other place of a key (`Forever-StormHill`, `Forever/Forever`), is hidden as before. A word glued to a name
goes with it in any case: `Anna-Forever` becomes `<name 1>-<name 2>`.

The kept word itself stays, but **the name of another player before it goes**, though nobody gave it: `Carl-Forever` becomes `<name 1>-Forever`, and
`Carl Stone-Forever` `<name 1> <name 2>-Forever`. After a space only a word that starts with a capital goes, so one in front of such a key is sometimes lost.

### No exception for ids

Nothing in a text tells `quest#55012` from the BattleTag of somebody who chose that name. The one case that seems safe, digits alone before the `#`, rests on a rule of
Blizzard that could not be read at its source, and serves one addon. In doubt the report hides, so there is no exception, and no option to turn
BattleTags off. An addon writes `quest 55012` or `quest:55012`.

### `maxFailures`

`Timers:New(name, { maxFailures = 5 })`: a repetition that raises five times in a row stops, and its key is free. That is one more error, in `timers.errors` with
`kind = "stopped"`, for `onError` and for the game's handler as any other. A beat without an error begins the count again. Without the option a repetition goes on for
ever, as promised in `v0.1.0`.

### Listening, and the timers

- `Listen(fn, true)` calls `fn` for everything, as if all had just changed, before it returns; also when `fn` was listening already. From inside `fn` itself it
  does nothing.
- What an event said counts for one second, as before. With a clock the module compares the time; without one it keeps the word only when a listener is
  there, whose timer ends it.

### Added at the gate (M6.3)

Writing the [example addon](../wiki/Example-Addon.md) showed two things that every addon would have to write or do without.

- **`Client.Names()`**: a new list of every name the client gives of the player, for the option `names` of *Report*. About twenty lines that each addon copied, and could copy wrongly: a
  form left out is a name in public. It is a function of the facade, because only *Client* knows how each part may be missing, late or secret; *Report* still knows no other module
  and takes any function. It takes no argument: an addon adds its names to the list, which is its own, and there is no second way to give a list or a set. It holds also what *Client* calls `"wait"`:
  a key must be sure, a name to hide need not. The text for a unit that is not loaded yet is left out.
- **`onError` of `Comm:Register`**, `onError(err, prefix)`, as in *Bus* and *Timers*: before the game's handler, while the stack is there, protected. It takes nothing away: the error still goes
  to the game each time, so who uses *Comm* of `v0.1.0` sees the same. It is kept with the prefix and with each message sent, so a `done` that comes after `Unregister` has it.
  A message sent, or a prefix registered, by the copy of `v0.1.0` has none, and nothing else changes for it.

**Looked at and left:** `maxBytes` and a message of one piece (released: such messages arrive today, and 255 bytes are no danger); a chat that opens, or a surname that comes, without an
event (a look each second for ever, for a character that may have none); `Fill` and keys such as dates (a default has a known key); one key for all the functions of *Timers* (released, and in the manual);
a client with neither realms nor `UnitFullName` (none is known, and "it has not said" is true). The manual says each of them.

### A newer copy over `v0.1.0`

All five `MINOR` rise: *Bus* 3, *Timers* 3, *Safe* 2, *Client* 2, *Report* 2. `Tests/test_upgrade.lua` loads the files of the tag `v0.1.0`, uses them, and loads those
of today over them.

One thing had to be moved. The `Restricted` of `v0.1.0`, if an addon keeps it in a local, reads what the last event said in two fields and trusts it until a
timer clears them. Without a listener there is no such timer any more, so the word would stay for ever. The new copy keeps the words in another field and leaves the two
old ones empty: the old function then asks the client.

## What changes for who used `v0.1.0`

**No name was changed or taken away.** What is new, or answers in another way:

| Module | Call | Now |
|---|---|---|
| *Safe* | `Copy(t [, max])` | a third result when something is left out |
| *Client* | `Identity()` | new |
| | `PlayerKey()` | a second result, `"name only"`, with a key of the name alone |
| | `Listen(fn [, now])` | the second argument |
| | `Realm()`, and all that needs it | `"wait"` before the login where the text of `GetRealmName` came; the second result is remembered |
| *Report* | `List()`, option `keep` | new |
| | `Text()` | says why it is withheld; hides the word glued before a name |
| *Bus* | `bus.errors[i].kind` | new: `"unknown"`, or nothing |
| *Timers* | option `maxFailures`, `timers.errors[i].kind` | new: `"stopped"`, or nothing |

## What would still differ for the released addons

| Addon | Today | With the modules | Can it live with it? |
|---|---|---|---|
| Accord | a guild met for the first time on Forever is saved as `Forever/Guild` | `/Guild`; what is saved is found by `Find` | yes; or it keeps its form, built from the parts |
| | before the client is ready its realm is `Forever`, or loses its apostrophe | `nil`: it waits | yes, better: those tables were nobody's |
| | with realms, a late guild name comes from the community | `"wait"`, until the client gives it | yes: a moment later |
| | `Anna` alone, or `anna bell`, is the player on Forever | `nil`, and `false` | yes: it writes `~= false` for the first; the client gives the second as the name is |
| | the same realm written without its apostrophe is another player | the player | yes, better |
| | an error that speaks of a restriction is `restricted`; a refusal of another addon does not count | `"error"` and the text; it counts | yes |
| Threatwarden | a check for secrets that raises means "can be read" | it means secret | yes, safer; not seen in the game |
| | without `InCombatLockdown` it says that it does not know | no lockdown | yes: Forever has it |
| | `<player>`, `<realm>`; capitals count | `<name 1>`, ...; any capitals | yes, but its tests compare the texts |
| | a tick that stops is one record | two: the error, and that it stopped | yes |
| Unspoken | an error of the client is `RESTRICTED` | `"error"` | yes: one line that maps the states |
| | its own key on Forever is `Anna` in some places and `Anna-Bell` in others | the addon chooses; `Find` finds both | yes |
| | the key is `Anna` while the realm is not known | `nil`: it waits | yes, better |
| | the module's name is a field of an error; colours in the text stay | it is part of the text; colours are taken out | yes |

**No key saved today is lost**, on the cases of the tests: a realm with an apostrophe, connected realms, Forever with and without a surname, the first
name alone, a realm that comes late.

## Alternatives considered

- **A third result of `Realm` with the spaces:** the client gives it with one call that needs no care.
- **A table from `Identity`:** a new table at each question, for four values.
- **`Listen` that always tells the present state:** an addon that reads once and then listens would do its work twice.
- **`Copy` that raises its limit to no end when asked:** it does, with `max = math.huge`; the depth stays 8, against a frame passed by mistake.
- **A new state for a repetition that failed, asked by the addon:** the error it already hears says it.
- **To leave the two old fields of *Client* filled, for functions kept in a local:** they would be believed for ever.

## Consequences

- The names of the three modules can be kept from `v0.2.0`.
- *Client* now keeps one answer, the spelling of the realm. It is compared with the realm of the moment before it is used.
- What no test can say is a client with realms: the first line of the table of facts.
