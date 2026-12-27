# Adoption in the owner's addons

Which addon takes what, and in which order. Any other developer can ignore this page: the modules know nothing of these addons
([ADR 0003](../adr/0003-one-library-for-everybody-one-kit-for-the-owners-addons.md)).

## When

**After the library, not during it** (the owner's decision, 2026-12-27). The released addons work and people use them, so no addon moves to
the library before the gate [M6.3](M6-stable.md) is passed: every module built, all of them checked in the game in one session, no
known defect. If every check passes, the work here begins. Until then the addons are only read, to learn what they need.

One addon was moved before this decision: Finland Dragon Credit Points has *Bus*, *Comm* and *Timers* on its main branch (M1.6), in no
public release. It stays as it is and goes no further until its turn.

## Rules

1. The work is done in the addon's repository, with its own rules, tests and release.
2. One pull request replaces one thing: the old code goes away in the same pull request that brings the module.
3. The module is taken from a tag. The addon's tests pass before and after; what the player sees does not change, or the change is in the
   addon's changelog.
4. An addon takes only what it uses.
5. A saved file and, where there is a network, a message of the addon's last release give the same with the new code as with the old.
6. Its working instructions stop saying "copy from the other addon" with its first module.

## Order

First the addons that are released and in use, then the others. Which of the first three opens is decided at the gate.

| Turn | Addon | Library | Kit | Notes |
|---|---|---|---|---|
| 1 | **Accord** | *Bus*, *Comm*, *Timers*, M2, M3, *Jobs* | tools, then look and widgets | the largest; the packets of its guild engine stay its own. Its queue stays above *Comm*, or follows [the page](../wiki/Send-Queue.md). Its texts stay as they are; [the page on them](../wiki/Texts-From-Others.md) is for its next protocol. Its languages and hashes stay; [the page on letters](../wiki/Letters-And-Accents.md) gives its searches Greek and Vietnamese, but the key of the quiz answers stays its own |
| 1 | **Threatwarden** | *Bus*, *Timers*, M2, M3, *Jobs* | tools, then look and widgets, compact style | no network: *Comm* is not embedded. Its languages stay; real plurals with `C_Intl` if wanted ([Languages](../wiki/Languages.md#counts-and-numbers)) |
| 1 | **Unspoken** | *Timers*, M2, M3, *Jobs* | tools, look, widgets **last** | first a step that adds LibStub and puts libraries in its package; keeps its own event bus and its languages; [the page on letters](../wiki/Letters-And-Accents.md) for the filter of its menu |
| 2 | **Finland Dragon Credit Points** | *Bus*, *Comm*, *Timers* (on its main branch), M2, M3, M4 | tools, then look and widgets | uses AceDB: M3 says how the two live together |
| 2 | **Prestige** | *Bus*, *Timers*, M2, M3 | tools, then look and widgets | after its own M4, with three corrections of its own before that; its plan is written in its repository |
| 2 | **Chronicle** | M2, M3 | tools | needs Unspoken, and can use the modules embedded there |

The first addon to take a module is its pilot: the others take it when that addon's release has been in the players' hands without a
defect of the module. Which addon is first for the kit is decided with the kit.

## What stays in the addons

The guild protocol and its data, threat and recordings, credits and loot, ranks and badges, the narrator, the phrases and its event bus,
the settings, each addon's own theme, and the wrappers of client functions that one addon needs.
