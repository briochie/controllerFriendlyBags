-- briochieControllerFriendlyBags: the list of one tab (a filter over the bag slots)
local _, ns = ...
local L = ns.L

---------------------------------------------------------------------------
-- There is one list of slots in bag order (ns.Scan). A tab is a
-- filter over it. No sorting by name: within a group, items stay in bag order.
-- Empty slots get no rows, except the combat buffer below.
--
-- Subheadings (setting, on by default): item type tabs group
-- their items by the game's item subclass (Food & Drink, Potions, Cloth,
-- Plate...), in the game's class then subclass order; All Items and Junk group by item
-- type, in the tab order. A list with only one group gets no subheading. A
-- subheading is a list entry { isSubheading = true, name = ... }. With the
-- setting off: pure bag order. New Items never has subheadings.
--
-- Combat buffer (opts.combat, set just before combat starts): rows cannot
-- be added in combat, so New Items gets, after the items that are already
-- new, a "Picked up in combat" subheading and one row for each empty slot,
-- in bag order. These entries are marked isCombatBuffer = true. While a buffer slot
-- is empty its row is hidden (alpha 0; clicking an empty slot does
-- nothing); it shows when an item lands in the slot. The subheading shows
-- once any buffer slot has an item (UI/Rows.lua).
---------------------------------------------------------------------------
local GetItemSubClassName = (C_Item and C_Item.GetItemSubClassInfo) or GetItemSubClassInfo

local KEYRING_GROUP_RANK = 0
local NO_SUBCLASS = -1
local UNKNOWN_CLASS = 0
-- Group ranks in item type tabs are class * this + subclass, so two classes
-- that share a subclass ID (Miscellaneous holds several classes) stay apart.
-- Larger than any subclass ID.
local SUBCLASS_RANKS_PER_CLASS = 1000

local tabRankByClassID = {}
for rank, classID in ipairs(ns.TAB_ITEM_CLASS_ORDER) do tabRankByClassID[classID] = rank end

-- Group of an item in a tab: rank (sort order) and subheading text.
local function GetEntryGroup(entry, tab)
    if tab.isKeyringTab then return KEYRING_GROUP_RANK, ns.GetKeyringName() end
    if tab.key == ns.TAB_KEY.ALL or tab.key == ns.TAB_KEY.JUNK then
        -- Item types outside the tab list are in Miscellaneous, like the tabs.
        local groupClassID = tabRankByClassID[entry.classID] and entry.classID or ns.ITEM_CLASS.MISCELLANEOUS
        return tabRankByClassID[groupClassID], ns.GetItemClassName(groupClassID)
    end
    local subclassID = entry.subclassID or NO_SUBCLASS
    local subclassName = subclassID ~= NO_SUBCLASS and GetItemSubClassName
        and GetItemSubClassName(entry.classID, subclassID) or nil
    if not subclassName or subclassName == "" then subclassName = L.OTHER end
    local classRank = (entry.classID or UNKNOWN_CLASS) * SUBCLASS_RANKS_PER_CLASS
    return classRank + subclassID, subclassName
end

-- Group a filtered list under subheadings (keeps bag order inside a group).
local function GroupUnderSubheadings(filteredEntries, tab)
    local groupRankByEntry, groupNameByRank, bagOrderByEntry, groupCount = {}, {}, {}, 0
    for bagOrder, entry in ipairs(filteredEntries) do
        local groupRank, groupName = GetEntryGroup(entry, tab)
        if groupNameByRank[groupRank] == nil then groupCount = groupCount + 1 end
        groupRankByEntry[entry], groupNameByRank[groupRank], bagOrderByEntry[entry] = groupRank, groupName, bagOrder
    end
    if groupCount < 2 then return filteredEntries end
    table.sort(filteredEntries, function(entryA, entryB)
        if groupRankByEntry[entryA] ~= groupRankByEntry[entryB] then
            return groupRankByEntry[entryA] < groupRankByEntry[entryB]
        end
        return bagOrderByEntry[entryA] < bagOrderByEntry[entryB]
    end)
    local groupedList, currentRank = {}, nil
    for _, entry in ipairs(filteredEntries) do
        if groupRankByEntry[entry] ~= currentRank then
            currentRank = groupRankByEntry[entry]
            groupedList[#groupedList + 1] = { isSubheading = true, name = groupNameByRank[currentRank] }
        end
        groupedList[#groupedList + 1] = entry
    end
    return groupedList
end

-- options: { searchText = text or nil, forCombat = true or nil }
function ns.BuildList(allSlots, tab, options)
    options = options or {}
    local filteredEntries = {}
    local searchText = options.searchText and options.searchText ~= "" and options.searchText:lower() or nil
    for _, entry in ipairs(allSlots) do
        if not entry.isEmpty and ns.IsEntryInTab(entry, tab)
            and (not searchText or (entry.searchName and entry.searchName:find(searchText, 1, true))) then
            filteredEntries[#filteredEntries + 1] = entry
        end
    end

    if tab.key == ns.TAB_KEY.NEW then
        if options.forCombat then
            filteredEntries[#filteredEntries + 1] = {
                isSubheading = true, isCombatBufferSubheading = true, name = L.PICKED_UP_IN_COMBAT,
            }
            for _, entry in ipairs(allSlots) do
                if entry.isEmpty then
                    entry.isCombatBuffer = true
                    filteredEntries[#filteredEntries + 1] = entry
                end
            end
        end
        return filteredEntries
    end
    if not ns.GetActiveProfile().showSubheadings then return filteredEntries end
    return GroupUnderSubheadings(filteredEntries, tab)
end
