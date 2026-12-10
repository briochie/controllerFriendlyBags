-- briochieControllerFriendlyBags: core (controller actions, saved settings, events, helpers)
-- The strings (ns.L) are in Locales/enUS.lua, loaded before this file.
local addonName, ns = ...

---------------------------------------------------------------------------
-- Shared names
---------------------------------------------------------------------------
-- Every global frame the addon creates. Bindings refer to the buttons by
-- these names ("CLICK <name>:LeftButton"), so the names and the binding
-- code must change together.
ns.FRAME_NAME = {
    WINDOW              = "bCFB_Window",
    CONTROLLER          = "bCFB_Controller",
    TAB_STRIP           = "bCFB_TabStrip",
    TAB_PREFIX          = "bCFB_Tab",            -- .. tab index
    ROW_PREFIX          = "bCFB_Row",            -- .. row index
    LIST_AREA           = "bCFB_ListArea",
    SEARCH_BOX          = "bCFB_SearchBox",
    CLEANUP_BUTTON      = "bCFB_CleanupButton",
    SECURE_CLOSE        = "bCFB_SecureClose",
    TOGGLE              = "bCFB_Toggle",
    KEYRING_TOGGLE      = "bCFB_KeyringToggle",
    USE_BUTTON          = "bCFB_UseButton",
    ACTION_PREFIX       = "bCFB_Action_",        -- .. action name (Nav.lua)
    BINDING_OWNER       = "bCFB_BindingOwner",
    BAG_KEY_OWNER       = "bCFB_BagKeyOwner",
    CONFIRM_DIALOG      = "bCFB_ConfirmDialog",
    CONFIRM_YES         = "bCFB_ConfirmYes",
    MENU_DIALOG         = "bCFB_MenuDialog",
    SPLIT_DIALOG        = "bCFB_SplitDialog",
    MENU_USE            = "bCFB_MenuUse",
    GAMEPAD_MENU_USE    = "bCFB_GamepadMenuUse",
    SETTINGS_PANEL      = "bCFB_SettingsPanel",
    SETTINGS_BINDING_OWNER = "bCFB_SettingsBindingOwner",
    SETTINGS_NAV_UP     = "bCFB_SettingsNavUp",
    SETTINGS_NAV_DOWN   = "bCFB_SettingsNavDown",
    SETTINGS_NAV_SELECT = "bCFB_SettingsNavSelect",
    SETTINGS_NAV_BACK   = "bCFB_SettingsNavBack",
}

-- Tab keys. Saved as the last shown tab (characterDB.lastTab).
ns.TAB_KEY = { ALL = "all", NEW = "new", JUNK = "junk" }
local CLASS_TAB_KEY_PREFIX = "c"
-- Tab key of an item class tab ("c" .. class ID).
function ns.GetClassTabKey(classID)
    return CLASS_TAB_KEY_PREFIX .. classID
end

-- Where a selection came from (scrolling and the controller tooltip differ).
ns.INPUT_SOURCE = { GAMEPAD = "gamepad", MOUSE = "mouse" }

-- A window that changes what "use" does with an item.
ns.TRANSFER_TARGET = { MERCHANT = "merchant", BANK = "bank", TRADE = "trade", MAIL = "mail" }

-- The game's binding-key prefix for key names (GetBindingText(key, "KEY_")).
local BINDING_TEXT_PREFIX = "KEY_"

---------------------------------------------------------------------------
-- Controller actions and default buttons
---------------------------------------------------------------------------
-- Action names are saved (profile.bindings) and build the string keys
-- (L["ACTION_" .. action]) and the action button names (Nav.lua).
ns.BINDABLE_ACTIONS = {
    "previousRow", "nextRow", "previousTab", "nextTab", "use", "close", "pickUp", "itemMenu", "cleanup",
}

-- Binding keys ("" = not bound).
ns.DEFAULT_BINDINGS = {
    previousRow = "PADDUP",
    nextRow     = "PADDDOWN",
    previousTab = "PADLSHOULDER",
    nextTab     = "PADRSHOULDER",
    use         = "PAD1",
    close       = "PAD2",
    pickUp      = "PAD3",
    itemMenu    = "PAD4",
    cleanup     = "",
}

