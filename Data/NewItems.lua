-- briochieControllerFriendlyBags: new item marks and unequipped items
local _, ns = ...

---------------------------------------------------------------------------
-- New items
-- The addon saves, when the window closes (characterDB.seenSlots):
--   seenSlots.items[itemID] = how many of the item the player had
--   seenSlots.slots["bag:slot"] = "itemID:count" for each filled slot
-- A slot is new when the player has more of its item than before AND that
-- slot changed (a new stack, or a stack that grew). So when loot adds one
-- stack, only that stack is new, not the other stacks of the same item.
-- Moving items between slots does not make them new (the total is the same).
---------------------------------------------------------------------------
local function CountItemsByID(filledEntries)
    local countByItemID = {}
    for _, entry in ipairs(filledEntries) do
        countByItemID[entry.itemID] = (countByItemID[entry.itemID] or 0) + entry.count
    end
    return countByItemID
end

function ns.GetEntrySlotKey(entry)
    return ns.MakeSlotKey(entry.bag, entry.slot)
end

-- Saved form of a slot: "itemID:count".
local function FormatSlotSnapshot(entry)
    return entry.itemID .. ":" .. entry.count
end

local function ParseSlotSnapshot(value)
    if type(value) ~= "string" then return nil, 0 end
    local itemID, stackCount = value:match("^(%d+):(%d+)$")
    return tonumber(itemID), tonumber(stackCount) or 0
end

local function IsSeenDataValid(seenSlots)
    return type(seenSlots) == "table" and type(seenSlots.items) == "table" and type(seenSlots.slots) == "table"
end

-- Set entry.isNew on every filled entry, from the saved "seen" data.
function ns.MarkNew(filledEntries)
    local seenSlots = ns.characterDB.seenSlots
    if not IsSeenDataValid(seenSlots) then
        for _, entry in ipairs(filledEntries) do entry.isNew = false end
        return
    end
    local countByItemID = CountItemsByID(filledEntries)
    -- Lower the saved item counts when the player has fewer items now.
    for itemID, savedCount in pairs(seenSlots.items) do
        local currentCount = countByItemID[itemID] or 0
        if currentCount < savedCount then
            seenSlots.items[itemID] = (currentCount > 0) and currentCount or nil
        end
    end
    local filledSlotKeys = {}
    for _, entry in ipairs(filledEntries) do
        local slotKey = ns.GetEntrySlotKey(entry)
        filledSlotKeys[slotKey] = true
        local previousItemID, previousCount = ParseSlotSnapshot(seenSlots.slots[slotKey])
        -- A stack that got smaller (used or split) is saved at its new size.
        if previousItemID == entry.itemID and entry.count < previousCount then
            seenSlots.slots[slotKey] = FormatSlotSnapshot(entry)
            previousCount = entry.count
        end
        local slotChanged = previousItemID ~= entry.itemID or entry.count > previousCount
        local itemCountIncreased = countByItemID[entry.itemID] > (seenSlots.items[entry.itemID] or 0)
        entry.isNew = slotChanged and itemCountIncreased
        -- An item that the player just took off (unequipped) is not new.
        if entry.isNew and ns.WasUnequipped(entry.itemID) then
            ns.ClearUnequipped(entry.itemID)    -- used once; a later copy can be new
            entry.isNew = false
            seenSlots.slots[slotKey] = FormatSlotSnapshot(entry)
            seenSlots.items[entry.itemID] = math.min(countByItemID[entry.itemID],
                (seenSlots.items[entry.itemID] or 0) + entry.count)
        end
    end
    -- Forget slots that are empty now.
    for slotKey in pairs(seenSlots.slots) do
        if not filledSlotKeys[slotKey] then seenSlots.slots[slotKey] = nil end
    end
end

-- Save the bags as they are now: nothing in them is new any more.
function ns.MarkAllSeen(filledEntries)
    filledEntries = filledEntries or select(2, ns.Scan())
    local slots = {}
    for _, entry in ipairs(filledEntries) do slots[ns.GetEntrySlotKey(entry)] = FormatSlotSnapshot(entry) end
    ns.characterDB.seenSlots = { items = CountItemsByID(filledEntries), slots = slots }
end

---------------------------------------------------------------------------
-- Unequipped items
-- The addon keeps a copy of the equipped items. When an equipment slot
-- changes, the item that was in it is remembered for a few seconds. If that
-- item then shows up in the bags, it is not marked as new.
---------------------------------------------------------------------------
-- Inventory slots checked: 0 (ammo) to 23 (the last equipped bag slot).
local FIRST_INVENTORY_SLOT = 0
local LAST_INVENTORY_SLOT = 23
local UNEQUIP_GRACE_SECONDS = 10

local equippedItemIDBySlot = {}
local unequipTimeByItemID = {}

local function RememberEquippedItems()
    for inventorySlot = FIRST_INVENTORY_SLOT, LAST_INVENTORY_SLOT do
        equippedItemIDBySlot[inventorySlot] = GetInventoryItemID("player", inventorySlot)
    end
end

function ns.WasUnequipped(itemID)
    local unequipTime = unequipTimeByItemID[itemID]
    return unequipTime and GetTime() - unequipTime < UNEQUIP_GRACE_SECONDS or false
end

function ns.ClearUnequipped(itemID)
    unequipTimeByItemID[itemID] = nil
end

ns.OnEvent("PLAYER_LOGIN", RememberEquippedItems)
-- This file loads before UI/Window.lua, so this handler runs before the
-- window's refresh on the same event (the unequipped item is known first).
ns.OnEvent("PLAYER_EQUIPMENT_CHANGED", function(_, inventorySlot)
    if type(inventorySlot) == "number" and equippedItemIDBySlot[inventorySlot] then
        unequipTimeByItemID[equippedItemIDBySlot[inventorySlot]] = GetTime()
    end
    RememberEquippedItems()
end)
