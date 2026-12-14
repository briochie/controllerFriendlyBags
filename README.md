# briochie Controller Friendly Bags

An addon for WoW: Forever that intends to replace the default bag UI with something more controller friendly. The addon uses a tabbed inventory screen approach, matching existing WoW: Forever UI elements.

<img width="849" height="756" alt="image" src="https://github.com/user-attachments/assets/726edc2f-4612-4b17-bca0-fda9d2ea3a1b" />

The idea is to have a replacement that functions in a familiar way, but keeps all existing functionality for familiarity's sake.

## AI disclosure

All initial code in this addon was written by an AI model (Anthropic's Claude) through prompting.
The author designed the addon, made the design decisions, and tested it in the game; the AI wrote
the code, the documentation and the version history up to the first commit of this repository.
Changes made after that are noted here as the project goes on.

Manual code changes were not made until versions after 0.3.18.

## Install

1. Download this project as a `.zip` file, then extract it into a folder in `World of Warcraft\_forever_\Interface\AddOns\`.
2. Enable the addon in the AddOns screen in WoW.

## Features

### Sort Items by Type

Items are sorted into tabs based on their type, such as Consumables, Weapons, Armor, etc. Each of these are then further sorted by subtypes.

### New Items Highlighted

New items picked up are highlighted in a new items tab. Items picked up or unequipped in combat appear here as well.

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
