# 0014. No module for languages, letters and hashes: two pages of the manual

- Status: Accepted (step M5.1; [`C_Intl` tried on WoW Forever](#in-the-game-2026-12-27) on 2026-12-27)
- Date: 2026-12-27

## Context

Milestone M5 asks for each of three things whether it is worth a module: the **language** of the interface chosen by the player, **texts with accents**, **hashes**. The question
of [rule 3](../../ROADMAP.md#rules-for-every-step) comes first: does something in common use do it already, or is a page enough? The three were judged apart, and the answers are not the same.

Read for it, on the main branches of 2026-12-26 and 27 and by reading only: Accord, Threatwarden and Unspoken, released and in use, then Finland Dragon Credit Points (FDCP) and Prestige;
their changelogs and issues. The addons are GPL-3.0: their needs were taken, not their code.

**How the words are used here.** *Measured*: run on a computer with Lua 5.1, outside the game, with invented texts. *Documented*: in the files that Blizzard ships with the client, as they are copied in
[wow-ui-source](https://github.com/Gethe/wow-ui-source), or on Warcraft Wiki, which players write. *Read*: seen in the source and not run. **Nothing of this was tried in the game by us** when it was decided ([it was later](#in-the-game-2026-12-27)).

## Languages

### Who needs it

| | What it does today | Its own |
|---|---|---|
| **Accord** | 25 languages, chosen by the player or that of the client. AceLocale-3.0 with a layer of its own: only the chosen one is written, the others are let go; English for what is missing; `esMX` reads `esES` and the like; the choice is kept when it cannot be used; a `/reload` changes it | texts read while the files load are translated again; a font is tried for each alphabet; plural rules for Russian, Ukrainian, Polish, Czech and Romanian; dates in the form of each language |
| **Threatwarden** | the same, 25 languages, without AceLocale: each file is a function, and only English and the one in use are called | marks inside the texts; a font for each alphabet; a sign between thousands for each language; for plurals only 1 and the rest, so the Russian texts are written round the number |
| **Unspoken** | the player chooses, and the client's language does not matter; English for what is missing | an addon for each language, loaded when it is asked for; codes of two letters; the change is seen at once; counts with 1 and the rest. It also recognises names that the client gives in the client's own language, which is data of the addon and no text of its interface |
| FDCP | English and Italian, both in memory, changed at once | a second language for the texts of the guild; numbers and dates of its own; no plurals, and dates that ignore the language in places (its issue 163 is open) |
| Prestige | AceLocale-3.0, that of the client | a count written wrong, `1 promotions` (its issue 102 is open) |

**The same in the three released addons:** the player chooses for that addon alone; the choice is saved, and is not lost when it cannot be used; English for what is missing; only what is used stays in memory.
**Not the same:** the form of the files, when they are loaded, whether a change needs a `/reload`, the codes. Two of them had the same defect, a saved choice that was lost.
**All five need counts**, and only Accord has the forms of a language like Russian: it is the need most shared here.

### What there is

| | What it does | What it does not |
|---|---|---|
| **AceLocale-3.0** (Ace3 r1403, read) | the language of the client, English behind it, one language in memory | the player's choice: it decides while the files load, before the saved settings are there. The global `GAME_LOCALE` changes it for every addon |
| **LibLocaleOverride-1.0** (MIT, v0.3.8 of 2026-11-30, read) | the choice of the player for each addon, at once; English behind it; it keeps the choice; fonts for each alphabet; texts from right to left | it keeps every language in memory; no plurals; for numbers the digits of a language, not the signs between them. About 36,000 downloads, six months old; its own page names two addons that need it |
| **The client: `C_Intl`** (documented in WoW Forever 1.60.1 and retail 12.1.7) | `CreateLocaleContext(locale)` gives plurals (`SelectPlural`), numbers (`FormatNumber`) and dates (`FormatDate`) of any language, whatever the client speaks | it is not in the documentation of the Classic clients. Which form of a locale it wants, `ru_RU` or `ruRU`, is not said |
| **The client: `\|4one:many;` in a text** (Warcraft Wiki) | chooses a form when the text is drawn, three for Russian | by the rules of which language, when the addon speaks another than the client, is not said |

### Measured

One language of 1,400 invented texts, a file of 117 KB (Threatwarden's files are 95 to 142 KB, Accord's 350 to 565 KB):

| | Memory |
|---|---|
| one language | 281 KB |
| two, English and the one in use | 511 KB |
| 25, every table kept | 5,530 KB, 81 ms to load |
| 25, each inside a function, two called and the others let go | 5,346 KB while they load, **575 KB** after; 77 ms |

So the memory is the reason to let languages go, and the time is not. While the files load everything is there in both cases: only Unspoken's way, an addon for each language, avoids that too.

### What each released addon would gain from a module

| | With a module | What would differ | Can it live with it? |
|---|---|---|---|
| **Accord** | nothing it has not | how its 25 files begin, and its layer on AceLocale | it stays as it is |
| **Threatwarden** | nothing it has not. The plurals of `C_Intl` need no module: about five lines and new texts | the same | it stays as it is; real plurals if it wants them |
| **Unspoken** | nothing it has not | its languages are addons of their own, which a module would have to load | it stays as it is |

### Decision: a page

**No module.** [The page *Languages*](../wiki/Languages.md) says which of the ways to take, and has about 60 lines for the case that no library covers: many languages, the player's choice, only English and the one in use kept in memory.

1. **No released addon would gain anything,** and each would have to change 25 files or its way to load them. This is the reason that decides.
2. **The client does plurals, numbers and dates**, the part that all five need and the one that would have been worth writing once.
3. **What is left is about 40 lines tied to the addon:** the form of its files, their order in the TOC, the moment when its settings are there.
4. **For most other addons something in common use does it:** AceLocale for the client's language, LibLocaleOverride for the player's. This is not so for Accord and Threatwarden: neither library lets the player choose *and* lets the others go.

**What speaks for a module, and was weighed.** Three released addons do hold the same rules, and [ADR 0012](0012-no-outbox-and-few-pieces-at-a-time.md#1-no-module) said of the queue that this would make a module. By that test alone languages would be one.
It is not followed here because the three have it working, what they share is short, and what differs is the rest. The lost choice, the one defect that two of them had, is rule 2 of the page.

**When to ask again:** if FDCP or Prestige, when its turn comes, takes the code of the page, or another addon does: its form is then proved by somebody who had nothing. Or if one defect must be corrected in two of the copies that exist. The three released addons are not waited for:
they keep what they have ([adoption](../roadmap/adoption.md)).

## Letters

### Who needs it

Lua counts bytes, and `é` has two. An addon needs small letters and capitals, a search that forgets accents, and a cut that leaves no half letter.

| | What it does today | What goes wrong |
|---|---|---|
| **Accord** | a file with tables for Latin and Cyrillic: small, capital, without accents, length, order; a cut that leaves codes of colour, icons and links whole and closes the colour; about 50 searches | small copies of a plain cut or of the length in seven other files, and a second table of accents. **Greek and Vietnamese, two languages it ships, are missing** from the table of its search |
| **Threatwarden** | cuts a text for export, and counts its letters; takes names out of a report; it has no search | names such as `Zoë` stayed in the report, because `%w` and `%f` do not know accented letters: its issue 183, corrected |
| **Unspoken** | small letters and capitals of ASCII and the first Latin table; four copies of the cut; a filter in its menu | `string.lower` broke accented letters (its issues 26 and 470); the filter does not find `é` with `e`; nothing outside western Latin |
| FDCP | `string.upper`; a search and two orders with `string.lower` | `COSA è SUCCESSO`: issue 171, open. The search and the orders have the same fault |
| Prestige | `string.upper`; a search is wished for (issue 173) | `ATTIVITà`: issue 110, open |

**The same:** capitals in four; a search in three, wished for in a fourth, and without accents in one; a cut in bytes in the three released. **Their own:** what to search in, how lines are broken, a cut that knows the codes of the game, a whole name found in a text.

### What there is

| | What it does | What is known of it |
|---|---|---|
| **`C_Intl`** | `ToLower`, `ToUpper`, `FoldCase`, `Normalize`, `CompareStrings`, `FindStringMatches`, `FindBreaks`, `Transliterate`, for every alphabet. Capitals and order follow a language: that of the game, or that of a context | documented in WoW Forever and retail, all "may return nothing"; not in the files of Classic. Published addons use it: BugSack, Total RP 3, Details, Questie on Forever (read) |
| `strlenutf8`, `strcmputf8i` | the number of letters; an order without capitals | in the list of functions of WoW Forever; Accord uses the second |
| `string.lower`, `string.upper` | A to Z, and the rest as the computer is set | the defects above |
| [UTF8](https://github.com/Road-block/UTF8) (MIT; its older part has a BSD licence) | small, capital, length, cut, with tables | 61 KB; it writes in the global `string`; it takes no accent away (read) |
| LibLocaleOverride | among others, a text cut in pieces of so many bytes | above (read) |
| LibTranslit | Cyrillic written in Latin | LGPL-3.0 (read) |

### Measured

| What tables of our own would cost, for Latin, Greek and Cyrillic | |
|---|---|
| small letters of 529 capitals | 82 KB of memory |
| no capitals and no accents, 841 letters | 84 KB |
| 1,000 names through either | 1.55 ms |

It is cheap. What it costs is the care: which letters are in it, and the languages that nobody thought of, as happened to the one addon that has such a table.

### What each released addon would gain

| | Today | With the page | What would differ | Can it live with it? |
|---|---|---|---|---|
| **Accord** | its tables | Greek, Vietnamese and every other alphabet in its searches; one plain cut in place of the copies. The cut that knows colours and links stays its own | the order and the results of some searches. Its answers to a quiz are compared by a key that must be the same on every client: that one stays its own | yes |
| **Threatwarden** | a cut that works, a report corrected | nothing | nothing | it stays as it is |
| **Unspoken** | ASCII and western Latin | a filter that forgets accents; capitals in the languages that others add | nothing it saves | yes |

A module would give them the same.

### Decision: a page

**No module.** [The page *Letters and accents*](../wiki/Letters-And-Accents.md) says which function of the client to ask, with about 45 lines: `lower`, `upper`, `speak` for the language of the capitals, `key` for a search, `clip` in bytes, `first` in letters.

1. **The client does it**, with the tables of Unicode that Blizzard keeps up to date, for all the alphabets. A module would be a thin cover on it.
2. **What the client does not do is short**: `FindBreaks` gives every place where a text can be cut, and a cut in bytes is six lines without it, and taking the accents away after `Normalize` is two.
3. **Without `C_Intl` a module would need the tables**, and only on clients that no addon of the owner supports and that UTF8 covers.

**What speaks for a module, and was weighed:** all five addons need some of it, all five had a defect, and the cut is copied everywhere. A copy of six lines that is right does no harm; the defects came from `string.lower`, from `%w` and from
tables that were not complete, and the page answers all of them.

**When to ask again:** if the check in the game says that `C_Intl` is not there, refuses addons, or is much slower than the tables, because then tables of our own are needed and a module is the place for them; or if the library
begins to support Classic.

## Hashes

### Who needs it

| | What for | Today |
|---|---|---|
| **Accord** | names for its records, a signature with a shared secret, one summary of all its data to compare with others, random numbers | SHA-256, HMAC, a fast sum, about 60 uses; and signatures with a public key (Ed25519, with SHA-512), in files of their own. About 4.8 ms for each KB of SHA-256, which its authors measured in the game, so it hashes in slices |
| **Threatwarden**, **Unspoken**, FDCP | — | none |
| Prestige | the same as Accord, whose file it adapted | SHA-256 |

**The client's `bit` library matters:** it has not every function that others have. `bit.ror`, `bit.rol` and `bit.tobit` are missing on WoW Forever, and SHA-256 is all rotations. Accord's took them for granted, and likes, polls and other parts that hash failed in the game, while its tests on
a computer passed. Prestige met the same defect with the same code. Both corrected it.

### What there is

| | What it protects from | |
|---|---|---|
| CRC-32, at the end of the client's Gzip ([ADR 0013](0013-no-codec-and-a-page-on-texts-of-other-players.md)) | an accident | in the client; 32 bits |
| Adler-32, in LibDeflate | an accident, less well | zlib licence |
| a fast sum (`sum * 33 + byte` from 5381, modulo 4294967291) | an accident, less well | six lines. Of two invented texts, `paid 1B gold` and `paid 0c gold`, the sum is the same, 2414631771 (measured): it was looked for, and easy to find |
| **LibHash-1.0** (MIT, 58 KB, last change in 2020) | with a secret, somebody who wants to do harm | SHA-256 and others, HMAC. It does the rotations with arithmetic and tables and does not need `bit` (read, not run) |
| pure_lua_SHA, `sha2.lua` (MIT, 276 KB) | the same | the source of LibHash (read, not run) |

There is no hash among the documented functions of the client.

### From whom it protects

- **From an accident**, a lost piece or a changed letter, any sum is enough: CRC-32 is there already.
- **From somebody who wants to do harm, a hash alone protects from nothing.** Who changes a text computes its new hash, SHA-256 too. It helps only together with something they cannot change or do not know: a hash that came another way,
  a secret (HMAC), or a signature with a key that only the author has, of which everybody knows the public half. A secret given to a whole guild is known to everybody in it, and is in their saved files. For what comes straight from its author, the name of the sender, which the server sets, is a better proof and costs nothing. It says nothing
  of a record that others pass on: there Accord needs its signatures, and LibHash has none.
- **As a key for a table** (is this record the same?) a fast sum gives two different things the same name sooner or later, or on purpose. The text itself is a key without that defect.

### Decision: nothing

**No module and no page.** Not needed, and documented here.

1. **One released addon uses it, signatures included, and has it**, corrected and with tests. The other two hash nothing.
2. **For everybody else there is a library**, LibHash, with a licence that suits, and the CRC-32 of the client for accidents.
3. **A module cannot take Accord's place:** what its hashes give is in saved files and in messages. It could only give the same bytes, more code for no gain.

What a page would say is in the paragraph above, and [Texts from other players](../wiki/Texts-From-Others.md) says already that a checksum stops accidents and nothing else.

| | Today | With a module | Can it live without? |
|---|---|---|---|
| **Accord** | its own, corrected | the same bytes | yes |
| **Threatwarden**, **Unspoken** | nothing | nothing | yes |

**When to ask again:** if a released addon of another kind needs a signature, or if Prestige is released with its copy and one of the two finds a new defect: two copies of the same code to correct are the reason for a module.

## Alternatives considered

- **One module *Text* with all three.** Its job would need an "and" ([How the modules are built](../STRUCTURE.md#a-module)).
- **A module that only covers `C_Intl`**, and answers with A to Z where it is missing. It hides a difference that the addon should know: on Classic a search would find less, and nobody would say so.
- **The plurals as a table of rules in the page.** Accord has them for five languages. The client has them for all, and a copied table is wrong for the language nobody tried.
- **`Transliterate` in place of the key**, so that `Москва` is found with `moskva`. More than anybody asked, and it depends on more of the client. An addon can add it.
- **`FindStringMatches` in place of the key.** It looks for a text in another without accents, in one call. For a list of 1,000 rows it is 1,000 calls at each letter typed; a key is made once.

## Consequences

- **M5 is closed with no module and no release of its own.** M5.2 is not needed; M5.3, manual and checks for the game, is done here. The next step is [M6.1](../roadmap/M6-stable.md).
- The code of the pages is copied: a correction does not reach who took it. The changelog names a correction.
- The pages depend on `C_Intl`. On Classic the letters are A to Z only and the counts are 1 and the rest, and the pages say so.

## To check in the game

In `/aztest session` ([M5](../checklists/M5.md)), one client, nothing sent, no `/reload` more: the code of *Letters and accents*, word for word, on the real `C_Intl`; the plurals of Russian on a client that speaks another language, with
the locale written `ru_RU`, as the page *Languages* writes it; what it answers to `ru-RU` and `ruRU`; the capitals of Turkish and Greek; the signs of numbers in three languages; what `string.upper` does to an accented letter; the two orders; the time of 1,000 keys; the functions of `bit`.

The page *Languages* itself is not run in the game: beyond `C_Intl` it uses nothing of the client but `GetLocale`. **Not measured, and not known:** the speed and memory of LibHash, UTF8 and LibLocaleOverride. They were read, not run.

## The second look

Somebody who had not taken part read this record, the pages and the sources, and looked for a need that was missed, a claim without proof and a decision that the facts do not support. 24 claims were found right, and nothing that proves the need of a module. What was not right:

| Found | Now |
|---|---|
| "ask again if two released addons take the code": this record and the page on adoption say that they keep theirs, so it could never happen | FDCP, Prestige, another addon, or one defect in two copies |
| "libraries in common use do most of it" is not true for the two addons with the need | that reason is only for others; what decides is that nobody gains, and the test of ADR 0012 is said to speak for a module |
| capitals followed the language of the game and not of the addon: `istanbul` in Turkish | `speak` on the page, a test in Turkish and Greek, a line for the game |
| `Count` raised while the files load; a file without `return` was silent; a locale refused by the client stopped the addon; Italian signs in an English sentence | corrected, each with a test |
| `clip` with a limit below 0 gave some of the text | gives nothing, with a test |
| `CompareStrings` may give nothing, and a sort would stop | the page writes `or 0` |
| Accord's cut also knows colours and links | said: only the plain copies would go |
| Accord also signs with public keys, and the sender's name proves nothing of what others pass on | said; the decision stays, as one addon needs it and has it |
| Threatwarden had a defect too, with names that end with an accent; Prestige and Unspoken need counts, FDCP searches; dates were missing; Unspoken recognises names in the client's language | in the tables; the pattern for a whole name and a line on dates are on the pages |
| `FindBreaks` cuts too; "one kept in memory" is two; how the fast sum begins; LibLocaleOverride has digits and a cut | corrected |

The figures of memory and time were not measured a second time by that reader.

## In the game, 2026-12-27

WoW Forever 1.60.1, one client in English, nothing sent. The code of *Letters and accents* passed: the search forgets capitals and accents and finds a part of a Chinese or Korean name,
small letters and capitals are right in Latin, Greek and Cyrillic, a cut at any byte leaves whole letters, and the plurals of Russian are those of Russian.

- **The locale is written `ru_RU`**, as the page does; `ru-RU` is understood too, `ruRU` is not: every number is `"other"`.
- Capitals follow the language asked for (`İSTANBUL`, `ΕΛΛΑΔΑ`), and so do the signs of numbers; Russian puts a no-break space between the thousands.
- **`string.upper` and `string.lower` changed `è` and `ж` rightly** there, which they do not on a computer. Only those two letters were tried.
- `strlenutf8` counts letters. `strcmputf8i` puts accented letters after `z`, `CompareStrings` next to their letter.
- The keys of 1,000 names took 11.4 ms, a little over the 10 that were expected, and a search among them 1 ms. What tables of Lua would take in the game was not measured.
- `bit` has no `ror`, `rol` nor `tobit`.

So `C_Intl` is there and does not refuse addons: the decision stays.
