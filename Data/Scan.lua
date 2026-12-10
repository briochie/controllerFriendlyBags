-- briochieControllerFriendlyBags: bag scan and bag helpers
local _, ns = ...

local BACKPACK_BAG_ID = Enum.BagIndex.Backpack
local BACKPACK_ICON_FALLBACK = "Interface\\Buttons\\Button-Backpack-Up"
local DEFAULT_LAST_BAG_ID = 4             -- backpack 0 + four bag slots, if the game has no constant
local DEFAULT_KEYRING_BAG_ID = -2         -- if the game has no constant
local CURSOR_TYPE_ITEM = "item"           -- GetCursorInfo type for an item
local GENERAL_BAG_FAMILY = 0              -- a bag family of 0 takes any item

-- Slot strings. The secure buttons take a slot as "bag slot" (attribute
-- "item"); the addon's own tables use "bag:slot" as a key.
function ns.FormatSecureSlot(bagID, slot)
    return bagID .. " " .. slot
end

-- "bag slot" -> bag ID, slot (numbers), or nil.
function ns.ParseSecureSlot(value)
    if type(value) ~= "string" then return nil end
    local bagID, slot = value:match("^(%-?%d+) (%d+)$")
    return tonumber(bagID), tonumber(slot)
end

function ns.MakeSlotKey(bagID, slot)
    return bagID .. ":" .. slot
end

---------------------------------------------------------------------------
-- Bag scan
---------------------------------------------------------------------------
-- ID of the last equipped bag (the bags are BACKPACK_BAG_ID to this).
function ns.GetLastEquippedBagID()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or DEFAULT_LAST_BAG_ID
end

-- The backpack and the equipped bags (not the keyring).
function ns.GetBagIDs()
    local lastBagID = ns.GetLastEquippedBagID()
    local bagIDs = {}
    for bagID = BACKPACK_BAG_ID, lastBagID do bagIDs[#bagIDs + 1] = bagID end
    return bagIDs
end

-- The keyring container ID, if this client has a keyring with slots.
function ns.GetKeyringBagID()
    local keyringBagID = (Enum and Enum.BagIndex and Enum.BagIndex.Keyring) or KEYRING_CONTAINER
        or DEFAULT_KEYRING_BAG_ID
    local succeeded, slotCount = pcall(C_Container.GetContainerNumSlots, keyringBagID)
    if succeeded and slotCount and slotCount > 0 then return keyringBagID end
    return nil
end

local function GetNameFromLink(link)
    return type(link) == "string" and link:match("%[(.-)%]") or nil
end

local function GetItemLevel(link, itemID)
    if C_Item.GetDetailedItemLevelInfo then
        local succeeded, itemLevel = pcall(C_Item.GetDetailedItemLevelInfo, link)
        if succeeded and itemLevel and itemLevel > 0 then return itemLevel end
    end
    if C_Item.GetItemInfo then
        local itemLevel = select(4, C_Item.GetItemInfo(link))   -- 4th return: item level
        if itemLevel and itemLevel > 0 then return itemLevel end
    end
    if C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
    return nil
end

local function IsQuestItem(bagID, slot, classID)
    if classID == ns.ITEM_CLASS.QUEST then return true end
    if C_Container.GetContainerItemQuestInfo then
        local succeeded, questInfo = pcall(C_Container.GetContainerItemQuestInfo, bagID, slot)
        if succeeded and questInfo and (questInfo.isQuestItem or questInfo.questID) then return true end
    end
    return false
end

-- Fill an entry from the container info of its slot. Also used in combat
-- to update an entry in place when the item in its slot changes (a weapon
-- swap, loot landing in an empty slot), since the lists cannot change in combat.
-- Entry fields: bag, slot, isKeyringSlot, isEmpty, itemID, link, icon,
-- count, quality, name, searchName (lowercase name, for the search),
-- classID, subclassID, itemLevel (weapons and armor), isQuest, isNew.
function ns.FillEntry(entry, itemInfo)
    entry.isEmpty = nil
    entry.itemID = itemInfo.itemID
    entry.link = itemInfo.hyperlink
    entry.icon = itemInfo.iconFileID
    entry.count = itemInfo.stackCount or 1
    entry.quality = itemInfo.quality or Enum.ItemQuality.Common
    entry.name = GetNameFromLink(itemInfo.hyperlink)
        or (C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemInfo.itemID))
        or ns.L.UNKNOWN_ITEM_NAME
    entry.searchName = entry.name:lower()
    local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemInfo.itemID)
    entry.classID = classID or ns.ITEM_CLASS.MISCELLANEOUS
    entry.subclassID = subclassID
    entry.itemLevel = nil
    if entry.classID == ns.ITEM_CLASS.WEAPON or entry.classID == ns.ITEM_CLASS.ARMOR then
        entry.itemLevel = GetItemLevel(itemInfo.hyperlink, itemInfo.itemID)
    end
    entry.isQuest = IsQuestItem(entry.bag, entry.slot, entry.classID)
