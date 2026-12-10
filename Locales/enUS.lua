-- briochieControllerFriendlyBags: English strings (the base locale).
--
-- Every string the addon shows is defined here, in ns.L. Other locale
-- files override only the keys they translate; anything they leave out
-- stays English. To add a locale, create Locales/<locale>.lua (for example
-- Locales/deDE.lua), list it in the .toc right after this file, and start it
-- with:
--     local _, ns = ...
--     if GetLocale() ~= "deDE" then return end
--     local L = ns.L
--     L.WINDOW_TITLE = "Taschen"
-- Keys that use a game string (KEY = GAME_GLOBAL or "...") are already
-- translated by the game; locale files should leave them alone.
-- Locale files contain only assignments to L.
local _, ns = ...

local L = {}
ns.L = L

---------------------------------------------------------------------------
-- Window and list
---------------------------------------------------------------------------
L.WINDOW_TITLE         = "Bags"
L.ALL_ITEMS            = "All Items"
L.NEW_ITEMS            = "New Items"
L.JUNK                 = BAG_FILTER_JUNK or "Junk"
L.KEYRING              = (type(KEYRING) == "string" and KEYRING ~= "" and KEYRING) or "Keyring"
L.OTHER                = OTHER or "Other"          -- subheading for items with no subclass name
L.NO_ITEMS             = "No items"
L.NEW                  = NEW or "New"
L.EMPTY_SLOT           = EMPTY or "Empty"
L.PICKED_UP_IN_COMBAT  = "Picked up in combat"
L.UNKNOWN_ITEM_NAME    = "?"                        -- item whose name the game has not loaded yet
L.USED_SLOTS_FORMAT    = "Used slots: %d / %d"      -- used, total
L.USED_OF_TOTAL_FORMAT = "%d / %d"                  -- special bags: used, total
L.FREE_SLOTS_FORMAT    = NUM_FREE_SLOTS or "(%s free)"
L.TAB_COUNT_FORMAT     = "(%d)"                     -- item count after the tab name
L.ITEM_LEVEL_FORMAT    = (ITEM_LEVEL_ABBR or "ilvl") .. " %d"
L.CURRENCY_AMOUNT_FORMAT = "%s %s"                  -- amount, icon
L.CHAT_PREFIX          = "Controller Friendly Bags:"
L.INVENTORY_FULL       = ERR_INV_FULL or "Inventory is full."

-- Tab names for item classes, used only when the game has no name for the class.
L.ITEM_CLASS_FALLBACK = {
    [0] = "Consumable", [1] = "Container", [2] = "Weapon", [3] = "Gem", [4] = "Armor", [5] = "Reagent",
    [6] = "Projectile", [7] = "Trade Goods", [8] = "Item Enhancement", [9] = "Recipe", [11] = "Quiver",
    [12] = "Quest", [13] = "Key", [15] = "Miscellaneous", [16] = "Glyph",
}
L.ITEM_CLASS_UNKNOWN_FORMAT = "Type %d"             -- class ID

---------------------------------------------------------------------------
-- Search and Cleanup
---------------------------------------------------------------------------
L.CLEANUP             = BAG_CLEANUP_BAGS or "Clean Up Bags"
L.CLEANUP_DESCRIPTION = BAG_CLEANUP_BAGS_DESCRIPTION or "Sort the items in your bags."

---------------------------------------------------------------------------
-- Item menu, confirmations and the split popup
---------------------------------------------------------------------------
L.MENU_USE     = "Use / Equip"
L.MENU_SPLIT   = "Split stack"
L.MENU_DELETE  = DELETE or "Delete"
L.MENU_LINK    = "Link in chat"
L.MENU_COMPARE = "Compare"
L.MENU_SELL    = "Sell"

-- Confirmations before A moves an item. Picked by transfer target in
-- Popups.lua (TRANSFER_CONFIRM_TEXT): keep the keys in sync.
L.CONFIRM_SELL  = "Sell this item?"
L.CONFIRM_BANK  = "Move this item to the bank?"
L.CONFIRM_MAIL  = "Attach this item to the mail?"
L.CONFIRM_TRADE = "Add this item to the trade?"
L.CONFIRM_DELETE_FORMAT = DELETE_ITEM or "Do you want to destroy %s?"   -- item name

L.SPLIT_TITLE         = "Split stack"
L.SPLIT_AMOUNT_FORMAT = "%d / %d"                  -- amount, stack size
L.STACK_COUNT_FORMAT  = "%s x%d"                   -- item name, stack size
L.CANCEL              = CANCEL or "Cancel"

