# 0004. Small modules for the behaviour of the client

- Status: Accepted (the owner's decision; the first module is in [ADR 0005](0005-timers-with-a-handle-of-the-library.md)). Amends point 3 of [ADR 0001](0001-independent-modules-next-to-ace3.md)
- Date: 2026-12-26

## Context

Point 3 of ADR 0001 keeps an addon's "list of client functions" out of the library. Read strictly, it also keeps out what every
addon has to learn about the client itself. The comparison of the owner's six addons shows the cost. According to the notes in
their code, on WoW Forever a timer is not a Lua table, the realm can be missing and a player can have a surname; each fact was
found in one addon and reached the others late, or not at all. These facts are the same for every addon on that client.

## Decision

1. A module may enter when it hides **a behaviour of the client that addons of different kinds must handle in the same way**. The
   first candidates:
   - timers with a handle that can always be cancelled, delayed work, work kept for the end of combat;
   - who the player is: name, surname, realm, and a key that works when the client gives no realm;
   - what is restricted now: combat, chat lockdown, the restrictions the client reports.
2. **A general list of client functions still stays out.** Wrappers for items, tooltips, spells, guild or loot remain in the
   addons: such a list is old at the next patch. *Safe* gives the way to call a function, not the functions.
3. Every fact about the client in a module names its source: seen in the game, with the client and the date, or read in an API dump
   and not checked. The mock client of the tests behaves in the same way.
4. The other rules of ADR 0001 do not change: each module has its own LibStub name, needs no other module and keeps no data of the
   addon.

## Alternatives considered

- **Put these in the kit of the owner's addons** ([ADR 0003](0003-one-library-for-everybody-one-kit-for-the-owners-addons.md)). They
  have nothing to do with the look or the process of a family, and other developers meet the same client.
- **One large adapter for the whole client.** The addons' own have up to about 3,000 lines each, and most of it serves one addon.

## Consequences

- A new fact about the client is corrected in one module instead of six addons.
- These modules follow the client, so they will need releases more often than Bus or Comm.
- Names, functions and split of the modules are decided in the specification of each, not here.
