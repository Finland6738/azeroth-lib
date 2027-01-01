# K2 — The kit: theme, motion and keys

**Goal:** the base of the interface, five copies today, comes from one place.

**Exit criterion:** Prestige draws its windows with the theme and the motion of the kit and looks as before.

*State (2027-01-01): **moved.** The kit has its own repository, [azeroth-kit](https://github.com/Finland6738/azeroth-kit), and its `v1.0.0` is out; the steps and their state
are in [its roadmap](https://github.com/Finland6738/azeroth-kit/blob/main/docs/roadmap/K2-look.md). Below is the first plan as it was written here; its boxes are not kept up to date.*

### K2.1 — Specification
- Depends on: K1.1
- Scope: how the files run in the addon's own namespace, and what the addon gives them: settings (theme, colour vision, effects,
  animations, font, size), folder of the media, prefix of the global names, its own theme, texts, the secret-value and combat checks. One style
  for a compact window and one for a full one.
- Done when:
  - [ ] An ADR and a page of the look: tokens, themes, rules, and what an addon may change.

### K2.2 — Theme, media and motion
- Depends on: K2.1
- Scope: the common themes (Nebula and Aurora, with the corrected colours of the states), colour vision, shapes, fonts, icons and what
  makes them; motion, from the copy that does not move a panel when it opens twice in a row.
- Done when:
  - [ ] Contrast is computed by a test for every pair of text and surface, in every theme.

### K2.3 — Escape and the keyboard
- Depends on: K2.1
- Scope: one press of Escape closes one thing, the topmost; no protected call when a fight starts with a menu open.
- Done when:
  - [ ] Tests cover a menu over a dialog over a window, and combat that starts with each of them open.

### K2.4 — The pilot: Prestige
- Depends on: K2.2 and K2.3
- Scope: Prestige first, because its copy is the closest to the one most of the kit comes from.
- Done when:
  - [ ] Its tests pass, its design previews do not change, or the change is wanted.

### K2.R — Release of the kit
