# K1 — The kit: tools and mock client

**Goal:** the kit repository exists ([ADR 0003](../adr/0003-one-library-for-everybody-one-kit-for-the-owners-addons.md)), and the
owner's addons take their development tools and their mock client from it.

**Exit criterion:** one addon runs its tests and publishes a release with the tools of the kit at a tag; a wrong habit of the mock
client is corrected in one place.

*State (2027-01-01): **moved.** The kit has its own repository, [azeroth-kit](https://github.com/Finland6738/azeroth-kit), and its `v1.0.0` is out; the steps and their state
are in [its roadmap](https://github.com/Finland6738/azeroth-kit/blob/main/docs/roadmap/K1-tools.md). Below is the first plan as it was written here; its boxes are not kept up to date.*

### K1.1 — The repository
- Scope: created by the owner, or with their go-ahead: name, public or private, licence (GPL-3.0). Decisions, checks, and a settings
  file in each addon with what differs: name, folders, languages. How an addon gets the tools at a tag.
- Done when:
  - [ ] An ADR of the kit says how the tools and the interface files reach an addon, and how the tag is raised.

### K1.2 — The simple tools
- Depends on: K1.1
- Scope: fetching the libraries, wiki publication, release notes, shipping a step, the documentation rule, installing in the game folder.
  Each starts from the best copy and takes the corrections of the others: notes cut at the length GitHub accepts, links that work
  outside the repository, shipping from a second working copy, settings files with a BOM or a `%`.
- Done when:
  - [ ] Each tool has a test of its own and no name of an addon in its code.

### K1.3 — The workflows
- Depends on: K1.2
- Scope: reusable workflows for documentation, wiki and release. **No workflow runs the tests:** they run on the computer of who
  works, before the merge. A pull request that raises the tags of the library and of the kit in each addon.
- Done when:
  - [ ] No workflow of an addon runs the tests, and no check that does not run is required.

### K1.4 — The mock client
- Depends on: K1.1
- Scope: a strict core (Lua environment, clock, timers, frames, secret values, chat), files for a domain (guild, group, encoding), and
  the addon's own files loaded last. Today each copy knows facts the others do not: a timer's handle that is not a table, functions of
  Lua the client does not have, how secret values answer `type`.
- Done when:
  - [ ] Each fact has its source and a test, and the tests of this library run on the same mock client.

### K1.5 — The larger checks
- Depends on: K1.2
- Scope: the package check and the documentation check, with the rules of each addon in its settings.

### K1.6 — Adoption
- Branch: one for each addon, in its repository
- Depends on: K1.2 to K1.5
- Scope: the order in [adoption](adoption.md). Unspoken keeps its own mock client and takes its facts.
- Done when:
  - [ ] The addon's tests pass on the new mock client. A test that fails there shows a real defect or a wrong fact, and is settled
    before going on.

### K1.R — First release of the kit
