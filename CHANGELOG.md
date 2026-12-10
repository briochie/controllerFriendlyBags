# Changelog

All versions up to the first repository commit were written by an AI model (Anthropic's Claude)
from the author's prompts, designs and in-game testing (see the AI disclosure in the README).

## 0.3 line (experimental: tabs are filters over one list in bag order)

- **0.3.18**: fix: with a vendor, bank, mail or trade window open, right-click and A (after Yes)
  on an item that isn't equippable are now a secure "use", the same call as the default bags, so the
  game can use the item when it decides to (for example applying a Mithril Spike to an item in the
  trade window), instead of showing "Interface action blocked". Equippable items are still moved by
  addon code (the secure action would equip them). A confirm with a secure Yes closes if its slot
  changes.
- **0.3.17**: fix: the subheading divider line uses the texture path Blizzard uses
  (Interface\\Common), so the line under each subheading shows.
- **0.3.16**: fix: subheadings in the Miscellaneous tab no longer merge items of different item
  types that share a subclass number; groups are ordered by type, then subclass.
- **0.3.15**: fix: with "Close in combat" on, a window opened again during combat now gets the
  normal lists, controller and buttons back when combat ends (it stayed in its combat state).
- **0.3.14**: readability refactor. Variable, function and field names spelled out; numbers and
  strings named (sizes, textures, frame names, secure attributes, bag IDs, tab keys). Saved setting
  keys and controller action names renamed, so **saved settings and controller buttons reset to
  defaults** on first load. No other behavior change.
- **0.3.13**: all strings moved to Locales/enUS.lua (standard WoW locale layout, English base);
  remaining hardcoded labels and formats moved there; string keys spelled out. No behavior change.
- **0.3.12**: comments corrected; version history moved to this file; in-game checks moved to
  TESTING.md; AI disclosure added to the README. No behavior change.
- **0.3.11**: special bag icon is 26 px, as tall as the Cleanup button.
- **0.3.10**: special bags show used / total slots, like "Used slots".
- **0.3.9**: special bags (mining, herb, enchanting, soul bags, quivers, ammo pouches) show their
  free space at the left of the banner, one icon per bag.
- **0.3.8**: the tooltip of a row follows what the row shows (no stale tooltip after selling).
- **0.3.7**: labels that have a game string use it (localized by the game), with English fallbacks.
- **0.3.6**: read cursor over readable items; cursor left alone while a spell waits for a target.
- **0.3.5**: a carried item goes into a specific empty slot, so the split half of a stack can be
  dropped (the game's put-in-bag functions stacked it back onto its locked source).
- **0.3.4**: New Items tab icon set to the delves-scenario-treasure-upgrade-2x icon file.
- **0.3.3**: tabs 20% smaller, still touching.
- **0.3.2**: New Items tab (below All Items) holding a hidden combat buffer for loot picked up in
  combat; tabs with no items hidden again; "Empty" rows removed outside combat; carried items go
  to the first free slot from any drop, click, A or X.
- **0.3.1**: empty slots show their bag's icon; Cleanup allowed in combat; subheadings restored
  (grouped in bag order).
- **0.3.0**: new design built on 0.2.62: one list in bag order, tabs as filters, fixed tab strip
  with grayed-out empty tabs, empty slot rows, combat rows for empty slots, search switches to
  All Items, Cleanup button. Subheadings and alphabetical sorting removed.

## 0.2 line (sorted lists per tab)

- **0.2.62**: rows refresh when the window opens in combat; split respects bag families; tab click
  during a search rebuilds all lists; Waylaid Crates (pending spell targets) can be filled.
- **0.2.61**: cleanup: shared widgets, layout constants, slot helpers, table-driven settings.
- **0.2.60**: LB/RB glyph arrows replace the glow; LB/RB now reach the true ends of the tab list.
- **0.2.59**: cleanup: renames and function labels ([secure], [combat-safe], [ooc], [login]).
- **0.2.58**: larger LB/RB glyphs at the tab flyout ends in the Gamepad UI.
- **0.2.57**: cleanup: secure controller documented, snippets gathered as named constants.
- **0.2.56**: fix for window creation failing after the file split.
- **0.2.55**: cleanup: UI.lua and Data.lua split into the current files.
- **0.2.54**: comparison tooltips no longer stay up for items without a comparison.
- **0.2.53**: cleanup: dead code and template fallbacks removed.
- **0.2.52**: tab click during a search updates the selection and bindings.
- **0.2.51**: combat reserve rows only in All Items (never a hidden row with an item).
- **0.2.50**: combat reserve rows for items picked up in combat.
- **0.2.49**: rows update in combat (weapon swaps).
- **0.2.48**: new tab order; subheadings setting.
- **0.2.47**: tab tooltip offset matches Blizzard's side tabs.
- **0.2.46**: tab tooltips restored.
- **0.2.42 to 0.2.45**: tab flyout edge fades (gradient masks); whole-tab scrolling tried and dropped.
- **0.2.38 to 0.2.41**: tabs drawn with Blizzard's LargeSideTabButtonTemplate art and values.
- **0.2.35 to 0.2.37**: tooltip placement rewritten; tab names and icons; tab size and spacing.
- **0.2.0 to 0.2.34**: secure rework for in-combat mouse and keyboard use, keyring support,
  left tab flyout, cooldowns, new-item marks and glows, bag icons and bag hover, list fades, drop to
  free slot, tooltip placement, sell cursor, Gamepad UI glyphs and legend, sounds.

## 0.1 line

- First build from the requirements: top tabs, scroll bar, sounds, currencies, used-slot count,
  close-in-combat setting.
