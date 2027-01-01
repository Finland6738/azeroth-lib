# 0003. One library for everybody, one kit for the owner's addons

- Status: Accepted (the owner's decision; the kit's `v1.0.0` came out on 2027-01-01)
- Date: 2026-12-26

## Context

The owner makes six addons: Threatwarden, Unspoken, Accord, Finland Dragon Credit Points, Prestige and one that is not public. Their common
code was copied from one to the next and then changed in each. A comparison of the six on 2026-12-26 found:

- the interface kit (theme, motion, widgets) in five copies, about 21,000 lines;
- the mock client and the test tools in four related copies, about 15,000 lines, and as many copies of the scripts and workflows;
- several versions of the event bus, the guarded calls, the timers, the saved variables, the send queue and the error report;
- fixes that reached one copy and not the others. Accord, Prestige and Threatwarden handle a timer of the client that is not a
  Lua table; Finland Dragon Credit Points, which has the older code, does not.

The owner wants a change to be made once. ADR 0001 made this library for any addon developer, and that stays true. The two aims
do not fit in one repository: a theme, a mock client and release scripts are of no use to a stranger who embeds a module, and
the copied code is GPL-3.0 while this library is MIT.

## Decision

1. **`azeroth-lib` holds the generic code that runs in the game**, under the MIT licence, with the rules of
   [ADR 0001](0001-independent-modules-next-to-ace3.md). The owner's addons use it like any other addon: no module knows them.
2. **A second repository, the kit** (working name `azeroth-kit`, GPL-3.0), holds what belongs to the family:
   - the interface: theme engine, the common themes, motion, widgets, shared media;
   - the development tools: mock client, test harness, checks, packaging and release scripts, reusable workflows.
3. **The interface kit is not a LibStub library.** Its files are embedded in each addon and run with that addon's own namespace.
   LibStub gives every addon the newest copy of a name: the release of one addon would change the look of the others, without a
   test, and all of them would share one chosen theme.
4. **Nothing to install.** Library and kit travel inside the package of each addon. Because of them no addon comes to
   depend on another one, on a separate library addon or on a load order.
5. **Each addon names one tag** of the library and one of the kit, and changes it in a pull request of its own.
6. **An addon keeps its own code until the module that replaces it is released** and the addon's tests pass with it. Until then a
   fix found in one copy is carried to the others by hand, and to the module when there is one.
7. **Licence.** Code of the addons that moves here is published here under MIT by its author. Before a file moves, its history is
   checked: code of somebody else needs their consent. An addon under GPL-3.0 can embed MIT code.

## Alternatives considered

- **Everything in this repository.** One place, but it mixes two licences, and every release of a script or a colour would be a
  release for the developers who only use a module.
- **Interface as a LibStub module.** One copy in memory, with the defects of point 3; every option of every widget would also be
  frozen at its first release.
- **A separate library addon.** One more thing for players to install and keep up to date.
- **Go on with copies.** No work now, and the fixes keep getting lost.

## Consequences

- A change is written and tested once. Each addon still has to raise its tag and be released to give it to its players.
- For the modules of this library the tag is not the whole story: in the game the newest embedded copy serves every addon. What was
  released must go on working ([rule 5 of the roadmap](../../ROADMAP.md#rules-for-every-step)).
- The addons that ruled out a shared library (Accord, Threatwarden, Prestige, Unspoken) change that decision in their own ADRs.
- The kit repository, its first content and the order of the work are for the roadmap.
