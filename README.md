# briochie Controller Friendly Bags

A WoW: Forever addon. It replaces the bag window with an item list in tabs.
You can use it with a controller or with the mouse.

Version 0.3.18. The 0.3 line is an experimental design: tabs are filters over one list in bag
order. See [CHANGELOG.md](CHANGELOG.md) for the history and [TESTING.md](TESTING.md) for the
in-game checks.

## AI disclosure

All initial code in this addon was written by an AI model (Anthropic's Claude) through prompting.
The author designed the addon, made the design decisions, and tested it in the game; the AI wrote
the code, the documentation and the version history up to the first commit of this repository.
Changes made after that are noted here as the project goes on.

## Install

1. Put the `briochieControllerFriendlyBags` folder in `World of Warcraft\_forever_\Interface\AddOns\`
   (use the AddOns folder of your WoW: Forever installation).
2. Start the game and turn on the addon on the AddOns screen.

## What it does

- One list of your items in bag order: the backpack, then bag 1 to bag 4 (the order of
  Blizzard's combined bags). No sorting by name, and empty slots get no rows. Tabs filter this
  list; switching tabs never rebuilds anything.
- Subheadings (setting, on by default): item type tabs group items by subclass (Food & Drink,
  Potions, Cloth, Plate...), All Items and Junk group by item type, in the tab order. Items stay in
  bag order inside a group. A list with only one group has no subheading. The controller skips
  subheadings. With the setting off, the list is pure bag order.
- Icon tabs in a flyout on the left side of the window, drawn like Blizzard's side tabs
  (LargeSideTabButtonTemplate art at 80% size: icon 40 px, tabs 2 px apart), in this order: **All Items**,
  **New Items**, Consumables, Reagents, Weapons, Armor, Projectiles, Trade Goods, Recipes, Quest
  Items, Containers, Quivers, Miscellaneous, **Junk** (gray items, also in their type tab) and
  **Keyring** (the keyring's slots; keys show only there). Other item types show in
  Miscellaneous. Tabs with no items are hidden. Hover a tab for its name. The flyout scrolls when
  the tabs do not fit: LB / RB, the mouse wheel over the flyout, or the arrows, and tabs fade out
  at its top and bottom edges.
- New Items: every new item, in one flat list in bag order (no subheadings). New items also show
  in All Items and their type tab, with a glow. New marks clear when the window closes or when you
  switch away from New Items (hovering or selecting an item does not clear its mark). Only the
  stack that changed is new; moving or unequipping items does not make them new.
- Carrying an item (from a vendor, the bank or mail): dropping it on the window or clicking any
  row puts it in the first free slot that fits. With the controller, A or X does the same. A
  carried item never swaps with a row's item.
- Rows: icon, name (quality color), stack count, item level (equipment, setting, off by default),
  quest item mark, new item mark, cooldown swipe, and a gray icon of the bag that holds the item
  (setting, on by default).
- Special bags (mining, herb, enchanting and soul bags, quivers, ammo pouches): their free slots show
  at the left of the banner, one icon per bag with its used / total slots (like "Used slots"). Hover for
  the bag's tooltip. "Used slots" still counts every bag.
- Bag bar: while the mouse is over a bag button, the items in that bag glow (setting, on by default).
- Search box in the banner: typing switches to All Items and filters it. Clearing the search stays
  on All Items. Selecting another tab ends the search.
- Cleanup button right of the search box (the default bags' button): sorts the bags with the
  game's Cleanup. Works in combat too (with the mouse); rows keep their slots during combat, so
  tabs can show mixed items until combat ends. Controller: right from the search box, then A; a
  Cleanup button binding is available in the settings (not bound by default).
- Fades with arrows at the top and bottom of the list show that there are more rows to scroll to.
- Currencies show at the bottom left, money at the bottom right. Tooltips and comparison
  tooltips stay together, on the side of the window that faces the middle of the screen.
- The keyring button and keyring hotkey open the window on the Keyring tab (or close it). With no
  keys they open or close the window like the bag keys. The hotkey works in combat too.
- Combat: just before combat starts, the search is cleared and the search box disabled, and the
  New Items tab shows if you have an empty slot. It gets a hidden row for each empty slot under a
  "Picked up in combat" subheading (hidden until the first item lands). Loot that lands in a slot
  during combat shows there, with a glow, and works like any row. Tabs stay as they are until
  combat ends (tab buttons cannot be shown or hidden in combat).
- Combat: rows update in place (weapon swaps, stack sizes). A slot that empties in combat shows a
  faint "Empty" row with the gray icon of its bag; if an item lands in that slot later, the row
  shows that item. When combat ends, the lists rebuild.
- Combat: the window stays open, but gives the controller back to the game. With the mouse and
  keyboard the window works in combat: bag keys, close button, mouse wheel, tabs, right-click
  (use) and left-click (pick up / place). A setting closes the window when combat starts (off by default).

## Controller (default buttons)

| Button | Action |
| --- | --- |
| D-pad up / down | Previous / next row (hold to repeat). Up from the first row goes to the search box. |
| LB / RB | Previous / next tab |
| A | Use or equip. With a vendor, bank, mail or trade window open: sell / deposit / attach / trade, after you confirm. |
| B | Close (or close a popup, or leave the search box) |
| X | Pick up the item. With an item on the cursor: put it in the first free slot. |
| Y | Item menu: use, split, delete, link, compare, sell (at a vendor) |
| D-pad left / right | On the search box: move to / from the Cleanup button |
| A or X while carrying an item | Put it in the first free bag slot |
| (not bound) | Clean up bags (set a button in the settings) |

In the Gamepad UI, a button legend shows under the window, in the same style as Blizzard's
Gamepad UI windows. Large LB / RB glyphs take the place of the tab flyout arrows; an arrow
shows above LB when there are more tabs above, and below RB when there are more tabs below.

You can change all buttons in **Options > AddOns > briochie Controller Friendly Bags**.

## Mouse

Same as the Blizzard bags: right-click uses (or sells, deposits, attaches or trades when a
vendor, bank, mail or trade window is open; the game decides, as in the default bags, so an item
with a use effect, such as a shield spike, can still be used on an item in the trade window),
left-click picks up, Shift-click links or splits,
drag out of the window to destroy. When a spell or item waits for an item target (for example
filling a Waylaid Crate), left-click (or A on the controller) puts the target on that item; out of
combat only. Drop or click a carried item anywhere on the window,
rows included, to put it in the first free bag slot (it never swaps). An item grays out while the game is using, selling,
equipping or moving it. The cursor shows the right-click action, as in the Blizzard bags
(sell cursor at a vendor, repair cursor in repair mode, read cursor on readable items such as
letters and notes; unchanged while a spell waits for a target).

## Files

| File | Contents |
| --- | --- |
| `Locales/enUS.lua` | Every string the addon shows (English base locale; other locales override it) |
| `Core.lua` | Controller actions and default buttons, saved settings, events, helpers |
| `Data/ItemTypes.lua` | Item types, tab names and icons, the fixed tab strip, which items go in which tab |
| `Data/Scan.lua` | Bag scan (every slot in bag order), entry fields, bag helpers (bag icons, free slots) |
| `Data/NewItems.lua` | New item marks, unequipped items |
| `Data/Lists.lua` | The list of one tab: a filter over the bag slots (subheading groups, search, combat buffer) |
| `UI/Constants.lua` | Shared sizes and textures; creates the private `ns.UI` table |
| `UI/Widgets.lua` | Small shared helpers: colors, highlight bars, pulses |
| `UI/State.lua` | Window state (`ns.state`), selection helpers, tab counts, list building |
| `UI/SecureController.lua` | Secure controller and its snippets (render, tab layout, wheel), attribute writes |
| `UI/Tabs.lua` | Tab flyout: tab buttons, layout, scrolling, tab look, select and cycle |
| `UI/Rows.lua` | Item rows: creation, look, clicks, cursor, bag bar hover |
| `UI/Tooltips.lua` | Item tooltips: placement, comparison tooltips, controller tooltip |
| `UI/ListView.lua` | Scroll bar, selection, refresh, search, Cleanup button |
| `UI/Footer.lua` | Controller legend and glyphs, money and currencies |
| `UI/Window.lua` | Creates the window; open, close, show, hide; secure close and toggle buttons; events |
| `Combat.lua` | Combat start and end: New Items combat buffer, live row updates |
| `Popups.lua` | Confirm, item menu, split stack |
| `Nav.lua` | Controller bindings and actions, Gamepad UI registration |
| `BagHooks.lua` | Hides the Blizzard bags, opens this window instead, binds the keyboard bag keys |
| `Settings.lua` | Settings page |
| `CHANGELOG.md` | Version history |
| `TESTING.md` | In-game checks |
