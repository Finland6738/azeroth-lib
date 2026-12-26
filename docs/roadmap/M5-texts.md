# M5 — Texts and languages

**Goal:** the remaining small pieces that several addons share, **if they are worth a module**: the language of the interface chosen
by the player, texts with accents, hashes.

**Exit criterion:** each of the three is a released module with an addon that uses it, or a documented *not needed*.

*State (2026-12-26): proposed, **feasibility first**. Nothing built.*

### M5.1 — Which ones are needed?
- Branch: `step/m5-1-feasibility`
- Scope: compare, for each, the addons' code with what is in common use:
  - **language:** AceLocale-3.0 follows the client; the addons also let the player choose, load only that language, fall back to
    English, use plural rules and write numbers;
  - **text:** cut, length and lower case of UTF-8, search without accents;
  - **hash:** SHA-256 and a fast hash, on a client whose `bit` library is not complete.
- Done when:
  - [ ] An ADR says for each: a module, a page of the manual, or nothing, with the reasons.

### M5.2 — The modules chosen
- Branch: `step/m5-2-<module>`, one for each
- Depends on: M5.1
- Done when:
  - [ ] Tests with texts in Latin, Cyrillic, Chinese and Korean; hashes compared with published examples.

### M5.3 — Manual and adoption
- Branch: `step/m5-3-manual`, and one for each addon in its repository
- Depends on: M5.2

### M5.R — Release `v0.5.0`, only if a module was built
