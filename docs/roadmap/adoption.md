# Adoption in the owner's addons

Which addon takes what, and in which order. Any other developer can ignore this page: the modules know nothing of these addons
([ADR 0003](../adr/0003-one-library-for-everybody-one-kit-for-the-owners-addons.md)).

## When

**After the library, not during it** (the owner's decision, 2026-12-27). The released addons work and people use them, so no addon moves to
the library before the gate [M6.3](M6-stable.md) is passed: every module built, all of them checked in the game in one session, no
known defect. **The gate was passed on 2026-12-27, with `v0.5.0`: the work here has begun.** Each addon starts with a plan and no code: every
module is weighed against the code it would replace, and may be refused.

One addon was moved before this decision: Finland Dragon Credit Points took *Bus*, *Comm* and *Timers* (M1.6), in no public release. Its port
started again on 2026-12-31 and added *Store* ([below](#where-each-addon-stands)).

## Rules

1. The work is done in the addon's repository, with its own rules, tests and release.
2. One pull request replaces one thing: the old code goes away in the same pull request that brings the module.
3. The module is taken from a tag. The addon's tests pass before and after; what the player sees does not change, or the change is in the
   addon's changelog.
4. An addon takes only what it uses.
5. A saved file and, where there is a network, a message of the addon's last release give the same with the new code as with the old.
6. Its working instructions stop saying "copy from the other addon" with its first module.
7. **Every release of the library goes into every addon that embeds it** (the owner's decision, 2027-01-01): one pull request in each, which raises
   the tag and runs the tests of what changed, also when the addon uses none of the modules that changed. What it cannot take, for example for its
   memory limit, is said to the owner. The addon's own release stays separate, with its own yes.

## Where each addon stands

On 2027-01-01, read in the main branch of each repository. All five pin **`v1.0.0`** there. **None of them was tried in the game with it.**

| Addon | Modules it loads | Its last release, and the library in it |
|---|---|---|
| **Accord** | *Comm*, *Jobs* | `v1.0.4`, without the library |
| **Threatwarden** | *Jobs* | `v1.3.0`, with `v0.5.0` |
| **Unspoken** | *Jobs*, *Store* | `v0.3.9`, without the library |
| **Finland Dragon Credit Points** | *Bus*, *Comm*, *Store*, *Timers* | `v1.0.5`, without the library |
| **Prestige** | *Bus*, *Client*, *Comm*, *Jobs*, *Report*, *Safe*, *Timers* | `v0.3.0`, without the library |

So every module is used by at least one addon, but only *Jobs* is in a released one.

## Order

First the addons that are released and in use, then the others. The owner chose **Threatwarden** to open, then Accord, then Unspoken. The
table says what each addon may take; its own plan decides.

**Since 2026-12-31 Finland Dragon Credit Points, Unspoken and Prestige have started too** (the owner's decision), at the same time and each in its own repository. They do
**only the port**: their other changes and open issues come after it. Each begins with a plan, and no code is touched before the owner's yes to it.

| Turn | Addon | Library | Kit | Notes |
|---|---|---|---|---|
| 1 | **Accord** | **only *Comm* and *Jobs***, by its plan ([below](#accord-the-second)) | tools, then look and widgets | the largest; the packets of its guild engine stay its own. Its queue stays above *Comm*, or follows [the page](../wiki/Send-Queue.md). Its texts stay as they are; [the page on them](../wiki/Texts-From-Others.md) is for its next protocol. Its languages and hashes stay; [the page on letters](../wiki/Letters-And-Accents.md) gives its searches Greek and Vietnamese, but the key of the quiz answers stays its own |
| 1 | **Threatwarden** | **only *Jobs***, by its plan ([below](#threatwarden-the-first)) | tools, then look and widgets, compact style | no network. Its languages stay; real plurals with `C_Intl` if wanted ([Languages](../wiki/Languages.md#counts-and-numbers)) |
| 1 | **Unspoken** | **only *Jobs* and *Store***, by its plan ([below](#unspoken-the-third)) | tools, look, widgets **last** | keeps its own event bus and its languages; [the page on letters](../wiki/Letters-And-Accents.md) for the filter of its menu |
| 2 | **Finland Dragon Credit Points** | **only *Bus*, *Comm*, *Timers* and *Store***, by [its decision](https://github.com/Finland6738/finland-dragon-credit-points/blob/main/docs/adr/0013-which-modules-of-azerothlib.md) | tools, then look and widgets | *Store* opens its saved data, with AceDB on top as before |
| 2 | **Prestige** | **all but *Store***, by [its plan](https://github.com/Finland6738/azeroth-prestige/blob/main/docs/roadmap/L-azeroth-lib.md) | tools, then look and widgets | the only one with *Safe*, *Client* and *Report*. Its plan also keeps the list of what it asks of the library |

**`v1.0.0` of the library waits for none of these** (the owner's decision, 2027-01-01, [M6](M6-stable.md)). It came out that day and is in all five, by [rule 7](#rules). Then each addon was read again, in its own
repository, for the old code that a module could still replace. **Little is left, and no module of the library has to change for it.** What the owner decided the same day:

| Addon | What is left | When |
|---|---|---|
| **Threatwarden** | reports, replay and graphs loaded only when they are opened, to make room for the kit | done on its main branch, 2027-01-01: after the login 4,230 KB and not 5,221, measured outside the game. Not tried in the game, not released |
| **Prestige** | the points of the first start given a little at a time, with *Jobs*; repetitions that always fail stop, with *Timers* | begun, after its step of M4 |
| **Accord** | the client's answer read also for the prefixes that do not pass by *Comm* | with the kit |
| **Finland Dragon Credit Points** | *Safe* for the values the game hides | with the kit |
| **Unspoken** | nothing for the library | — |

The whole test suite of each addon runs once, with its code finished, before its next release; in Prestige, before its `v1.0.0`.

The first addon to take a module is its pilot: the others take it when that addon's release has been in the players' hands without a
defect of the module. With the ports written at the same time this no longer holds back the code of a port; every release still has its own yes from the owner. The order for the kit, and its two rounds, are in [the kit's page on the addons](https://github.com/Finland6738/azeroth-kit/blob/main/docs/roadmap/K4-addons.md): Threatwarden is first.

## Threatwarden, the first

*Released on GitHub on 2026-12-28 with [its `v1.2.0`](https://github.com/Finland6738/azeroth-threatwarden/releases/tag/v1.2.0), which pins `v0.5.0` of the library:* [its decision](https://github.com/Finland6738/azeroth-threatwarden/blob/main/docs/adr/0039-only-jobs-of-azeroth-lib-is-taken-now.md) and
[its steps](https://github.com/Finland6738/azeroth-threatwarden/blob/main/docs/roadmap/M26-azeroth-lib.md), which are done and followed in that repository.

It takes one module of eight. It had 1 to 3 KB free under a limit of 5,210 KB that it did not raise then, and most of its own code already does
what the modules do. *Jobs* entered after a step that freed 35 KB, runs every long build, and the addon's own queue is gone. So the other
modules get no proof in a released addon from here. With `v0.7.1` it weighs 5,221 KB, and the owner raised the limit to 5,225 (2027-01-01).

Frames needed for recordings at the limits, measured by that repository outside the game, with the same results as its `v1.1.0`:

| Work | Before | With *Jobs* |
|---|---|---|
| Timeline | 32 to 36 | 15 to 16 |
| Report | 44 to 61 | 13 to 23 |
| Comparison of 20 fights | 621 | 202 |
| Export of the readings | 26 | 13 |
| Summary of a recording | 21 to 32 | 6 to 8 |

**In the game:** the owner used a build with *Jobs* on 2026-12-28 and found nothing wrong. Its checklist was not filled in point by point and no
time was written down, so the table above has no measure from the game.

Fewer frames, each with more work: the heaviest are at 830,000 to 870,000 Lua instructions, under its limit of 1,000,000. The times in milliseconds are still to
take ([its checklist](https://github.com/Finland6738/azeroth-threatwarden/blob/main/docs/checklists/M26.md)).

**What this taught about the library:**

- ***Jobs* needed no change**, but the addon wrote about 200 lines above it: a clock looked at every 100 small units, a job that holds itself, a
  reason to stop asked in each new frame, a frame left free for what shows the result, a sort that gives way. If Accord or Unspoken need
  the same, it belongs in the library or in its manual.
- ***Jobs* sees only its own work.** What a client timer does in the same frame is added to it, so the addon gives also its other heavy work
  to *Jobs*.
- **The weight of a module matters.** Loaded alone, in KB, on Lua 5.1 outside the game: *Safe* 17, *Bus* 20, *Timers* 28, *Store* 31, *Jobs* 35,
  *Client* 43, *Comm* 48, *Report* 76.
- ***Bus* keeps a table for each listener**, about 130 bytes, also when the listener has no owner. With 240 listeners the module cost 45 KB in
  all; a trial that keeps such a listener as the function alone gave back 31. It changes nothing that is promised, so it can also come after `v1.0.0`.
- ***Timers* asks the client for a new timer at each repetition.** An addon with ticks many times a second, which must create nothing, cannot
  use it for them.

## Accord, the second

*Its plan is [its decision](https://github.com/Finland6738/azeroth-accord/blob/main/docs/adr/0061-comm-then-jobs-of-azeroth-lib.md) and
[its steps](https://github.com/Finland6738/azeroth-accord/blob/main/docs/roadmap/M38-azeroth-lib.md) (2026-12-28), followed in that repository.*

It takes **two modules of eight**. The owner decided on 2026-12-28 to write both first and to try them in one session in the game; whether they come out in one release or in two is not decided:

1. ***Comm*, on its main branch since 2026-12-28**, in no release and **not tried in the game yet**. Accord is its pilot. The bytes on the wire are the same as before, so its
   versions still understand each other, and three rare defects go: two long messages that mixed and were both lost, half a message kept for the
   whole session, an urgent message that waited behind a long one. *Comm* needed no change.
2. ***Jobs*, on its main branch since 2026-12-29**, from `v0.6.0`, in no release and **not tried in the game yet**. It runs all the long work of Accord, under the 2 ms that Accord sets for itself, and
   waited for three additions here.

The other six stay out: Accord has code that does the same or more, and *Client* would change the keys of its saved data.

**What it asks of the library**, measured by that repository outside the game:

- ***Jobs*, wanted by the owner (2026-12-28), written on 2026-12-29 ([M6.6](M6-stable.md)), in `v0.6.0` and not tried in the game yet:** a limit in ms for one addon, under the common one, that can change while
  playing; and no work in the frames where no waiting job may run. With 200 jobs waiting in a fight *Jobs* cost 8,580 instructions a frame in Accord's measure, Accord's own code 28; measured here, 5,077 before and 97 now.
  The module weighs about 6 KB more, which matters to Threatwarden when it takes the next release.
- ***Jobs*, written on 2026-12-29 ([M6.7](M6-stable.md)), in `v0.6.0` and not tried in the game yet:** groups of jobs that wait at no cost. In an instance most of Accord's jobs wait until the player leaves. Held one by one they cost 32,746
  instructions a frame in Accord's measure, with 200 of them and a short job at work; with the group that it now stops at the door, 3,222, and 4,379 with its own code of before.
  A frame in which one of its jobs works still costs 400 to 700 instructions more than before, however many wait. The module weighs about 4 KB more again; the tests of Threatwarden's `v1.2.0` on long work pass with it, tried in a copy.
- ***Bus*, not decided:** with 630 listeners it holds 114 KB, Accord's own 64.
- ***Timers*, not decided:** 40 repetitions of one second ask the client for 2,400 timers a minute, where one repeating timer each is enough.

## Unspoken, the third

*On its main branch since 2026-12-31, from `v0.6.0`, in no release and **not tried in the game yet**:*
[its decision](https://github.com/Finland6738/azeroth-unspoken/blob/main/docs/adr/0069-the-port-to-azeroth-lib-takes-jobs-and-store-only.md), followed in that repository.

It takes **two modules of eight**, and says for each of the other six why not.

1. ***Jobs*** runs the change of area and the encoding in the background, in place of its own scheduler. Nothing was missing. Measured by that repository outside the game:
   about 3% more frames for a change of area, with the same longest slice.
2. ***Store*** loads its saved data. **It is the first addon that uses *Store*.** That repository compared it with its loader of before, outside the game, on files written by
   its releases from 0.2.1 to 0.3.8.

**What it had to keep on its side of *Store*:**

- **A number of the schema that is a text or has a fraction** (`"8"`, `8.5`) is a damaged number for *Store*. With `unnumbered = 0` data that is already new would go through all
  the steps again, so the addon makes the number whole before `Open`, and puts it back when the file is read-only.
- **`Fill` takes a list as a whole**: a list with missing entries is completed by the addon.
- **`problems` stops at 50** and names the type of a value, not the value: its debug report keeps a list of its own.
- **A part with a newer number is left out of the defaults** by the addon, and so is the `version` inside a part.

These are not defects: the [manual](../wiki/Store.md) says what a damaged number does. If a second addon needs the same, it belongs in the module or in its manual.

## What stays in the addons

The guild protocol and its data, threat and recordings, credits and loot, ranks and badges, the narrator, the phrases and its event bus,
the settings, each addon's own theme, and the wrappers of client functions that one addon needs.