---------------------------------------------------------------------------
-- Controller hints (footer legend and popups)
---------------------------------------------------------------------------
L.KEY_ACTION_FORMAT = "%s: %s"                     -- button name, action
L.HINT_SEPARATOR    = "    "                       -- between hints in a popup hint line

-- The A hint at a vendor, bank, mail or trade window. Picked by transfer
-- target in Nav.lua (TRANSFER_HINT): keep the keys in sync.
L.HINT_USE    = "Use"
L.HINT_SELL   = "Sell"
L.HINT_BANK   = DEPOSIT or "Deposit"
L.HINT_MAIL   = "Attach"
L.HINT_TRADE  = TRADE or "Trade"

L.HINT_PICKUP          = "Pick up"
L.HINT_MENU            = "Menu"
L.HINT_CLOSE           = CLOSE or "Close"
L.HINT_SEARCH          = SEARCH or "Search"
L.HINT_YES             = YES or "Yes"
L.HINT_NO              = NO or "No"
L.HINT_BACK            = BACK or "Back"
L.HINT_AMOUNT          = "Amount"
L.HINT_DIRECTIONAL_PAD = "D-pad"
L.HINT_CLEANUP         = "Clean up"
L.HINT_PUT_IN_BAGS     = "Put in bags"

-- Names shown for controller buttons (binding key = label). Other buttons
-- use the game's key names (GetBindingText).
L.GAMEPAD_BUTTON_NAMES = {
    PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y", PAD5 = "Pad 5", PAD6 = "Pad 6",
    PADLSHOULDER = "LB", PADRSHOULDER = "RB", PADLTRIGGER = "LT", PADRTRIGGER = "RT",
    PADDUP = "D-pad Up", PADDDOWN = "D-pad Down", PADDLEFT = "D-pad Left", PADDRIGHT = "D-pad Right",
    PADLSTICK = "LS", PADRSTICK = "RS", PADBACK = "Back", PADFORWARD = "Start",
    PADPADDLE1 = "Paddle 1", PADPADDLE2 = "Paddle 2", PADPADDLE3 = "Paddle 3", PADPADDLE4 = "Paddle 4",
    PADSOCIAL = "Share", PADSYSTEM = "System",
}

---------------------------------------------------------------------------
-- Settings page
---------------------------------------------------------------------------
L.SETTINGS_TITLE = "briochie Controller Friendly Bags"   -- keep in sync with ## Title in the .toc

-- Checkbox labels. Settings.lua (PROFILE_CHECKBOXES) refers to them by key name.
L.SETTING_CHARACTER_PROFILE   = "Use separate settings for this character"
L.SETTING_CLOSE_IN_COMBAT     = "Close the bag window when combat starts"
L.SETTING_SHOW_ITEM_LEVEL     = "Show the item level of equipment"
L.SETTING_SHOW_BAG_ICON       = "Show the icon of the bag that holds each item"
L.SETTING_BAG_HOVER_HIGHLIGHT = "Highlight the items of a bag when the mouse is over its bag button"
L.SETTING_SUBHEADINGS         = "Group the items in each tab under subheadings"

L.SETTING_CONTROLLER_BUTTONS  = "Controller buttons"
L.SETTING_RESET_BUTTONS       = RESET_TO_DEFAULT or "Reset to Default"
L.SETTING_PRESS_BUTTON_FORMAT = "Push a button for \"%s\". Push Escape to cancel."   -- action name
L.NOT_BOUND                   = NOT_BOUND or "Not bound"

-- The controller hint at the bottom of the settings page.
L.SETTINGS_HINT_MOVE      = "move"
L.SETTINGS_HINT_SELECT    = "select"
L.SETTINGS_HINT_BACK      = "return to the game settings"
L.SETTINGS_HINT_SEPARATOR = "   "

-- Controller action names (settings page and bindings). Key = "ACTION_" ..
-- an action name from ns.BINDABLE_ACTIONS (Core.lua): keep in sync.
L.ACTION_previousRow = "Previous row"
L.ACTION_nextRow     = "Next row"
L.ACTION_previousTab = "Previous tab"
L.ACTION_nextTab     = "Next tab"
L.ACTION_use         = "Use / Equip"
L.ACTION_close       = CLOSE or "Close"
L.ACTION_pickUp      = "Pick up"
L.ACTION_itemMenu    = "Item menu"
L.ACTION_cleanup     = "Clean up bags"
