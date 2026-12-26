# Adoption in the owner's addons

Which addon takes what, and in which order. Any other developer can ignore this page: the modules know nothing of these addons
([ADR 0003](../adr/0003-one-library-for-everybody-one-kit-for-the-owners-addons.md)).

## Rules

1. The work is done in the addon's repository, with its own rules, tests and release.
2. One pull request replaces one thing: the old code goes away in the same pull request that brings the module.
3. The module is taken from a tag. The addon's tests pass before and after; what the player sees does not change, or the change is in the
   addon's changelog.
4. An addon takes only what it uses.
5. Its working instructions stop saying "copy from the other addon" with its first module.

## Order

| Addon | Library | Kit | Notes |
|---|---|---|---|
| **Finland Dragon Credit Points** | **first for M1** (*Bus*, *Comm*, *Timers*), M2, M3, M4 | tools, then look and widgets | uses AceDB: M3 says how the two live together |
| **Prestige** | M1 (*Bus*, *Timers*), **first for M2 and M3** | **first for K1, K2 and K3** | sends no messages: no *Comm*, no *Outbox* |
| **Threatwarden** | M1 (*Bus*, *Timers*), M2, M3, *Jobs* | tools, then look and widgets, compact style | no network: *Comm* and *Outbox* are not embedded |
| **Accord** | M1, M2, M3, **first for *Jobs***; *Outbox* after Finland Dragon Credit Points | tools, then look and widgets | the largest; the packets of its guild engine stay its own |
| **Unspoken** | *Timers*, M2, M3, *Jobs* | tools, look, widgets **last** | first a step that adds LibStub and puts libraries in its package; keeps its own event bus |
| **Chronicle** | M2, M3 | tools | needs Unspoken, and can use the modules embedded there |

The first addon of each part is the pilot: the others start when its release has been in the players' hands without a defect of the
module.

## What stays in the addons

The guild protocol and its data, threat and recordings, credits and loot, ranks and badges, the narrator, the phrases and its event bus,
the settings, each addon's own theme, and the wrappers of client functions that one addon needs.