-- Display name of a binding key: the controller button names from the
-- locale file, else the game's key name.
function ns.GetKeyDisplayName(key)
    if not key or key == "" then return ns.L.NOT_BOUND end
    local gamepadName = ns.L.GAMEPAD_BUTTON_NAMES[key]
    if gamepadName then return gamepadName end
    if GetBindingText then
        local succeeded, bindingText = pcall(GetBindingText, key, BINDING_TEXT_PREFIX)
        if succeeded and bindingText and bindingText ~= "" then return bindingText end
    end
    return key
end

---------------------------------------------------------------------------
-- Saved settings
-- Account: briochieControllerFriendlyBagsDB = { profile }
-- Character: briochieControllerFriendlyBagsCharDB = { useCharacterProfile,
--   profile, seenSlots, lastTab, windowPosition }
---------------------------------------------------------------------------
local function DeepCopy(source)
    if type(source) ~= "table" then return source end
    local copy = {}
    for key, value in pairs(source) do copy[key] = DeepCopy(value) end
    return copy
end

-- Default value of each profile setting (the checkboxes in Settings.lua).
ns.DEFAULT_PROFILE = {
    closeInCombat       = false,  -- close the window when combat starts
    showItemLevel       = false,  -- item level in the rows
    showBagIcon         = true,   -- gray bag icon in the rows
    highlightBagOnHover = true,   -- highlight a bag's items on bag bar hover
    showSubheadings     = true,   -- group the items in each tab under subheadings
}

local function ApplyProfileDefaults(profile)
    profile.bindings = profile.bindings or {}
    for action, key in pairs(ns.DEFAULT_BINDINGS) do
        if profile.bindings[action] == nil then profile.bindings[action] = key end
    end
    for setting, value in pairs(ns.DEFAULT_PROFILE) do
        if profile[setting] == nil then profile[setting] = value end
    end
    return profile
end

function ns.InitDB()
    briochieControllerFriendlyBagsDB = briochieControllerFriendlyBagsDB or {}
    briochieControllerFriendlyBagsCharDB = briochieControllerFriendlyBagsCharDB or {}
    ns.accountDB = briochieControllerFriendlyBagsDB
    ns.characterDB = briochieControllerFriendlyBagsCharDB
    ns.accountDB.profile = ApplyProfileDefaults(ns.accountDB.profile or {})
    if ns.characterDB.profile then ApplyProfileDefaults(ns.characterDB.profile) end
end

-- The active profile (the character profile if the player turned it on).
function ns.GetActiveProfile()
    local characterDB = ns.characterDB
    if characterDB and characterDB.useCharacterProfile and characterDB.profile then
        return characterDB.profile
    end
    return ns.accountDB.profile
end

function ns.SetUseCharacterProfile(isEnabled)
    ns.characterDB.useCharacterProfile = isEnabled and true or false
    if isEnabled and not ns.characterDB.profile then
        ns.characterDB.profile = ApplyProfileDefaults(DeepCopy(ns.accountDB.profile))
    end
end

function ns.ResetBindingsToDefault()
    ns.GetActiveProfile().bindings = DeepCopy(ns.DEFAULT_BINDINGS)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local eventHandlers = {}
local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(_, event, ...)
    local handlersForEvent = eventHandlers[event]
    if not handlersForEvent then return end
    for i = 1, #handlersForEvent do
        local succeeded, errorMessage = pcall(handlersForEvent[i], event, ...)
        if not succeeded then geterrorhandler()(errorMessage) end
    end
end)

-- Run handler(event, ...) on every event of that name. Handlers run in
-- the order they were added (files load in .toc order).
function ns.OnEvent(event, handler)
    if not eventHandlers[event] then
        eventHandlers[event] = {}
        pcall(eventFrame.RegisterEvent, eventFrame, event)
    end
    table.insert(eventHandlers[event], handler)
end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local CHAT_PREFIX_COLOR = "|cffffd100"     -- Blizzard's gold
local ERROR_TEXT_COLOR = { 1, 0.1, 0.1 }    -- UIErrorsFrame red
local WHITE = { r = 1, g = 1, b = 1 }

