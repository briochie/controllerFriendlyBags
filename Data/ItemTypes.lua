-- briochieControllerFriendlyBags: item types and tabs
local _, ns = ...
local L = ns.L

---------------------------------------------------------------------------
-- Item classes
---------------------------------------------------------------------------
-- Item class IDs (the game's item classes). Numbers, because Enum.ItemClass
-- on this client is not confirmed to have every name the addon needs.
ns.ITEM_CLASS = {
    CONSUMABLE       = 0,
    CONTAINER        = 1,
    WEAPON           = 2,
    GEM              = 3,   -- "Jewelry(OBSOLETE)" in Forever
    ARMOR            = 4,
    REAGENT          = 5,
    PROJECTILE       = 6,
    TRADE_GOODS      = 7,
    ITEM_ENHANCEMENT = 8,
    RECIPE           = 9,
    QUIVER           = 11,
    QUEST            = 12,
    KEY              = 13,
    MISCELLANEOUS    = 15,
    GLYPH            = 16,
}
local CLASS = ns.ITEM_CLASS

-- Item classes that get their own tab, in tab order. Every other class is
-- filtered into Miscellaneous. Keys are not in this list: the Keyring tab
-- shows the keyring's slots.
local TAB_ITEM_CLASS_ORDER = {
    CLASS.CONSUMABLE, CLASS.REAGENT, CLASS.WEAPON, CLASS.ARMOR, CLASS.PROJECTILE, CLASS.TRADE_GOODS,
    CLASS.RECIPE, CLASS.QUEST, CLASS.CONTAINER, CLASS.QUIVER, CLASS.MISCELLANEOUS,
}

---------------------------------------------------------------------------
-- Icons
---------------------------------------------------------------------------
ns.ICON_PATH = "Interface\\Icons\\"
-- The bag icon: the All Items tab, the window portrait and the bag icon fallback.
ns.BAG_ICON = ns.ICON_PATH .. "INV_Misc_Bag_08"

local ALL_ITEMS_TAB_ICON = ns.BAG_ICON
local JUNK_TAB_ICON = ns.ICON_PATH .. "INV_Misc_Coin_01"
local NEW_ITEMS_TAB_ICON = ns.ICON_PATH .. "delves-scenario-treasure-upgrade-2x"
local UNKNOWN_CLASS_ICON_NAME = "INV_Misc_QuestionMark"
local KEY_ICON = ns.ICON_PATH .. "INV_Misc_Key_03"
local KEYRING_BAG_ICON = "Interface\\ContainerFrame\\KeyRing-Bag-Icon"

-- Tab icon of each item class (file names in Interface\Icons).
local ITEM_CLASS_ICON_NAMES = {
    [CLASS.CONSUMABLE]       = "INV_Potion_51",
    [CLASS.CONTAINER]        = "INV_Misc_Bag_10_Blue",
    [CLASS.WEAPON]           = "INV_Sword_04",
    [CLASS.GEM]              = "INV_Misc_Gem_01",
    [CLASS.ARMOR]            = "INV_Chest_Chain_05",
    [CLASS.REAGENT]          = "INV_Misc_Dust_02",
    [CLASS.PROJECTILE]       = "INV_Ammo_Arrow_02",
    [CLASS.TRADE_GOODS]      = "INV_TradeskillItem_01",
    [CLASS.ITEM_ENHANCEMENT] = "INV_Misc_EngGizmos_30",
    [CLASS.RECIPE]           = "INV_Scroll_03",
    [CLASS.QUIVER]           = "INV_Misc_Quiver_09",
    [CLASS.QUEST]            = "Achievement_Quests_Completed_01",
    [CLASS.KEY]              = "INV_Misc_Key_03",
    [CLASS.MISCELLANEOUS]    = "INV_Misc_Bag_13",
    [CLASS.GLYPH]            = "INV_Inscription_Tradeskill01",
}

---------------------------------------------------------------------------
-- Tab names
---------------------------------------------------------------------------
-- Plural names: the auction house category strings (translated by the
-- game). A class with no auction house category uses its singular name.
-- The extra names in the lists are tried in case this client has them.
local ITEM_CLASS_PLURAL_GLOBAL_NAMES = {
    [CLASS.CONSUMABLE]       = { "AUCTION_CATEGORY_CONSUMABLES" },
    [CLASS.CONTAINER]        = { "AUCTION_CATEGORY_CONTAINERS" },
    [CLASS.WEAPON]           = { "AUCTION_CATEGORY_WEAPONS" },
    [CLASS.GEM]              = { "AUCTION_CATEGORY_GEMS" },
    [CLASS.ARMOR]            = { "AUCTION_CATEGORY_ARMOR" },
    [CLASS.REAGENT]          = { "AUCTION_CATEGORY_REAGENTS", "AUCTION_CATEGORY_REAGENT" },
    [CLASS.PROJECTILE]       = { "AUCTION_CATEGORY_PROJECTILE", "AUCTION_CATEGORY_PROJECTILES" },
    [CLASS.TRADE_GOODS]      = { "AUCTION_CATEGORY_TRADE_GOODS" },
    [CLASS.ITEM_ENHANCEMENT] = { "AUCTION_CATEGORY_ITEM_ENHANCEMENT" },
    [CLASS.RECIPE]           = { "AUCTION_CATEGORY_RECIPES" },
    [CLASS.QUIVER]           = { "AUCTION_CATEGORY_QUIVER", "AUCTION_CATEGORY_QUIVERS" },
    [CLASS.QUEST]            = { "AUCTION_CATEGORY_QUEST_ITEMS" },
    [CLASS.KEY]              = { "AUCTION_CATEGORY_KEYS", "AUCTION_CATEGORY_KEY" },
    [CLASS.MISCELLANEOUS]    = { "AUCTION_CATEGORY_MISCELLANEOUS" },
    [CLASS.GLYPH]            = { "AUCTION_CATEGORY_GLYPHS" },
}

local function GetPluralClassName(classID)
    for _, globalName in ipairs(ITEM_CLASS_PLURAL_GLOBAL_NAMES[classID] or {}) do
        local text = _G[globalName]
        if type(text) == "string" and text ~= "" then return text end
    end
    return nil
end

-- Tab name of an item class: plural (auction house), else the game's class
-- name, else the English fallback from the locale file.
function ns.GetItemClassName(classID)
    local className = GetPluralClassName(classID)
    if className then return className end
    if C_Item and C_Item.GetItemClassInfo then
        local succeeded, name = pcall(C_Item.GetItemClassInfo, classID)
        if succeeded then className = name end
    end
    if (not className or className == "") and GetItemClassInfo then
        local succeeded, name = pcall(GetItemClassInfo, classID)
        if succeeded then className = name end
    end
    if not className or className == "" then
        className = L.ITEM_CLASS_FALLBACK[classID] or L.ITEM_CLASS_UNKNOWN_FORMAT:format(classID)
    end
    return className
end

local function GetItemClassIcon(classID)
    return ns.ICON_PATH .. (ITEM_CLASS_ICON_NAMES[classID] or UNKNOWN_CLASS_ICON_NAME)
end

-- Keyring icon: the first of these textures that the game can load.
-- The keyring bag portrait looks most like a keyring; the keyring button
-- art and a key icon are fallbacks.
local cachedKeyringIcon
function ns.GetKeyringIcon()
    if cachedKeyringIcon then return cachedKeyringIcon end
    local probeTexture = UIParent:CreateTexture()
    local candidates = { KEYRING_BAG_ICON }
    local keyRingButtonTexture = KeyRingButton and KeyRingButton.GetNormalTexture and KeyRingButton:GetNormalTexture()
    local keyRingButtonTexturePath = keyRingButtonTexture and keyRingButtonTexture:GetTexture()
    if keyRingButtonTexturePath then candidates[#candidates + 1] = keyRingButtonTexturePath end
    candidates[#candidates + 1] = KEY_ICON
    for _, path in ipairs(candidates) do
        local succeeded, didLoad = pcall(probeTexture.SetTexture, probeTexture, path)
        -- SetTexture returns false when the file does not exist.
        if succeeded and didLoad ~= false and probeTexture:GetTexture() then
            cachedKeyringIcon = path
            break
        end
    end
    probeTexture:Hide()
    cachedKeyringIcon = cachedKeyringIcon or KEY_ICON
    return cachedKeyringIcon
end

function ns.GetKeyringName()
    return L.KEYRING
end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------
-- Every tab, in strip order: All Items, New Items, the item classes in
-- TAB_ITEM_CLASS_ORDER, Junk, and Keyring (when this client has a keyring).
-- Which of them show is decided by ns.GetVisibleTabs.
local cachedTabs
function ns.GetAllTabs()
    if cachedTabs then return cachedTabs end
    local allTabs = {
        { key = ns.TAB_KEY.ALL, name = L.ALL_ITEMS, icon = ALL_ITEMS_TAB_ICON },
        { key = ns.TAB_KEY.NEW, name = L.NEW_ITEMS, icon = NEW_ITEMS_TAB_ICON },
    }
    for _, classID in ipairs(TAB_ITEM_CLASS_ORDER) do
        allTabs[#allTabs + 1] = {
            key = ns.GetClassTabKey(classID), classID = classID,
            name = ns.GetItemClassName(classID), icon = GetItemClassIcon(classID),
        }
    end
    allTabs[#allTabs + 1] = { key = ns.TAB_KEY.JUNK, name = L.JUNK, icon = JUNK_TAB_ICON }
    if ns.GetKeyringBagID() then
        allTabs[#allTabs + 1] = {
            key = ns.GetClassTabKey(CLASS.KEY), classID = CLASS.KEY, isKeyringTab = true,
            name = ns.GetKeyringName(), icon = ns.GetKeyringIcon(),
        }
        -- Cached only once a keyring is found (it needs the bags loaded).
        -- Without a keyring the list is rebuilt on each call (a few small tables).
        cachedTabs = allTabs
    end
    return allTabs
end

-- Tab key of the Keyring tab.
function ns.GetKeyringTabKey()
    return ns.GetClassTabKey(CLASS.KEY)
end

local classHasOwnTab = {}
for _, classID in ipairs(TAB_ITEM_CLASS_ORDER) do classHasOwnTab[classID] = true end

-- True if the item in this entry belongs to the tab. Empty slots belong to
-- no tab here (Data/Lists.lua decides where empty rows go). Keyring slots
-- belong only to the Keyring tab; bag slots never do.
function ns.IsEntryInTab(entry, tab)
    if entry.isEmpty then return false end
    if tab.key == ns.TAB_KEY.NEW then return entry.isNew and true or false end
    if tab.isKeyringTab then return entry.isKeyringSlot and true or false end
    if entry.isKeyringSlot then return false end
    if tab.key == ns.TAB_KEY.ALL then return true end
    if tab.key == ns.TAB_KEY.JUNK then return entry.quality == Enum.ItemQuality.Poor end
    if tab.classID == CLASS.MISCELLANEOUS then
        return entry.classID == CLASS.MISCELLANEOUS or not classHasOwnTab[entry.classID]
    end
    return entry.classID == tab.classID
end

-- True if items of this class have their own tab (otherwise they are in Miscellaneous).
function ns.ItemClassHasOwnTab(classID)
    return classHasOwnTab[classID] or false
end

-- The tabs that show: All Items always; every other tab only when it has
-- items. For combat (forCombat = true, set just before combat starts), New
-- Items also shows when there is an empty slot: it holds the combat buffer
-- (Data/Lists.lua). Tab buttons cannot be shown or hidden in combat, so
-- this strip stays as it is until combat ends.
function ns.GetVisibleTabs(filledEntries, forCombat)
    local hasEmptyBagSlot = false
    if forCombat then
        for _, bagID in ipairs(ns.GetBagIDs()) do
            if (C_Container.GetContainerNumFreeSlots(bagID) or 0) > 0 then
                hasEmptyBagSlot = true
                break
            end
        end
    end
    local visibleTabs = {}
    for _, tab in ipairs(ns.GetAllTabs()) do
        local isVisible = tab.key == ns.TAB_KEY.ALL or (tab.key == ns.TAB_KEY.NEW and hasEmptyBagSlot)
        if not isVisible then
            for _, entry in ipairs(filledEntries) do
                if ns.IsEntryInTab(entry, tab) then
                    isVisible = true
                    break
                end
            end
        end
        if isVisible then visibleTabs[#visibleTabs + 1] = tab end
    end
    return visibleTabs
end

ns.TAB_ITEM_CLASS_ORDER = TAB_ITEM_CLASS_ORDER
