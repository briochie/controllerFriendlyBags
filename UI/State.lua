-- briochieControllerFriendlyBags: window state shared by the UI files
-- (tabs, lists, selection) and helpers that only read or fix that state.
local _, ns = ...
local UI = ns.UI

-- Widget tables (filled when the window is created).
UI.rows = {}            -- item row buttons
UI.tabButtons = {}      -- tab buttons
UI.currencyButtons = {} -- tracked currency buttons
UI.legendEntries = {}   -- controller legend entries

-- Index 0 of the selection: the search box (or the Cleanup button next to it).
UI.SEARCH_ROW_INDEX = 0

-- Window state. A "tab" is a tab definition ({ key, name, icon, classID },
-- from ns.GetAllTabs); a "tab index" is its position in state.tabs.
ns.state = {
    allSlots = {},          -- every bag and keyring slot in bag order (ns.Scan)
    filledSlots = {},       -- the filled ones (the same entries)
    tabs = {},              -- the visible tabs (ns.GetVisibleTabs)
    tabLists = {},          -- tab index -> the list that tab shows
    currentList = {},       -- the list of the shown tab
    tabItemCounts = {},     -- tab index -> number of items
    tabHasNewItems = {},    -- tab index -> true if it has new items
    tabIndex = 1,           -- position of the shown tab in state.tabs
    selectedIndex = UI.SEARCH_ROW_INDEX,  -- selected list index (0 = the search box)
    scrollOffset = 0,       -- list index shown in the first row, minus 1
    searchText = "",
    hasCombatBuffer = false,    -- true from just before combat starts until it ends (New Items combat buffer)
    isCleanupSelected = false,  -- controller: the Cleanup button is selected (next to the search box)
}
local state = ns.state
local rows = UI.rows

-- [combat-safe]
function ns.GetWindow() return UI.frame end

-- [combat-safe]
function ns.IsShown() return UI.frame and UI.frame:IsShown() or false end

-- [combat-safe] True when the search box is selected (index 0, Cleanup not selected).
function ns.IsSearchSelected()
    return state.selectedIndex == UI.SEARCH_ROW_INDEX and not state.isCleanupSelected
end

-- [combat-safe] True when the controller selection is on the Cleanup button.
function ns.IsCleanupSelected()
    return state.selectedIndex == UI.SEARCH_ROW_INDEX and state.isCleanupSelected
end

-- [combat-safe] Subheadings are list entries too ({ isSubheading = true });
-- they are never selected.
local function IsSubheading(listIndex)
    local entry = state.currentList[listIndex]
    return entry and entry.isSubheading and true or false
end

-- [combat-safe] The selected list entry (an item or an empty slot), or nil.
function ns.GetSelectedEntry()
    local entry = state.selectedIndex > UI.SEARCH_ROW_INDEX and state.currentList[state.selectedIndex] or nil
    if entry and entry.isSubheading then return nil end
    return entry
end

-- [combat-safe] The selected entry if it holds an item, or nil.
function ns.GetSelectedItemEntry()
    local entry = ns.GetSelectedEntry()
    if entry and entry.isEmpty then return nil end
    return entry
end

-- [combat-safe] Row to select when a list opens: the first item, else the
-- first row (an empty slot), or 0 when the list is empty.
local function GetFirstSelectableIndex()
    local firstRowIndex = UI.SEARCH_ROW_INDEX
    for listIndex, entry in ipairs(state.currentList) do
        if not entry.isSubheading then
            if not entry.isEmpty then return listIndex end
            if firstRowIndex == UI.SEARCH_ROW_INDEX then firstRowIndex = listIndex end
        end
    end
    return firstRowIndex
end

-- [combat-safe] Keep the selection inside the list and off subheadings.
local function ClampSelection()
    local listLength = #state.currentList
    if state.selectedIndex > listLength then state.selectedIndex = listLength end
    if state.selectedIndex < UI.SEARCH_ROW_INDEX then state.selectedIndex = UI.SEARCH_ROW_INDEX end
    if state.selectedIndex > UI.SEARCH_ROW_INDEX and IsSubheading(state.selectedIndex) then
        -- Move to the next item, or back to the previous one at the end of the list.
        local listIndex = state.selectedIndex
        while listIndex <= listLength and IsSubheading(listIndex) do listIndex = listIndex + 1 end
        if listIndex > listLength then
            listIndex = state.selectedIndex
            while listIndex > UI.SEARCH_ROW_INDEX and IsSubheading(listIndex) do listIndex = listIndex - 1 end
        end
        state.selectedIndex = listIndex
    end
end

-- [combat-safe] Number of row buttons.
local function GetRowCount()
    return #rows
end

-- [combat-safe] Index of the Keyring tab, or nil when it is not shown.
function ns.GetKeyringTabIndex()
    for tabIndex, tab in ipairs(state.tabs) do
        if tab.isKeyringTab then return tabIndex end
    end
    return nil
end

---------------------------------------------------------------------------
-- Tab counts and tab lists
---------------------------------------------------------------------------
-- [combat-safe] Items in each tab, and which tabs have new items.
local function CountTabItems()
    wipe(state.tabItemCounts)
    wipe(state.tabHasNewItems)
    for tabIndex, tab in ipairs(state.tabs) do
        local itemCount, hasNewItem = 0, false
        for _, entry in ipairs(state.filledSlots) do
            if not entry.isEmpty and ns.IsEntryInTab(entry, tab) then
                itemCount = itemCount + 1
                if entry.isNew then hasNewItem = true end
            end
        end
        state.tabItemCounts[tabIndex] = itemCount
        state.tabHasNewItems[tabIndex] = hasNewItem
    end
end

-- [combat-safe] Build the list of each tab. The search applies to All Items
-- only (searching always shows All Items).
local function BuildLists()
    wipe(state.tabLists)
    for tabIndex, tab in ipairs(state.tabs) do
        state.tabLists[tabIndex] = ns.BuildList(state.allSlots, tab, {
            searchText = (tab.key == ns.TAB_KEY.ALL) and state.searchText or nil,
            forCombat = state.hasCombatBuffer,
        })
    end
    state.currentList = state.tabLists[state.tabIndex] or {}
end

-- Shared with the other UI files.
UI.BuildLists = BuildLists
UI.CountTabItems = CountTabItems
UI.GetFirstSelectableIndex = GetFirstSelectableIndex
UI.ClampSelection = ClampSelection
UI.IsSubheading = IsSubheading
UI.GetRowCount = GetRowCount
