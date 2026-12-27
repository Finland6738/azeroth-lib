# 0013. No Codec: a page of the manual on the texts of other players

- Status: Accepted (steps M4.5 to M4.7; [`C_EncodingUtil` tried on WoW Forever](#in-the-game-2026-12-27) on 2026-12-27, which gives a reason to
  [ask again](#1-no-module) about `sound`)
- Date: 2026-12-27

## Context

*Comm* has no checksum, so a lost piece can give a wrong text. The roadmap proposed a module *Codec* that refuses a text that arrives damaged, with a reason. The question
of [rule 3](../../ROADMAP.md#rules-for-every-step) comes first: does something in common use do it already, or is a page enough? [ADR 0012](0012-no-outbox-and-few-pieces-at-a-time.md)
also left here the limit on what one sender can make an addon decode.

Read for it, on the main branches of 2026-12-27 and by reading only: Accord, Threatwarden and Unspoken, released and in use, then Finland Dragon Credit Points (FDCP) and Prestige;
their changelogs and issues. The addons are GPL-3.0: their needs were taken, not their code.

### Who reads a text of somebody else

| | Messages | Texts a player pastes | Checksum | Limits |
|---|---|---|---|---|
| **Accord** | `Net/Codec.lua`: version and type in clear, then CBOR, Deflate, Base64 of the client. Its guild engine has packets of its own, numbered, with signed contents | a backup, a guild logo, an officer's key | the pasted ones, each its own; not the messages | text, data after decompression, depth, bytes for each sender |
| **Threatwarden** | none | none: it writes CSV and text for other programs, and reads nothing back | | |
| **Unspoken** | none | none | | |
| FDCP | a copy of Accord's, says the file | a configuration, a backup | none | messages as Accord, without depth; a pasted text up to 8 MB, and no limit after decompression (its issue 205 is open) |
| Prestige | none yet | none | | its plan adapts Accord's |

So of the released addons **one** has the need, and it has met it already. None uses AceSerializer, LibSerialize or LibDeflate. No closed issue of the released addons is about a damaged text that was
taken for good. The losses that were seen were of whole messages that mixed, and *Comm* prevents those ([ADR 0001](0001-independent-modules-next-to-ace3.md)).

### What there is, measured

Lua 5.1 on a computer, invented data: 120 members of a guild (10.5 KB of CBOR). For the client's functions: the zlib of Python and a CBOR written in Lua, so **their times are not the
client's**. AceSerializer-3.0 of Ace3 r1403, LibSerialize v1.2.3, LibDeflate 1.0.2.

| | AceSerializer-3.0 | LibSerialize + LibDeflate, Deflate | the same, Zlib | `C_EncodingUtil`, as the addons use it | the page |
|---|---|---|---|---|---|
| Licence | that of Ace3 (BSD style) | MIT + zlib | the same | in the client | MIT, as this repository |
| Code to embed | 9 KB | 196 KB | 196 KB | none | about 110 lines |
| Text of 8 members, of 120 | 936, 14,220 | 319, 2,219 | 325, 2,225 | 406, 2,990 | 407, 2,995 |
| Write, read 120 | 1.8, 2.4 ms | 9.7, 3.3 ms | 9.7, 3.6 ms | 0.8, 1.0 ms | 2.2, 1.3 ms |

A wrong table read as good, of what was tried. Pieces are those of *Comm*, 245 bytes, of messages of 8 to 90 members:

| Damage | AceSerializer | Deflate | Zlib | client | the page |
|---|---|---|---|---|---|
| a piece lost | 31% | 0.2% | 0 | 0 of 24,300 | 0 of 34,080 |
| a piece doubled | 0 | 3.6% | 0 | 0 of 24,300 | 0 of 34,080 |
| two pieces swapped | 9.6% | 0.2% | 0 | 0 of 19,693 | 0 of 27,637 |
| begun as one message, ended as another | 64% | 0.4% | 0 | 0 of 23,760 | 0 of 33,319 |
| two pieces swapped, data that does not get shorter | | | | **57%** of 12,709 | 0 |
| one character changed, a text of 8 members | 58% | 26% | 0 | **11%** | 0 of 3,235 |
| one character changed, a short text | 51% | 36% | 0 | **39%** | 0, all of them |
| cut short | 0 | 0 | 0 | 0 | 0 |

None raised. The form that the addons use is safer than it looks for the accidents of a long message, because Base64 loses its step and Deflate its thread; that is luck and not a promise.
A single message arrives whole or not at all, so one changed character is an accident of texts that people copy.

Texts made to do harm. What is said of the client comes from Warcraft Wiki, which is written by players, and was not tried:

| | AceSerializer | LibSerialize + LibDeflate | client |
|---|---|---|---|
| Very deep | 5,000 levels read; more ends in an error it catches | 16,000 levels: an error it catches | an error past 100 levels |
| Very large after decompression | does not compress | 6 KB become 6 MB, 0.37 s of a stopped game, 22 MB of memory | 6 KB become 6 MB, about 6 ms; at most 1,032 times, and about 100 MB in one call |
| Millions of small entries | 16 KB of text: 1.5 MB | 16 KB: 2 MB | 16 KB: about 1.3 MB |
| A length that is not there | none in the format | caught | not said |
| Other | takes an infinite number, and a "none" (NaN) where the client writes it so | **75 bytes of tables shared 24 times: a walk of 6.4 s; a table inside itself** | a table said twice needs a tag, and tags are not supported |
| Size limited before the memory is used | the text itself | **no**: no option in either | **no**: only those 100 MB, which cannot be set |

## Decision

### 1. No module

**`AzerothLib-Codec-1.0` is not written.** [A page of the manual](../wiki/Texts-From-Others.md) gives the rules, and `write` and `read` of about 110 lines on *Comm*, *Safe* and the client. The tests run them as they are written there.

1. **The parts are in common use already.** The client packs, compresses and makes the text, and its Gzip ends with a CRC-32. With LibDeflate it is enough to use Zlib and not Deflate, at both ends.
2. **One released addon needs it, and has it.** Rule 2 of the roadmap asks for addons of different kinds.
3. **It would keep a format for ever.** What a module writes must be read by every later version of it, by every addon. A page binds only the addon that takes it, and each of those that need it already has a form of
   its own in the hands of its players, which no module could read for it.
4. **Nothing in it must be shared**: no frame, no channel, no list.

What speaks for a module, and was weighed: the look at the lengths (`sound`, 34 lines) is not a thing to write twice, and a correction of it would reach every addon. It answers a danger that nobody has met yet.

**When to ask again:** when the turn of FDCP comes and Prestige has its messages. If both take the code of the page, that is the module, and its format is proved; or if the check in the game says that the client cannot be
trusted with a deep or lying text, because then every addon that reads one needs `sound`. If it says the contrary, that the client refuses a lying length by itself, `sound` may go from the page and the length of the data is enough.

| Released addon | Today | With the page | What would differ | Can it live with it? |
|---|---|---|---|---|
| **Accord**, messages | its own codec, no sum | a sum, the look at the lengths before the client reads | a new version of its protocol, because the text begins otherwise; each message 7 bytes longer or so | yes, and also without. Not worth a new version by itself; when the next one comes for another reason |
| **Accord**, backup | a sum of 32 bits of SHA-256, limits after decompression | nothing it has not | nothing | it stays as it is |
| **Accord**, guild engine | packets of its own | nothing | nothing | it stays as it is ([adoption](../roadmap/adoption.md)) |
| **Threatwarden** | reads no text of others | nothing | nothing | nothing to do |
| **Unspoken** | reads no text of others | nothing | nothing | nothing to do |

### 2. The threat

**A checksum stops accidents and nothing else.** Who can write a text can compute its sum, and the code of every addon is public. Against harm there are: the limits, a budget for each
sender, the name of the sender, which the server sets, and the addon's look at each field. The page says it in those words.

### 3. The layer on the page

- **The form:** `format:digits:rest`. `format` is a number; the digits are the CRC-32 of `format:rest`, eight of them; in format 1 the rest is Base64 of Deflate of CBOR.
- **Which sum:** CRC-32, taken from the last bytes of `CompressString(text, Gzip)`, as RFC 1952 puts it there. It finds every change of up to four bytes in a row in what it covers, and anything else but one time in about 4,294,967,296. It is
  taken on the text and not on the data, so it is known before anything is unpacked, and it covers the format too. Less than 0.1 ms for 8 KB.
  Adler-32, in Zlib and in LibDeflate (0.14 ms for 8 KB in Lua), is weaker: three bytes in a row can change and leave it as it was, and of pieces that are swapped only half of it takes notice, one in 65,521. SHA-256 in Lua costs
  far more and stops no more, as there is no secret in it.
- **The order of `read`:** the form; the length of the text; the sum; the format; Base64 and Deflate; the lengths in the data; only then the client's `DeserializeCBOR`; and it must be a table.
- **Limits:** 8 KB of text, 16 KB of data, 8 tables one inside the other. A number of entries is not needed: each takes a byte at least. `sound` reads the CBOR without making a table and refuses also a number
  that is infinite or none, anything after the one value, and what the client never writes: tags, and texts and tables that do not say how long they are.
- **The reasons:** `"foreign"`, `"size"`, `"damaged"`, `"newer"`, `"limit"`, `"data"`. A damaged number of the format says `"damaged"`, so nobody is told to update because of a lost piece.
- **`write` refuses what the others would refuse**, with the same `sound`, and looks at the table before the client gets it (`room`): what cannot be sent, more than 8 levels, more entries than bytes. `Safe.Copy` finds
  the secret values, and is not enough: it reads a table that is there twice only once, and does not say that one is inside itself.

### 4. A form that can grow

`format:digits:` never changes; the rest belongs to the format, any bytes. So an older version tells a newer text from a damaged one. New fields need no new format. Another sum would need another beginning: the older versions would say
`"damaged"` or `"foreign"`, and not `"newer"`.

**What the addons released stays readable by their own reader**, which `read` leads to with `"foreign"`. It looks at the form before the length, so a long old text is `"foreign"` too. Tests with invented texts in the form of Accord show both directions: the new code does not take an old text for its own, and
an old version drops a new one without an error. The page says how to change over: read both, a new prefix or the old form until nobody needs it, the reader of a backup for ever.

### 5. What one sender can make an addon decode

**In the addon, before `read`;** ten lines on the page: 64 KB a minute for each sender, a text counted as 1 KB at least, the rest dropped unread.

- **Not in *Comm*:** it does not know what a text costs, which kinds the addon expects, nor who may send much: in a guild an officer sends a history, a stranger nothing. It limits what is kept while it arrives. An option
  can be added later without breaking anybody. One addon has such a budget, tied to its sync and its quarantine.
- **Not in *Jobs*:** a job is a promise to do the work; the point is not to do it.
- **Why 1 KB at least:** 63 bytes can hold 16,381 empty tables, as much work as any text of 8 KB. So one sender costs at most 64 texts a minute: 0.3 s of `sound` and about 80 MB of tables that come and go, and
  what the client takes to make them. Eight texts of 8 KB that grow to 6 MB each cost less. The game delivers about one message a second of a prefix from each sender, but for whispers.
- The minute is the same for all senders and begins anew at once, so around its end the double can pass. A sliding one needs a list for each sender and stops nothing more.

### 6. No slices

The client's functions cannot be cut, and Lua cannot stop them. What is written in Lua takes 0.5 ms for 10 KB of data, and 5 ms for the worst 16 KB. So there is no `yield`: a smaller `MAX_DATA` is the
answer for who wants less. What is done with the table goes to [Jobs](../wiki/Jobs.md). LibSerialize can work in slices; LibDeflate cannot, and it is the slower of the two.

### 7. What cannot be sent

| Value | `write` | `read`, of a text made by hand |
|---|---|---|
| a function, a table as a key | `"data"`, by `room`: the documentation does not say what the client does with one | not in CBOR; a table as a key is given to the client, inside the limits |
| a secret value | `"data"`: `Safe.Copy` finds it before the client is asked | *Comm* gives none |
| infinite, or none (NaN) | `"data"`, by `sound` | `"limit"` |
| a table inside itself, or more than 8 deep | `"limit"`, by `room`: the client is never given one | `"limit"`: too deep, or a tag |
| a table that is there twice | written twice; when it doubles at each level it comes to the limit | |
| a list with holes, numbers and names mixed | not promised | |

## Alternatives considered

- **The module, for others than the owner's addons.** It could be: the library is for everybody. But nobody asked, and a format is the one thing that cannot be taken back.
- **Only one word, `Zlib` for `Deflate`,** and let the client find the damage. The smallest of all, and right for LibDeflate. Warcraft Wiki says that `DecompressString` looks at the sum and raises. But it finds
  the damage only after unpacking, does not cover the version, so a damaged number would tell the player to update, and is not there in a pasted text that is not compressed. What is spared is five lines: the limits and `sound` stay.
  The check in the game asks what the client does.
- **A sum written in Lua.** Eight lines more to copy, for a client without Gzip that is not known to exist.
- **The size after decompression, written in the text.** Who wants to do harm writes a small one.
- **No compression at all.** Then nothing can grow. The page advises it for what a player pastes; for messages the client lets through one piece a second, and Deflate makes them three times shorter.
- **A check in *Comm*.** Its pieces are those of AceComm-3.0, and another version would not understand them ([ADR 0001](0001-independent-modules-next-to-ace3.md)).

## Consequences

- M4 ends with one module, *Jobs*, *Comm* corrected and two pages.
- The code of the page is copied: a correction does not reach who took it. The page says so by being a page, and the changelog names a correction.
- An addon that uses it depends on `C_EncodingUtil`. The page names the libraries for a client without it.

## To check in the game

In `/aztest session` ([M4](../checklists/M4.md)), one client, nothing sent: the code of the page, word for word, on the real functions; whether Gzip ends with the CRC-32; how a table begins in CBOR, because `sound` refuses tags; the
times; and what the client does with a damaged Base64, Deflate, Zlib and CBOR, with a million entries that are not there, 60 levels and 101, a table said twice, a function, NaN and infinite.

Not tried on purpose: a table inside itself given to `SerializeCBOR`, and thousands of levels given to `DeserializeCBOR`. Warcraft Wiki says that both end in an error; if it is wrong, the client might stop. The code of the page
gives it neither.

## The second look

Somebody who had not read the reasons tried to get a damaged text accepted, to make `read` raise, and to make it take too much. **What held:** 119,668 damaged texts, none read; no text made `read` raise; nothing past the limits of size and
depth reached the client. What did not:

| Found | Now |
|---|---|
| `write` gave the client tables inside themselves, tables 60 deep, and tables that double at each level (20 of them: 4 s and 111 MB). `Safe.Copy` does not report them | `room` walks the table as the client will write it, before the client is asked |
| a text of 63 bytes costs as much as the worst of 8 KB, and 1,040 of them fitted in the budget: about 5 s of `sound` a minute | a text counts as 1 KB at least: 64 |
| an old text longer than `MAX_TEXT` was `"size"` and never reached its old reader | the form is looked at first; the page speaks of `maxBytes` and the budget |
| "one word is enough" with LibDeflate: the released versions could not read the new texts, nor the new version the old ones | the page says so, twice |
| five things "not known" that Warcraft Wiki says | read there, and named as what they are: said by players, not tried |
| with higher limits `write` stopped at 20,000 entries | `Safe.Copy` gets the limit of the page |
| `"data"` for a table that was only too big | `"limit"` |
| `sound` took CBOR that is badly made, in texts and tables that do not say their length | refused, as the client never writes them |
| "always found" for a change across the digits and what follows them: some change both in step, and Deflate stopped the one that was tried | the sentence says where it is true |
| the spaces that web pages put in a text stayed in it | the page takes out all that is not of the form |

Not changed: formats `0` and `01` are read as a table of format 1 would be. An addon that never wrote them loses nothing.

While these were answered, a test showed that `%w` depends on the system and may keep those spaces: the page names the letters one by one. And Warcraft Wiki marks `CompressString` as one that may return
nothing: `write` and `read` do not raise then either.

## In the game, 2026-12-27

WoW Forever 1.60.1, one client, nothing sent. The code of the page, word for word, passed: 5 tables of 5 came back, Gzip ends with the CRC-32, none of 421 damaged texts was read, and a text too
deep or lying about its length did not reach the client.

- A list of CBOR begins with `83`, a table with names with `a1`, an empty table is `80`: no tag, as the page expects.
- 120 invented members: 5,750 bytes of CBOR, 1,313 of Deflate, a text of 1,763. Writing 0.2 ms, reading 0.35 ms, the look of `sound` 0.72 ms.
- 6,113 bytes became a text of 6 MB in 17 ms.
- Damaged Base64 raises nothing and gives a short or empty text; a Deflate or CBOR text cut short raises, and so does a Zlib text with a wrong sum; bytes behind the end of Deflate or CBOR are ignored.
- **A list that says a million entries and has none raises, but only after 7 ms and with about 23 MB more in use:** the client makes room before it looks.
- 60 tables inside tables are read, 101 raise (the limit is 100); a table said twice (tags 28 and 29) and a function raise; NaN and infinite numbers go there and back; a list with a hole, and one with a name, came back the same.

**For [When to ask again](#1-no-module):** the client does not refuse a lying length by itself before it has used the memory, so `sound` stays, and every addon that reads CBOR of others
needs it. By the words there this is a reason to ask again if it should be a module. Nothing changes today: no released addon reads such a text with the page's code.