function ns.IsGamepadUIEnabled()
    if InputUtil and InputUtil.IsGamepadUIEnabled then
        local succeeded, isEnabled = pcall(InputUtil.IsGamepadUIEnabled)
        return succeeded and isEnabled and true or false
    end
    return false
end

function ns.Print(message)
    DEFAULT_CHAT_FRAME:AddMessage(CHAT_PREFIX_COLOR .. ns.L.CHAT_PREFIX .. "|r " .. tostring(message))
end

function ns.ShowError(message)
    if UIErrorsFrame and UIErrorsFrame.AddMessage then
        UIErrorsFrame:AddMessage(message, unpack(ERROR_TEXT_COLOR))
    else
        ns.Print(message)
    end
end

-- Color of an item quality ({ r, g, b }); common quality if unknown.
function ns.GetQualityColor(quality)
    quality = quality or Enum.ItemQuality.Common
    if ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] then return ITEM_QUALITY_COLORS[quality] end
    if C_Item and C_Item.GetItemQualityColor then
        local red, green, blue = C_Item.GetItemQualityColor(quality)
        if red then return { r = red, g = green, b = blue } end
    end
    return WHITE
end

-- Which open window changes what "use" does (ns.TRANSFER_TARGET), or nil.
ns.openTransferWindows = {}
function ns.GetTransferTarget()
    local openWindows = ns.openTransferWindows
    local TARGET = ns.TRANSFER_TARGET
    if openWindows[TARGET.MERCHANT] then return TARGET.MERCHANT end
    if openWindows[TARGET.BANK] then return TARGET.BANK end
    if openWindows[TARGET.TRADE] then return TARGET.TRADE end
    if openWindows[TARGET.MAIL] and SendMailFrame and SendMailFrame:IsVisible() then return TARGET.MAIL end
    return nil
end

local TRANSFER_WINDOW_EVENTS = {
    MERCHANT_SHOW    = { window = ns.TRANSFER_TARGET.MERCHANT, isOpen = true },
    MERCHANT_CLOSED  = { window = ns.TRANSFER_TARGET.MERCHANT, isOpen = false },
    BANKFRAME_OPENED = { window = ns.TRANSFER_TARGET.BANK, isOpen = true },
    BANKFRAME_CLOSED = { window = ns.TRANSFER_TARGET.BANK, isOpen = false },
    TRADE_SHOW       = { window = ns.TRANSFER_TARGET.TRADE, isOpen = true },
    TRADE_CLOSED     = { window = ns.TRANSFER_TARGET.TRADE, isOpen = false },
    MAIL_SHOW        = { window = ns.TRANSFER_TARGET.MAIL, isOpen = true },
    MAIL_CLOSED      = { window = ns.TRANSFER_TARGET.MAIL, isOpen = false },
}
for event, eventInfo in pairs(TRANSFER_WINDOW_EVENTS) do
    ns.OnEvent(event, function()
        ns.openTransferWindows[eventInfo.window] = eventInfo.isOpen
        ns.OnTransferWindowChanged()
    end)
end

---------------------------------------------------------------------------
-- Start up
---------------------------------------------------------------------------
-- Seconds after login before checking the saved "seen" data (the bags
-- are loaded by then).
local SEEN_CHECK_DELAY_SECONDS = 2

ns.OnEvent("ADDON_LOADED", function(_, loadedAddonName)
    if loadedAddonName ~= addonName then return end
    ns.InitDB()
end)

ns.OnEvent("PLAYER_LOGIN", function()
    ns.CreateWindow()
    ns.CreateNav()
    ns.CreatePopups()
    ns.InstallBagHooks()
    ns.CreateSettings()
    -- First login with this addon, or saved data from an older version:
    -- the items in the bags now are not "new".
    C_Timer.After(SEEN_CHECK_DELAY_SECONDS, function()
        local seenSlots = ns.characterDB.seenSlots
        if type(seenSlots) ~= "table" or type(seenSlots.items) ~= "table" or type(seenSlots.slots) ~= "table" then
            ns.MarkAllSeen()
        end
    end)
end)
