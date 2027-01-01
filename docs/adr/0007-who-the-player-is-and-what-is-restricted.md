# 0007. Who the player is and what is restricted

- Status: Accepted (built in step M2.3; checked on WoW Forever with one client on 2026-12-27, step M2.5); points 1, 4, 8, 9, 10 and 12 amended by [ADR 0009](0009-what-the-addons-need-before-the-names-are-kept.md)
  (2026-12-27: `Identity`, `"name only"`, the present state from `Listen`, the spelling of a realm that is late, no timer without a listener).
  Point 13 added on 2026-12-27, after the session in the game of [step M6.3](../checklists/M6.md).
  Names amended by the [review M6.1](../STRUCTURE.md#side-by-side) (2026-12-27): `Client.Find` is `Client.SavedKey`; at most fifty distinct errors **of each listener** go to the game's handler, not of all together
  Amended by [ADR 0017](0017-one-rule-for-the-names-of-players.md) (2027-01-01): in the names for files the word `Forever` stands for the realm, against point 3; `IsPlayer` knows the player's own saved name; the two keys stay as they are
- Date: 2026-12-26

## Context

[ADR 0004](0004-small-modules-for-the-behaviour-of-the-client.md) decided on a module that says who the player is, with a key that works
when the client gives no realm, and what is restricted now. Six of the owner's addons were read, on their main branch: Finland Dragon
Credit Points (FDCP below), Accord, Prestige, Threatwarden, Unspoken and Guild Finder. They are GPL-3.0; their needs and facts were
taken, not their code. All names in the examples are invented.

What went wrong without it, according to the addons' changelogs:
- FDCP had no guild key at all on a client without realms, so it saved nothing; Prestige had no character key, and refused every event;
- Accord took the surname for a realm: the characters of one account, and one guild, were split by surname;
- Accord held all its messages because of a flag that says "restricted" while messages go through.

### Facts about the client

"Docs" is the documentation Blizzard generates and "Blizzard's code" its interface, both for WoW Forever 1.60.1 build 71619 in a
[public copy](https://github.com/Gethe/wow-ui-source/tree/forever). "Wiki" is [warcraft.wiki.gg](https://warcraft.wiki.gg). Both were read on
2026-12-26. They say what should happen, not what was seen. "Yes" means that somebody saw it: an addon's record, or the check of this library
in the game, "M2.5" (2026-12-27, WoW Forever 1.60.1, build 71619, one client, one character in a guild).

| Fact | Source | Checked in the game |
|---|---|---|
| On Forever `GetNormalizedRealmName()` and `GetRealmName()` give `""` | Prestige, changelog and SPEC-02 §6.1, 2026-11-29 | **yes**, by that addon; and M2.5 |
| On Forever the second result of `UnitFullName("player")` is the surname | Accord, changelog, 2026-11-27; Prestige, 2026-11-29 | **yes**, by both; and M2.5 |
| With realms that result is the realm | docs name it `unitServer` | not yet |
| `UnitName` gives the first name. On Forever its second result, or the first together with the name, may hold the surname | Blizzard's code, `Camelot/NameUtil.lua`: it handles both | M2.5: its second result is the surname |
| Name and surname are written with a space; in links with a hyphen (`C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator`) | comment in Blizzard's `SlashCommands.lua`; docs; Accord, SPEC-02 §1.1 | in part: Accord saw names with a surname or a realm in the game's own lines, 2026-11-28; M2.5: a space in the sender; links not tried |
| Every character on Forever has a surname | **no source found** | not yet: the one character of M2.5 had one |
| Before the player is loaded `UnitName` gives the text of `UNKNOWNOBJECT` | wiki, `UnitName` | not seen: in M2.5 the name was there at loading |
| The realm can be `nil` or `""` early in the loading | comment in Unspoken, `Systems/Relationships.lua` | M2.5: `""` from the loading on |
| After `PLAYER_ENTERING_WORLD` a realm that is missing does not come any more | FDCP and Accord rely on it | M2.5: none came, after a login and after a `/reload` |
| The normalized realm leaves out spaces and hyphens and **keeps apostrophes** | wiki, examples of `GetRealmName` and text of `GetAutoCompleteRealms`; the addons assume that apostrophes go too | not yet |
| On connected realms the 4th result of `GetGuildInfo` is the guild's realm; `nil` when it is the player's own | wiki; comments in FDCP and Accord | not yet |
| `GetGuildInfo("player")` can give nothing after the login, also in a guild | wiki; Accord | **yes**, by Accord, 2026-11-27, on Forever: no name, while `C_Club` had the guild; M2.5: no name at loading after a login; M6.3: it came up to 1.7 s after `PLAYER_ENTERING_WORLD` |
| `IsInGuild` can say no for a moment for a player who is in a guild | Accord counts such reads and waits (`Core/Role.lua`) | M2.5: `false` at loading after a login, `true` at `PLAYER_LOGIN`; M6.3: `false` for a moment also while the world was left for a dungeon (point 13) |
| `C_Club.GetClubInfo(C_Club.GetGuildClubId()).name` is the guild's name | Accord, 2026-11-27: it read the members there | yes: M2.5, the same as `GetGuildInfo` gave |
| What `GetGuildInfo` gives as realm on Forever; whether two guilds may have the same name there | **no source found** | M2.5: `nil` as realm; two guilds of one name: still no source |
| Sender of `CHAT_MSG_ADDON` with realms: `Name-Realm` | FDCP and Accord accept `Name` too; the wiki does not say | not yet |
| Sender on Forever: `Name-Surname` or `Name Surname`, and inside an instance a realm may follow | Accord, SPEC-02 §1.1, M7 question 5 still open | M2.5, outside instances, and M6.3, in a dungeon on the guild channel: `Name Surname`, no realm |
| The answers about `"player"` are not secret: identities are hidden for units outside the group | docs, `SecretWhenUnitIdentityRestricted` | M2.5: not secret outside instances; M6.3: nor in a party dungeon |
| `InCombatLockdown` can still say no while `PLAYER_REGEN_DISABLED` is delivered | wiki, "begins after"; comment in Prestige | yes: M2.5 |
| Restrictions of addons: `Enum.AddOnRestrictionType` = `Combat`, `Encounter`, `ChallengeMode`, `PvPMatch`, `Map`, `Chat`; asked with `C_RestrictedActions.GetAddOnRestrictionState`: 0 off, 1 about to begin, 2 on | docs | yes: M2.5, the six types; the states 0, 1 and 2 seen for `Combat`; M6.3: `Map` 2 in a party dungeon |
| `ADDON_RESTRICTION_STATE_CHANGED(type, state)` comes before a restriction begins and after it ends; while it is delivered `IsAddOnRestrictionActive` always says no | docs | M2.5, for `Combat`: state 1 while delivered and `IsAddOnRestrictionActive` no; state 0 at the end |
| `C_ChatInfo.InChatMessagingLockdown()` says whether the chat is closed to addons | docs | M2.5: it answers `false` outside instances; M6.3: also in a party dungeon, in fights too. A lockdown was never seen |
| `Chat` begins and ends together with that lockdown | **no source found**; the texts say the same thing in other words. The addons ask the first five types only | not yet |
| `C_ChatInfo.AreOutgoingAddonChatMessagesRestricted()` says yes on Forever while a message to the guild goes through | Accord, changelog, 2026-11-27 | **yes**, by that addon; and M2.5 |

## Decision

`AzerothLib-Client-1.0`: eleven functions called with a **dot**, no object, nothing to set. **None of them raises**, whatever it is given.

### Who

| Function | Returns |
|---|---|
| `Client.Name()` | the first name |
| `Client.Surname()` | the surname; with realms always `nil, "none"` |
| `Client.Realm()` | the realm in the one form of point 2, then as the client writes it |
| `Client.Guild()` | the guild's name, the guild's realm in the one form, then as the client writes it. Without realms the name alone |
| `Client.PlayerKey()` | the key of the character |
| `Client.GuildKey()` | the key of the guild |
| `Client.Find(saved, key, ...)` | the first of the older keys (`...`) that has data in the table `saved`, else `key`; `nil` when `key` is not a text |
| `Client.IsPlayer(sender)` | `true`, `false`, or `nil` when it cannot be sure |

1. **Without an answer the first six give `nil` and why**, one of two words:

   | Why | Meaning |
   |---|---|
   | `"none"` | the client said that there is none: no realm, no surname, no guild |
   | `"wait"` | the client has not said it, or not in a way that can be read. It may still come |

   A function that is missing or raises, a secret, a number where a text belongs: all of them are `"wait"`. There is no third word for
   "never": the module cannot know it.

2. **One form for a realm:** without spaces, hyphens, apostrophes and `/`. `GetNormalizedRealmName`, `GetRealmName` and the realm of a guild may
   write the same realm in three ways, and the key must not depend on which one answered. The second result is what the client wrote,
   for keys saved before and for showing it.

3. **The two keys:**

   | | With a realm | Without |
   |---|---|---|
   | Player | `Name-Realm`: `Anna-StormHill` | `Name Surname-`: `Anna Bell-`; without a surname `Anna-` |
   | Guild | `Realm/Guild`: `StormHill/The Lamps` | `/Guild`: `/The Lamps` |

   - **They cannot collide.** Without realms the place of the realm is empty. With a realm it never is: a realm of which nothing is
     left counts as missing. So a player's key ends with `-`, and a guild's key begins with `/`, only on a client without realms, because
     point 2 takes both signs out of a realm. No list of realm names has to be trusted.
   - A word such as `Forever`, as three addons use, is only improbable as the name of a realm, and `Anna-Forever` could be read in two ways.
   - The realm is after the last `-` and before the first `/`. The name of the guild is kept as it is.
   - The guild's realm wins over the player's: all the members of a guild on connected realms have one key.
   - Without realms a realm given for the guild is not used: at that place `UnitFullName` gives the surname, and the key would differ
     from one character to another. **The guild's name is then taken from its community if `GetGuildInfo` has none.** With realms it is not:
     there the name is only late, and the community does not tell the guild's realm.

4. **A key asked too early is `nil`.** A key with a realm needs nothing else and is given at once. That the realm is *missing* counts only
   after `PLAYER_ENTERING_WORLD`, and so do a missing surname and "no guild". For an addon loaded on demand, `IsLoggedIn()` tells that the event is past.
   The addon learns of it with `Client.Listen`, or by asking again at its own event.
   - What the module cannot exclude: a realm or a surname that comes after the event. The key would then change, and the listeners
     hear the new one. The table marks it *not yet*.

5. **Is this sender the player?** `true` only when it is sure.

   | Client | Sender | Answer |
   |---|---|---|
   | any | another first name, or a longer one | `false` |
   | with realms | `Anna` | `true`: without a realm it is the player's own |
   | | `Anna-` and the realm, written in any way | `true` |
   | | `Anna-` and another realm; `Anna Bell` | `false` |
   | without, surname `Bell` | `Anna Bell`, `Anna-Bell` | `true` |
   | | `Anna Stone` | `false` |
   | | `Anna` | `nil`: every Anna may be written so |
   | | `Anna-Stone` | `nil`: another Anna, or this one with a realm that the client added |
   | | `Anna Bell-` or `Anna-Bell-` and something | `nil`: the same full name, with a realm that cannot be compared |
   | without, no surname | `Anna` / `Anna Stone` / `Anna-Stone` | `true` / `false` / `nil` |
   | not ready, or not a readable text | | `nil`; `false` already when the first name is another |

   `if Client.IsPlayer(sender) then` treats "not sure" as another player. An addon for which a mistake is worse the other way tests `== false`.

### An addon goes on with the keys it has saved

6. **The module does not migrate and never writes.** What the addons save today:

   | Addon | Player, with a realm | Player, on Forever | Guild |
   |---|---|---|---|
   | Prestige | `Name-Realm`, in the form of point 2 | `Name-Surname-Forever` | — |
   | Accord | the GUID; the realm beside it | the GUID; `Forever` beside it | `Realm/Guild`, in the form of point 2; `Forever/Guild` |
   | FDCP | `Name-Realm`, in its ledger | open: see below | `Realm/Guild`, first with the realm as the client wrote it; `Forever/Guild` |
   | Guild Finder | — | — | `Realm\|Faction\|Guild`; none without a realm |
   | Unspoken | `Name-Realm`, as the client writes it | `Name`, or `Name-Surname` | — |
   | Threatwarden | — | — | — |

   So with realms Prestige's and Accord's keys are already those of the module. For the others there are two ways, and the addon chooses:
   - **keep its form**, built from the parts (`Name`, `Surname`, `Realm`, `Guild`), with their `"wait"`. Best where the key is inside records, or
     goes to other players;
   - **`Client.Find(saved, key, ...)`** with the older forms in the order it trusts them. The first that has data wins and stays in use, and a
     new addon, or a new guild, gets the key of the module. An older key that is `nil` is skipped, a table without fields is no data,
     and while `key` is `nil` so is the answer.

   FDCP's order, tested in that addon, is: the guild's realm as the client writes it, the normalized one, another spelling, the new key; without realms
   `Forever`, then the only other table of that guild. `Find` covers the first two and `Forever`. The search among all the saved keys stays in the
   addon: whether "the only other one" is the same guild is a guess about its own data.

### What is restricted

| Function | Returns |
|---|---|
| `Client.Restricted(kind)` | `true`, `false`, or `nil` when the client cannot say |
| `Client.Listen(fn)` | `true`; `false` when `fn` is not a function. From then on `fn(what, value, why)` runs at each change |
| `Client.Unlisten(fn)` | `true` when it was listening |

7. **One question, three sorts of `kind`:**

   | `kind` | Asks |
   |---|---|
   | `"combat"` | `InCombatLockdown`: protected frames cannot be changed |
   | `"chat"` | `C_ChatInfo.InChatMessagingLockdown` |
   | `"addon."` and a name of `Enum.AddOnRestrictionType` | that type, as the client names it: `"addon.Encounter"`, `"addon.Map"`. A type added later works without a new version |

   - The prefix keeps `"combat"` and `"addon.Combat"` apart: the client has both, and says different things of them.
   - **On a client without the function or the type the answer is `false`**: such a client does not have the restriction.
   - **`nil` when the function raises, or gives a secret or anything but its answer.** The addon chooses its safe side: `~= false` to hold a message back.
     A `kind` in another form is `nil` too; a wrong name after `"addon."` cannot be told from a type the client does not have.
   - "About to begin" counts as restricted: what is started then would run into it.
   - **It says "encounter" only as `"addon.Encounter"`**, when the client reports it as a restriction. That a boss is being fought is a fact
     about the game, which the addon asks (`ENCOUNTER_START`, `C_InstanceEncounter.IsEncounterInProgress`), and so are the type of instance and trial accounts.
   - `AreOutgoingAddonChatMessagesRestricted` is not asked. It says yes where messages go through, and believing it stopped an addon.
   - No answer to "may I send?": that is a rule of the addon, and later of *Outbox* (M4).

8. **What an event says counts for one second.** While `PLAYER_REGEN_DISABLED` and `ADDON_RESTRICTION_STATE_CHANGED` are delivered the client's
   functions may not say the same yet. After that second the client is asked again, so an end that no event told is not missed.

9. **One listener for everything.** `what` is `"player"` or `"guild"`, with the new key, or `nil` and the word of point 1, or a `kind`, with the answer of
   `Restricted`. `fn` is not called for what is already true: ask once after `Listen`. What changes together comes in no promised order.
   - An error in a listener stops nobody, and each text goes once to the game's error handler.
   - A listener may add and remove listeners. If one causes another change, the others hear only the newest answer.

10. **How changes are heard.** Eight events on one frame: login, entering the world, the two of combat, the one of the restrictions, two of the guild, the
    loading of the communities. After each one the module looks at once, at the next frame, and after one second. Then:
    - every second **while something is restricted**, because no event is known to tell the end of the chat lockdown;
    - every 5 seconds while a key is `"wait"`, because on Forever the guild's name came late;
    - otherwise **nothing runs**. Without a listener only the two looks after an event remain, and they ask the client nothing.

    A chat lockdown that begins with no event, while nothing else is restricted, is heard late, at the next event. `Restricted("chat")` is always asked now.
    The module sends no request to the server: an addon that wants the guild's name sooner asks for the roster.

### Independence

11. **No other module is needed**, not even *Safe*, *Bus* or *Timers* ([ADR 0001](0001-independent-modules-next-to-ace3.md)). It has the check for secrets of *Safe* (the
    same rules, about 20 lines) and one chain of `C_Timer.After`. Two files to load in the right order would cost an addon more.
    An addon with *Bus* passes the changes on: `Client.Listen(function(...) bus:Emit("CLIENT_CHANGED", ...) end)`.

12. **What a newer `MINOR` finds:** the listeners, what each was told, the last events, the login and the frame are fields of the library.

### A "no guild" that is not believed

13. **WoW Forever said for an instant that there was no guild** while a player in a guild entered a dungeon (2026-12-27): `IsInGuild` was `false`
    when the restriction of the map began, 0.44 s before `PLAYER_ENTERING_WORLD`, and a listener was told `"none"`. The rule of point 4, which
    counts only from the first `PLAYER_ENTERING_WORLD`, did not cover it. Now:

    | When the client says "no guild" | The answer |
    |---|---|
    | before the first `PLAYER_ENTERING_WORLD`, or from `PLAYER_LEAVING_WORLD` to it | `"wait"` |
    | to a player who had none | `"none"` at once |
    | to a player who had one | `"wait"`, until it was said at **three moments** 0.8 s apart at least; then `"none"` |
    | then "a guild", with no name yet | `"wait"`, as before this point; a listener keeps the key it knows until a name comes |

    - When this was written the game had not recorded whether `PLAYER_LEAVING_WORLD` comes, nor whether before that moment, so the second rule does not count on it. ([It comes](#in-the-game-2026-12-27-the-session-of-m63), at that moment.) With a listener the
      module looks each second meanwhile, and a real leaving is told after about two. Moments and not seconds: in a loading screen little is asked, so a long one is not believed.
    - **A listener that knows the guild is told nothing meanwhile**, not even `"wait"`: nothing changed that it could use, and a key that goes
      and comes back would be a change for the addon. A listener added meanwhile is told `"wait"`, then the key. The functions answer `"wait"`.
    - "Had one" is what the client said, asked also at `PLAYER_LOGIN`, when the world is left, at each change of map and at `PLAYER_GUILD_UPDATE`, so that a first
      question in the middle of a loading screen is not answered `"none"`; over a copy of `v0.1.0`, also the key a listener was told. Without a clock, or for
      listeners without `C_Timer`, nothing could count the moments: the client is believed at once.
    - The count begins again at each change of map for listeners, whose timer counts each second. Without a listener it goes on: an addon may ask only once in each
      zone. A guild that is there again, or an answer that cannot be read, ends it.
    - While the world is left, a realm that both functions stop giving is the one they gave. `Names` holds the last name of the guild until a "none" is believed.
    - The player's key showed no such weakness: the listener of the session heard nothing of it at that moment.
    - Not covered, and seen by nobody: a client that gives no `PLAYER_LEAVING_WORLD`, runs timers during a loading screen and keeps one up for seconds; a client with
      realms that gives no realm in such a moment without that event, and a surname that is missing in one; a function of the older copy that an addon kept in a
      local, which answers as before.

### Left to the addon

- Its own form of a key, moving saved data, and **how FDCP writes names in its ledger on a client without realms**. That is open, and the owner's: the module only
  offers `PlayerKey()` or its parts.
- A character or a guild that changes name: the key changes. A GUID, and the number of the guild's community, stay.
- "None" for a guild may be a wrong read of a moment: do not delete data because of it.
- Names of other players, the spelling for a whisper, removing names from a text (*Report*, M2.4).
- Rules made of restrictions, and waiting for the end of combat (*Timers*, `AfterCombat`).

## Cost

Measured with Lua 5.1 on a computer, on a fake client, the best of five runs: **not in the game**.

| One call | Cost |
|---|---|
| `PlayerKey`, with a realm / without | 2.3 / 3.8 µs |
| `GuildKey` | 2.4 to 2.7 µs |
| `IsPlayer`, another first name / the player | 1.2 / 3.5 to 4.5 µs |
| `Restricted("combat")` / `("addon.Encounter")` | 0.9 / 4.0 µs |
| one look at everything, with one listener | 28 µs, about 1 kB |

So a fight costs a listener about 0.03 ms each second. Nothing is kept of the answers: a key that was right once would hide a change of guild.

## How Prestige moves

It was meant to adopt first; the order is now in [adoption](../roadmap/adoption.md). Its files are `Core/Compat.lua`, `Core/Config.lua` and `Core/Restrictions.lua`, read on its main branch on 2026-12-26.

| Today | Becomes |
|---|---|
| `Player.Name()`, `Player.Surname()` | `Client.Name()`, `Client.Surname()` |
| `Player.Realm()` | `Client.Realm()`: without apostrophes too, as its keys already are |
| `Player.RealmKey()`, `Player.NO_REALM` | stay, for its form: `Client.Realm() or "Forever"`, **only when the second result is not `"wait"`** |
| `Player.CharKey()`, `Config:MyCharKey()` | its own `Config.CharKey(name, realm, surname)` stays: the key is in the ledger. It is built when `Client.PlayerKey()` is not `nil` |
| `Config:RegisterCharacter()` at `PLAYER_LOGIN` | when `PlayerKey()` is ready: at once, or when a listener hears `"player"` |
| `Player.Guild()` | `(Client.Guild())` |
| `Player.RealmName()` | stays, or the second result of `Client.Realm()` |
| `Restrictions.InCombat()`, `state.combat` | `Client.Restricted("combat")` |
| `Restrictions.ChatLockdown()` | `Client.Restricted("chat") ~= false` |
| the event `RESTRICTIONS_CHANGED`, the ticker of one second | a listener that emits it; the ticker goes |
| `InEncounter`, `RestrictedMap`, `IsTrial`, `instanceType` | stay in the addon |
| `Restrictions.OutOfCombat(tag, fn)` | `timers:AfterCombat(fn, tag)` of *Timers* |

## Tests of step M2.3

`Tests/test_client.lua`, on a fake client whose answers change while a test runs: with and without a realm, with and without a surname; one
realm written in every way; connected realms; answers that come late, with and without an event; each function missing, raising, secret and
of a wrong type; 121 pairs of odd names and realms, whose keys with and without a realm never meet; the keys the addons save today; every row of
the table of point 5; the restrictions through a fight, with a client that is late; listeners that raise, add, remove and cause changes; no
timer left when nothing is restricted; a newer `MINOR` over an older one in a fight; odd values of every type given to each function and by each
function of the client.

## To check in the game (M2.5)

On a client with realms and on Forever, for the test addon. It shows no name, only the form.

1. At loading, at `PLAYER_LOGIN`, at `PLAYER_ENTERING_WORLD` and 10 seconds later, after a login and after a `/reload`: which of `UnitName`, `UnitFullName`,
   `GetNormalizedRealmName`, `GetRealmName`, `IsInGuild`, `GetGuildInfo` answer, with how many results, empty or not. **Does a realm or a surname ever
   come after `PLAYER_ENTERING_WORLD`?**
2. On Forever: is the separator in the names a plain space; does `UnitName` give name and surname together; is there a character without a surname; is
   the 4th result of `GetGuildInfo` empty; does the community give the same name as `GetGuildInfo`; what `RegionalUniqueNamesEnabled()` says on both clients.
   If it is reliable, it tells a client without realms at once.
3. With realms: does `GetNormalizedRealmName` keep an apostrophe; on connected realms, does the guild's realm come together with its name.
4. The sender of a message to oneself in the guild, in a group, and inside an instance: the form, and what `IsPlayer` answers.
5. `Restricted` for each kind outside, in combat, in a dungeon, during a boss, in a battleground; the events that came, with the time between each and the change
   that `Listen` told.
6. Does the type `Chat` change together with `InChatMessagingLockdown`? If it does on every client, the look of each second can go.
7. `InCombatLockdown` while each of the two combat events is delivered, at the next frame and after one second.

## Alternatives considered

- **`Forever` as the realm of the keys.** It would be the form three addons already use, and is not safe by itself; they can keep it (point 6).
- **`Name-Surname`, without a mark.** It cannot be told from `Name-Realm`, and that mistake has already split one account's data.
- **The GUID as the key of the player.** It stays when the name changes, but is not readable, is not in the messages, and is not what most addons have saved.
  `UnitGUID("player")` is one call for whoever wants it.
- **`RegionalUniqueNamesEnabled()` to know that there are no realms.** Blizzard's code uses it to tell a surname from a realm, but nobody has seen what it answers.
- **Giving `true` for the first name alone**, as FDCP and Accord do. On a client with surnames another player's message could be taken for the player's own.
- **Migrating the data.** The module would write in an addon's tables, and could not undo a wrong guess.
- **Events with a name for each change, or an object for each addon.** *Bus* does that.
- **`IsAddOnRestrictionActive`.** It says no while the event is delivered, just when an addon asks.

## Consequences

- An addon can drop its own functions for the realm, the surname, the two keys and the restrictions, and its ticker.
- Keys in the forms of point 3 end in saved data: from `v0.2.0` they cannot change.
- If the game shows that a realm or a surname comes later than thought, the time of `"wait"` changes and the keys do not.
- An echo of the player's own message that carries only the first name, or a realm on Forever, is `nil`. If the game shows that the form is sure, that
  `nil` can become `true` or `false` without breaking anybody.

## In the game, 2026-12-27

Every check of *Client* passed on WoW Forever, with one client and one character, outside instances. No rule of the module changes.

- **The names.** No realm (`""` at every moment) and the surname in the second result of `UnitName` and of `UnitFullName`, from the loading on.
  `Client.Surname` and the player's key were `"wait"` until `PLAYER_ENTERING_WORLD`, as point 4 says. After a login the guild came about
  0.9 s after that event; after a `/reload` it was there at once. `RegionalUniqueNamesEnabled()` says yes.
- **The sender** of one's own guild message is the name, a space and the surname, the same after `Ambiguate`, and `IsPlayer` answered `true`.
- **A fight.** `InCombatLockdown` said no while `PLAYER_REGEN_DISABLED` was delivered and yes at the next frame; `Restricted("combat")` said yes
  at both. `Listen` told `"combat"` and `"addon.Combat"` with the events. `"chat"` and `"addon.Chat"` never differed: neither was ever restricted,
  so question 6 below stays open.
- Not tried: a client with realms, a group, an instance, a boss, a battleground, a second character.

## In the game, 2026-12-27, the session of M6.3

WoW Forever, one client, one character in a guild, one party dungeon. Every check of *Client* passed, inside the dungeon too.

- **The one defect:** a "no guild" for a moment while the world was left ([point 13](#a-no-guild-that-is-not-believed)). Its correction was seen in the game the same day, at two loading screens, one of them into a dungeon.
  There `LOADING_SCREEN_ENABLED` came first, with the guild still said; 1.4 s later `PLAYER_LEAVING_WORLD`, and with it `IsInGuild` was `false` and `GetGuildInfo` gave no name. The guild was back with a
  `PLAYER_GUILD_UPDATE` 1 s after that, just before `PLAYER_ENTERING_WORLD`. Frames were drawn and a timer ran meanwhile. The listener was told nothing.
- **In the dungeon:** the player's key stayed; the sender of one's own guild message had the same form as outside; `Restricted("combat")` followed every
  fight; `"addon.Map"` was on. `"chat"` and `"addon.Chat"` never differed, as neither was ever restricted: question 6 stays open, and so do a boss, a raid and a battleground.
