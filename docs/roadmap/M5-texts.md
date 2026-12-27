# M5 — Texts and languages

**Goal:** the remaining small pieces that several addons share, **if they are worth a module**: the language of the interface chosen
by the player, texts with accents, hashes.

**Exit criterion:** each of the three is a released module, or a documented *not needed*.

*State (2026-12-27): closed with no module ([ADR 0014](../adr/0014-no-module-for-languages-letters-and-hashes.md)): a page for languages, a page for letters, nothing for hashes. The lines
for the game passed on 2026-12-27 ([M6.3](M6-stable.md)).*

### M5.1 — Which ones are needed?
- Branch: `step/m5-1-feasibility`
- Scope: compare, for each, the addons' code with what is in common use:
  - **language:** AceLocale-3.0 follows the client; the addons also let the player choose, load only that language, fall back to
    English, use plural rules and write numbers;
  - **text:** cut, length and lower case of UTF-8, search without accents;
  - **hash:** SHA-256 and a fast hash, on a client whose `bit` library is not complete.
- Done when:
  - [x] An ADR says for each: a module, a page of the manual, or nothing, with the reasons: [ADR 0014](../adr/0014-no-module-for-languages-letters-and-hashes.md).

### M5.2 — The modules chosen
**Not needed:** none was chosen.

### M5.3 — Manual and checks for the game
Done with M5.1.
- Done when:
  - [x] The manual has [Languages](../wiki/Languages.md) and [Letters and accents](../wiki/Letters-And-Accents.md); every example runs in the tests, with texts in Latin, Greek, Cyrillic, Chinese and Korean.
  - [x] The test addon asks the client in the same command as the others: [M5](../checklists/M5.md).

### M5.R — Release
No module was built. The pages are of [`v0.5.0`](https://github.com/Finland6738/azeroth-lib/releases/tag/v0.5.0), after [M6.3](M6-stable.md).
