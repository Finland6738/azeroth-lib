# K3 — The kit: widgets

**Goal:** the owner's addons share the widgets, not only the look.

**Exit criterion:** the five addons with an interface draw the common widgets from the kit, and no copy of them is left.

*State (2027-01-01): **moved.** The kit has its own repository, [azeroth-kit](https://github.com/Finland6738/azeroth-kit), and its `v1.0.0` is out; the steps and their state
are in [its roadmap](https://github.com/Finland6738/azeroth-kit/blob/main/docs/roadmap/K3-widgets.md). Below is the first plan as it was written here; its boxes are not kept up to date.*

### K3.1 — The common widgets
- Depends on: K2.R
- Scope: the thirteen every addon has (badge, button, card, choice list, dialog, text box, segmented buttons, select, slider, switch,
  tabs, thin bar, title bar), with menu, tooltip and scroll bar. One name for each option.
- Done when:
  - [ ] Each has tests: mouse, disabled state, long text, change of theme, a list that stays still under a dialog.

### K3.2 — The window
- Depends on: K3.1
- Scope: fits the screen, is moved and resized, remembers its place, follows a change of scale or resolution.

### K3.3 — Tables and the rest
- Depends on: K3.1
- Scope: data table, sheets, chips, short messages at the bottom, box to copy from, a font for each alphabet.

### K3.4 — Adoption
- Branch: one for each addon, in its repository
- Depends on: K3.1; each part when it is ready
- Scope: the order in [adoption](adoption.md). Unspoken is last: most of its widgets were written again with other names.

### K3.R — Release of the kit