end

-- Turn an entry into an empty slot (keeps bag, slot and isKeyringSlot).
function ns.ClearEntry(entry)
    entry.itemID, entry.link, entry.icon, entry.count, entry.quality = nil, nil, nil, nil, nil
    entry.name, entry.searchName, entry.classID, entry.subclassID = nil, nil, nil, nil
    entry.itemLevel, entry.isQuest, entry.isNew = nil, nil, nil
    entry.isEmpty = true
end

-- One entry per slot, in bag order: the backpack slots 1 to N, then bag 1,
-- bag 2 ... bag 4 (the order of Blizzard's combined bags), then the keyring
-- slots. An empty slot is { bag, slot, isEmpty = true }.
-- Returns: allSlots (every slot), filledSlots (the filled slots only, the
-- same entries), free slot count and total slot count (bags only, not the keyring).
function ns.Scan()
    local allSlots, filledSlots, freeSlotCount, totalSlotCount = {}, {}, 0, 0
    local bagIDs = ns.GetBagIDs()
    local keyringBagID = ns.GetKeyringBagID()
    if keyringBagID then bagIDs[#bagIDs + 1] = keyringBagID end
    for _, bagID in ipairs(bagIDs) do
        local slotCount = C_Container.GetContainerNumSlots(bagID) or 0
        local isBagSlot = bagID ~= keyringBagID     -- keyring slots do not count as bag slots
        if isBagSlot then totalSlotCount = totalSlotCount + slotCount end
        for slot = 1, slotCount do
            local entry = { bag = bagID, slot = slot, isKeyringSlot = not isBagSlot }
            local itemInfo = C_Container.GetContainerItemInfo(bagID, slot)
            if itemInfo and itemInfo.itemID then
                ns.FillEntry(entry, itemInfo)
                filledSlots[#filledSlots + 1] = entry
            else
                entry.isEmpty = true
                if isBagSlot then freeSlotCount = freeSlotCount + 1 end
            end
            allSlots[#allSlots + 1] = entry
        end
    end
    return allSlots, filledSlots, freeSlotCount, totalSlotCount
end

-- Icon of a bag (for the bag icon on each row and empty slots).
function ns.GetBagIcon(bagID)
    if bagID == BACKPACK_BAG_ID then
        local texture = MainMenuBarBackpackButtonIconTexture and MainMenuBarBackpackButtonIconTexture:GetTexture()
        return texture or BACKPACK_ICON_FALLBACK
    end
    if bagID == ns.GetKeyringBagID() then
        return ns.GetKeyringIcon()
    end
    if C_Container.ContainerIDToInventoryID then
        local succeeded, inventorySlotID = pcall(C_Container.ContainerIDToInventoryID, bagID)
        if succeeded and inventorySlotID then
            local texture = GetInventoryItemTexture("player", inventorySlotID)
            if texture then return texture end
        end
    end
    return ns.BAG_ICON
end

-- Put the item on the cursor in the first free slot that can hold it
-- (the backpack first, then the bags; special bags only take their item
-- types). Returns true if it found a slot.
-- It places the item into that exact empty slot. PutItemInBackpack /
-- PutItemInBag would try to stack it, and half of a split stack goes back
-- onto its own (locked) stack, so the drop would do nothing.
function ns.PutCursorItemInBags()
    local cursorType, itemID = GetCursorInfo()
    if cursorType ~= CURSOR_TYPE_ITEM or not itemID then return false end
    local bagID, slot = ns.FindFreeSlot(itemID)
    if not bagID then return false end
    C_Container.PickupContainerItem(bagID, slot)
    return true
end

-- Put the carried item in the bags; show "Inventory is full" if there is no room.
function ns.PutCursorItemInBagsOrShowError()
    if not ns.PutCursorItemInBags() then ns.ShowError(ns.L.INVENTORY_FULL) end
end

-- True if an item is on the cursor.
function ns.IsCarryingItem()
    return GetCursorInfo() == CURSOR_TYPE_ITEM
end

-- Find the first empty slot in the bags (used after a stack split).
-- With itemID, only bags that can hold that item count: a profession bag,
-- quiver or ammo pouch takes only items of its family.
function ns.FindFreeSlot(itemID)
    local itemFamily = itemID and ((C_Item.GetItemFamily and C_Item.GetItemFamily(itemID))
        or (GetItemFamily and GetItemFamily(itemID))) or GENERAL_BAG_FAMILY
    for _, bagID in ipairs(ns.GetBagIDs()) do
        local _, bagFamily = C_Container.GetContainerNumFreeSlots(bagID)
        bagFamily = bagFamily or GENERAL_BAG_FAMILY
        if bagFamily == GENERAL_BAG_FAMILY or bit.band(itemFamily or GENERAL_BAG_FAMILY, bagFamily) ~= 0 then
            local slotCount = C_Container.GetContainerNumSlots(bagID) or 0
            for slot = 1, slotCount do
                if not C_Container.GetContainerItemInfo(bagID, slot) then return bagID, slot end
            end
        end
    end
    return nil
end

-- True if a bag only takes some item types (a profession bag, soul bag,
-- quiver or ammo pouch).
function ns.IsSpecialBag(bagID)
    local _, bagFamily = C_Container.GetContainerNumFreeSlots(bagID)
    return bagID ~= BACKPACK_BAG_ID and (bagFamily or GENERAL_BAG_FAMILY) ~= GENERAL_BAG_FAMILY
end

-- True if the entry's slot still holds the same item.
function ns.SlotStillHoldsItem(entry)
    if not entry then return false end
    local itemInfo = C_Container.GetContainerItemInfo(entry.bag, entry.slot)
    return itemInfo and itemInfo.itemID == entry.itemID or false
end

-- True if the item (link or item ID) can be equipped.
function ns.IsEquippableItem(itemLinkOrID)
    if not itemLinkOrID then return false end
    if C_Item and C_Item.IsEquippableItem then
        local succeeded, isEquippable = pcall(C_Item.IsEquippableItem, itemLinkOrID)
        if succeeded then return isEquippable and true or false end
    end
    if IsEquippableItem then return IsEquippableItem(itemLinkOrID) and true or false end
    return false
end

-- With a vendor, bank, mail or trade window open, "use" on a bag slot moves
-- the item (sell, deposit, attach, trade) or uses it; the game decides, the
-- same way as for a right-click in the default bags. Two ways to call it:
-- * A secure click ("item" action): exactly the default bags' call, trusted,
--   so the game may also cast the item's spell (for example a Mithril Spike
--   applied to an item in the trade window). But the secure "item" action
--   equips equippable items instead of calling "use".
-- * Addon code (C_Container.UseContainerItem): can move items, but the game
--   blocks it ("Interface action blocked") when it decides to use the item.
-- So: addon code only for equippable items (moving them is all "use" can do
-- in these windows), a secure click for everything else.
-- True if "use" on this slot must go through addon code.
function ns.TransferNeedsAddonCode(bagID, slot)
    if not ns.GetTransferTarget() then return false end
    return ns.IsEquippableItem(C_Container.GetContainerItemLink(bagID, slot))
end

ns.BACKPACK_BAG_ID = BACKPACK_BAG_ID
