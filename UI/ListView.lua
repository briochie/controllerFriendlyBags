-- briochieControllerFriendlyBags: list view (scroll, selection, refresh, search, Cleanup)
local _, ns = ...
local L = ns.L
local UI = ns.UI
local state = ns.state
local ATTRIBUTE = UI.ATTRIBUTE
local SEARCH_ROW_INDEX = UI.SEARCH_ROW_INDEX
local ALL_ITEMS_TAB_INDEX = 1             -- All Items is always the first tab

-- List edge fades ("more items" marks).
local FADE_HEIGHT = 26
local FADE_FRAME_LEVEL_OFFSET = 30        -- above the rows
local FADE_DARK_ALPHA = 0.85
local FADE_CLEAR_ALPHA = 0
local FADE_ARROW_SIZE = 16
local FADE_ARROW_INSET = 1
local FADE_ARROW_SUBLEVEL = 2
-- Scroll bar: right of the list area.
local SCROLL_BAR_OFFSET_X = 6
local SCROLL_BAR_INSET_Y = 2
-- Search box and its focus glow.
local SEARCH_BOX_WIDTH, SEARCH_BOX_HEIGHT = 200, 20
local SEARCH_BOX_RIGHT_OFFSET = -48       -- room for the Cleanup button
local SEARCH_GLOW_LEFT_OUTSET = 8         -- the search icon sticks out on the left
local DISABLED_SEARCH_ALPHA = 0.5
-- Cleanup button: same size and art as BagItemAutoSortButton (ContainerFrame.xml).
local CLEANUP_BUTTON_WIDTH, CLEANUP_BUTTON_HEIGHT = 28, 26
local CLEANUP_HIGHLIGHT_WIDTH, CLEANUP_HIGHLIGHT_HEIGHT = 24, 23
local CLEANUP_BUTTON_GAP = 6              -- from the search box
local NEXT_FRAME = 0

local isUpdatingScrollBar

---------------------------------------------------------------------------
-- Scroll bar and "more items" marks
---------------------------------------------------------------------------
-- [combat-safe] The largest scroll offset of the current list.
local function GetMaxScrollOffset()
    return math.max(0, #state.currentList - UI.GetRowCount())
end

-- [combat-safe]
function ns.UpdateScroll()
    local entryCount = #state.currentList
    local rowCount = UI.GetRowCount()
    local maxOffset = GetMaxScrollOffset()
    isUpdatingScrollBar = true
    UI.scrollBar:SetVisibleExtentPercentage(maxOffset > 0 and (rowCount / entryCount) or 1)
    UI.scrollBar:SetPanExtentPercentage(maxOffset > 0 and (1 / maxOffset) or 1)
    UI.scrollBar:SetScrollPercentage(maxOffset > 0 and (state.scrollOffset / maxOffset) or 0, true)
    UI.scrollBar:SetScrollAllowed(maxOffset > 0)
    isUpdatingScrollBar = false
    UI.fadeTop:SetShown(state.scrollOffset > 0)
    UI.fadeBottom:SetShown(state.scrollOffset < maxOffset)
end

-- [ooc] Scroll the list to an offset.
function ns.SetOffset(scrollOffset)
    if InCombatLockdown() then return end
    scrollOffset = math.max(0, math.min(GetMaxScrollOffset(), scrollOffset))
    if scrollOffset ~= state.scrollOffset or UI.controller:GetAttribute(ATTRIBUTE.OFFSET) ~= scrollOffset then
        state.scrollOffset = scrollOffset
        UI.Render()
    end
end

-- [login] A fade at the top or bottom edge (edge = "TOP" or "BOTTOM") of the
-- list, with an arrow: shows that there are more rows to scroll to.
local function CreateListEdgeFade(edge)
    local isTop = edge == "TOP"
    local fadeFrame = CreateFrame("Frame", nil, UI.listArea)
    fadeFrame:SetHeight(FADE_HEIGHT)
    fadeFrame:SetPoint(edge .. "LEFT", UI.listArea, edge .. "LEFT", 0, 0)
    fadeFrame:SetPoint(edge .. "RIGHT", UI.listArea, edge .. "RIGHT", 0, 0)
    fadeFrame:SetFrameLevel(UI.listArea:GetFrameLevel() + FADE_FRAME_LEVEL_OFFSET)
    local gradient = fadeFrame:CreateTexture(nil, "OVERLAY")
    gradient:SetAllPoints()
    gradient:SetColorTexture(UI.UnpackColor(UI.COLOR_BLACK))
    local topAlpha = isTop and FADE_DARK_ALPHA or FADE_CLEAR_ALPHA
    local bottomAlpha = isTop and FADE_CLEAR_ALPHA or FADE_DARK_ALPHA
    local black = UI.COLOR_BLACK
    if CreateColor and gradient.SetGradient then
        pcall(gradient.SetGradient, gradient, "VERTICAL",
            CreateColor(UI.UnpackColor(black, bottomAlpha)), CreateColor(UI.UnpackColor(black, topAlpha)))
    elseif gradient.SetGradientAlpha then
        pcall(gradient.SetGradientAlpha, gradient, "VERTICAL",
            black[1], black[2], black[3], bottomAlpha, black[1], black[2], black[3], topAlpha)
    end
    local arrow = fadeFrame:CreateTexture(nil, "OVERLAY", nil, FADE_ARROW_SUBLEVEL)
    arrow:SetSize(FADE_ARROW_SIZE, FADE_ARROW_SIZE)
    arrow:SetTexture(isTop and UI.TEXTURE.ARROW_UP or UI.TEXTURE.ARROW_DOWN)
    arrow:SetPoint(edge, fadeFrame, edge, 0, isTop and -FADE_ARROW_INSET or FADE_ARROW_INSET)
    fadeFrame:Hide()
    return fadeFrame
end

-- [combat-safe] Runs after every render (through the "rendered" signal
-- attribute, see UI/SecureController.lua), whether a snippet or Render()
-- started it. A tab change is detected here: when the controller's tab
-- differs from state.tabIndex, the player clicked a tab (secure click).
-- That is why normal code must set state.tabIndex before calling Render().
function ns.OnRendered()
    if not UI.controller then return end
    local tabIndex = UI.controller:GetAttribute(ATTRIBUTE.TAB) or ALL_ITEMS_TAB_INDEX
    local tabChanged = tabIndex ~= state.tabIndex
    local previousTab = state.tabs[state.tabIndex]
    local isLeavingNewItemsTab = tabChanged and previousTab and previousTab.key == ns.TAB_KEY.NEW
    state.tabIndex = tabIndex
    state.scrollOffset = UI.controller:GetAttribute(ATTRIBUTE.OFFSET) or 0
    state.currentList = state.tabLists[tabIndex] or {}
    if tabChanged then
        -- A tab was clicked (secure click).
        UI.PlayTabSound()
        if state.tabs[tabIndex] then ns.characterDB.lastTab = state.tabs[tabIndex].key end
        if not InCombatLockdown() then
            if state.searchText ~= "" then
                -- Searching shows All Items; selecting another tab ends the
                -- search, and All Items goes back to its full list. Render
                -- again: Render() runs OnRendered again (tab unchanged),
                -- then this call continues below, so the selection, the
                -- controller use button and the bindings follow the new list.
                ns.ClearSearch()
                UI.BuildLists()
                UI.WriteAttributes()
                UI.Render()
                state.currentList = state.tabLists[tabIndex] or {}
            end
            ns.RebuildTabButtons()
        else
            ns.RefreshTabVisuals()
        end
        state.selectedIndex = UI.GetFirstSelectableIndex()
    end
    ns.UpdateRows()
    ns.UpdateScroll()
    if tabChanged and not InCombatLockdown() then
        ns.UpdateUseButton()
        ns.ApplyBindings()
    end
    if isLeavingNewItemsTab then ns.OnLeftNewTab() end
end

-- [combat-safe] The player switched away from New Items: every new mark
-- clears. Out of combat the lists rebuild (New Items then hides); in combat
-- only the glows change, and the lists rebuild when combat ends.
function ns.OnLeftNewTab()
    ns.MarkAllSeen(state.filledSlots)
    for _, entry in ipairs(state.filledSlots) do entry.isNew = false end
    if InCombatLockdown() then
        UI.CountTabItems()
        ns.RefreshTabVisuals()
        ns.UpdateRows()
    else
        ns.Refresh()
    end
end

---------------------------------------------------------------------------
-- Selection. Index 0 is the search box. inputSource: ns.INPUT_SOURCE.
---------------------------------------------------------------------------
-- [combat-safe]
function ns.SetSelection(listIndex, inputSource)
    if not UI.frame then return end
    state.selectedIndex = math.max(SEARCH_ROW_INDEX, math.min(listIndex, #state.currentList))
    state.isCleanupSelected = false
    UI.ClampSelection()
    listIndex = state.selectedIndex
    local isMouse = inputSource == ns.INPUT_SOURCE.MOUSE

    -- New marks clear when the window closes or the player leaves New
    -- Items (ns.OnLeftNewTab), not on selection.

    -- The controller scrolls the selection into view (the mouse is already on it).
    local didRender = false
    if not isMouse and listIndex > SEARCH_ROW_INDEX and not InCombatLockdown() then
        local newOffset = state.scrollOffset
        -- Keep the subheading above the item in view too.
        local topIndexToShow = (listIndex > 1 and UI.IsSubheading(listIndex - 1)) and listIndex - 1 or listIndex
        if topIndexToShow <= newOffset then
            newOffset = topIndexToShow - 1
        elseif listIndex > newOffset + UI.GetRowCount() then
            newOffset = listIndex - UI.GetRowCount()
        end
        if newOffset ~= state.scrollOffset then
            ns.SetOffset(newOffset)
            didRender = true
        end
    end
    if not didRender then ns.UpdateRows() end

    ns.UpdateUseButton()
    if not isMouse then ns.ShowGamepadTooltip() end
    ns.ApplyBindings()
end

-- [combat-safe] Controller: select the Cleanup button (true) or go back to
-- the search box (false). Both are index 0.
function ns.SelectCleanupButton(isSelected)
    state.selectedIndex = SEARCH_ROW_INDEX
    state.isCleanupSelected = isSelected and true or false
    ns.UpdateRows()
    ns.UpdateUseButton()
    ns.ShowGamepadTooltip()
    ns.ApplyBindings()
end

-- [combat-safe] Move the selection up (-1) or down (1).
function ns.MoveSelection(direction)
    local entryCount = #state.currentList
    local targetIndex = state.selectedIndex + direction
    -- Skip subheadings in the direction of the move.
    while targetIndex > SEARCH_ROW_INDEX and targetIndex <= entryCount and UI.IsSubheading(targetIndex) do
        targetIndex = targetIndex + direction
    end
    if targetIndex < SEARCH_ROW_INDEX then targetIndex = SEARCH_ROW_INDEX end
    if targetIndex > entryCount then targetIndex = state.selectedIndex end
    ns.ClearSearchFocus()
    ns.SetSelection(targetIndex, ns.INPUT_SOURCE.GAMEPAD)
end

---------------------------------------------------------------------------
-- Refresh from the bags. Out of combat only.
---------------------------------------------------------------------------
-- [ooc] Index in the current list of the previous selection: the same slot,
-- else the same item, or nil.
local function FindPreviousSelection(previousSelection)
    for listIndex, entry in ipairs(state.currentList) do
        if entry.bag == previousSelection.bag and entry.slot == previousSelection.slot then return listIndex end
    end
    if previousSelection.itemID then
        for listIndex, entry in ipairs(state.currentList) do
            if entry.itemID == previousSelection.itemID then return listIndex end
        end
    end
    return nil
end

-- [ooc] Scan the bags and rebuild everything: tabs, counts, lists, the
-- controller attributes and the rows.
function ns.Refresh()
    if not UI.frame or InCombatLockdown() then return end
    local previousSelection = ns.GetSelectedEntry()
    local allSlots, filledSlots, freeSlotCount, totalSlotCount = ns.Scan()
    ns.MarkNew(filledSlots)
    state.allSlots = allSlots
    state.filledSlots = filledSlots
    state.tabs = ns.GetVisibleTabs(filledSlots, state.hasCombatBuffer)
    UI.CountTabItems()

    -- The last used tab, or All Items if that tab is hidden now.
    local lastTabKey = ns.characterDB.lastTab or ns.TAB_KEY.ALL
    state.tabIndex = ALL_ITEMS_TAB_INDEX
    for tabIndex, tab in ipairs(state.tabs) do
        if tab.key == lastTabKey then
            state.tabIndex = tabIndex
            break
        end
    end

    UI.BuildLists()

    -- Keep the same slot selected if it is still in the list, else the same
    -- item, else the nearest row.
    if previousSelection then
        state.selectedIndex = FindPreviousSelection(previousSelection)
            or math.min(state.selectedIndex, #state.currentList)
    end
    UI.ClampSelection()
    state.scrollOffset = math.min(state.scrollOffset, GetMaxScrollOffset())

    UI.usedSlotsText:SetText(L.USED_SLOTS_FORMAT:format(totalSlotCount - freeSlotCount, totalSlotCount))
    ns.UpdateSpecialBags()
    UI.WriteAttributes()
    ns.RebuildTabButtons()
    UI.Render()
    ns.UpdateUseButton()
    ns.UpdateCleanupButton()
    if GameTooltip:GetOwner() == UI.frame then ns.ShowGamepadTooltip() end
end

local isRefreshQueued = false
-- [combat-safe] Refresh on the next frame (bag events come in bursts).
function ns.RequestRefresh()
    if isRefreshQueued or not ns.IsShown() then return end
    isRefreshQueued = true
    C_Timer.After(NEXT_FRAME, function()
        isRefreshQueued = false
        if not ns.IsShown() then return end
        if InCombatLockdown() then
            -- Live update: rows show what is in their slot now (weapon
            -- swaps, loot landing in an empty slot, items used up).
            ns.UpdateSlotsLive()
        else
            ns.Refresh()
        end
    end)
end

---------------------------------------------------------------------------
-- Search
---------------------------------------------------------------------------
-- [combat-safe]
function ns.FocusSearch()
    if UI.searchBox then
        state.selectedIndex = SEARCH_ROW_INDEX
        state.isCleanupSelected = false
        ns.UpdateRows()
        UI.searchBox:SetFocus()
    end
end

-- [combat-safe]
function ns.IsSearchFocused()
    return UI.searchBox and UI.searchBox:HasFocus() or false
end

-- [combat-safe]
function ns.ClearSearchFocus()
    if UI.searchBox and UI.searchBox:HasFocus() then UI.searchBox:ClearFocus() end
end

-- [combat-safe]
function ns.ClearSearch()
    state.searchText = ""
    if UI.searchBox then UI.searchBox:SetText("") end
end

-- [ooc] Typing switches to All Items and filters it (bag slots only).
-- Clearing the text keeps All Items.
local function OnSearchChanged(searchText)
    searchText = searchText or ""
    -- The box is disabled in combat (ns.SetSearchEnabled); ignore anything else.
    if searchText == state.searchText or InCombatLockdown() then return end
    state.searchText = searchText
    if searchText ~= "" and state.tabIndex ~= ALL_ITEMS_TAB_INDEX then
        UI.PlayTabSound()
        state.tabIndex = ALL_ITEMS_TAB_INDEX
        ns.characterDB.lastTab = ns.TAB_KEY.ALL
    end
    UI.BuildLists()
    state.scrollOffset = 0
    UI.ClampSelection()
    UI.WriteAttributes()
    ns.RebuildTabButtons()
    UI.Render()
    ns.UpdateUseButton()
    ns.ApplyBindings()
end

-- [ooc] The search box works only out of combat. Combat clears it
-- (Combat.lua) and disables it until combat ends.
function ns.SetSearchEnabled(isEnabled)
    local searchBox = UI.searchBox
    if not searchBox then return end
    if not isEnabled and searchBox:HasFocus() then searchBox:ClearFocus() end
    if isEnabled then
        if searchBox.Enable then searchBox:Enable() end
    elseif searchBox.Disable then
        searchBox:Disable()
    end
    searchBox:SetAlpha(isEnabled and 1 or DISABLED_SEARCH_ALPHA)
end

-- [login]
function UI.CreateSearchBox(window)
    local searchBox = CreateFrame("EditBox", ns.FRAME_NAME.SEARCH_BOX, window, "SearchBoxTemplate")
    UI.searchBox = searchBox
    searchBox:SetSize(SEARCH_BOX_WIDTH, SEARCH_BOX_HEIGHT)
    -- A little below the banner middle, so the search box sits in the middle
    -- of the visible grey bar (like the spellbook search box), left of the
    -- Cleanup button (UI.CreateCleanupButton).
    searchBox:SetPoint("RIGHT", UI.banner, "RIGHT", SEARCH_BOX_RIGHT_OFFSET, UI.BANNER_ITEM_OFFSET_Y)
    searchBox:SetAutoFocus(false)
    searchBox:HookScript("OnTextChanged", function(self) OnSearchChanged(self:GetText()) end)
    searchBox:HookScript("OnEditFocusGained", function()
        state.selectedIndex = SEARCH_ROW_INDEX
        state.isCleanupSelected = false
        ns.UpdateRows()
        ns.ApplyBindings()
    end)
    searchBox:HookScript("OnEditFocusLost", function()
        ns.ApplyBindings()
    end)
    searchBox:HookScript("OnEnterPressed", function(self) self:ClearFocus() end)

    UI.searchGlow = UI.CreateHighlight(searchBox, "BACKGROUND", 0, UI.COLOR_GOLD, UI.FOCUS_GLOW_ALPHA)
    UI.searchGlow:SetPoint("TOPLEFT", searchBox, "TOPLEFT", -SEARCH_GLOW_LEFT_OUTSET, UI.FOCUS_GLOW_OUTSET)
    UI.searchGlow:SetPoint("BOTTOMRIGHT", searchBox, "BOTTOMRIGHT", UI.FOCUS_GLOW_OUTSET, -UI.FOCUS_GLOW_OUTSET)
    UI.searchGlow:Hide()
end

---------------------------------------------------------------------------
-- Cleanup button (right of the search box), like the default bags' button
---------------------------------------------------------------------------
-- [combat-safe] Sort the bags with the game's Cleanup (C_Container.SortBags).
-- Out of combat the list refreshes from the bag events that follow. In
-- combat the rows keep their slots and show what lands in them, so tabs
-- can show mixed items until combat ends.
function ns.Cleanup()
    if not C_Container.SortBags then return end
    UI.PlaySoundKit("UI_BAG_SORTING_01")
    C_Container.SortBags()
end

-- [combat-safe] Gold glow while the controller selects it.
function ns.UpdateCleanupButton()
    if not UI.cleanupButton then return end
    UI.cleanupGlow:SetShown(ns.IsCleanupSelected())
end

-- [combat-safe]
local function ShowCleanupTooltip(cleanupButton)
    GameTooltip:SetOwner(cleanupButton, "ANCHOR_RIGHT")
    if GameTooltip_SetTitle then
        GameTooltip_SetTitle(GameTooltip, L.CLEANUP, HIGHLIGHT_FONT_COLOR)
        GameTooltip_AddNormalLine(GameTooltip, L.CLEANUP_DESCRIPTION)
    else
        GameTooltip:SetText(L.CLEANUP, UI.UnpackColor(UI.COLOR_WHITE))
        GameTooltip:AddLine(L.CLEANUP_DESCRIPTION, nil, nil, nil, true)
    end
    GameTooltip:Show()
end

-- [login]
function UI.CreateCleanupButton(window)
    local cleanupButton = CreateFrame("Button", ns.FRAME_NAME.CLEANUP_BUTTON, window)
    UI.cleanupButton = cleanupButton
    cleanupButton:SetSize(CLEANUP_BUTTON_WIDTH, CLEANUP_BUTTON_HEIGHT)
    cleanupButton:SetPoint("LEFT", UI.searchBox, "RIGHT", CLEANUP_BUTTON_GAP, 0)
    cleanupButton:SetNormalAtlas(UI.ATLAS.CLEANUP_BUTTON)
    cleanupButton:SetPushedAtlas(UI.ATLAS.CLEANUP_BUTTON_PUSHED)
    local highlightTexture = cleanupButton:CreateTexture(nil, "HIGHLIGHT")
    highlightTexture:SetTexture(UI.TEXTURE.SQUARE_HIGHLIGHT)
    highlightTexture:SetBlendMode("ADD")
    highlightTexture:SetSize(CLEANUP_HIGHLIGHT_WIDTH, CLEANUP_HIGHLIGHT_HEIGHT)
    highlightTexture:SetPoint("CENTER")
    cleanupButton:SetScript("OnClick", function() ns.Cleanup() end)
    cleanupButton:SetScript("OnEnter", ShowCleanupTooltip)
    cleanupButton:SetScript("OnLeave", UI.HideTooltipIfOwner)

    -- Controller selection glow (same look as the search box glow).
    UI.cleanupGlow = UI.CreateHighlight(cleanupButton, "BACKGROUND", 0, UI.COLOR_GOLD, UI.FOCUS_GLOW_ALPHA)
    UI.cleanupGlow:SetPoint("TOPLEFT", cleanupButton, "TOPLEFT", -UI.FOCUS_GLOW_OUTSET, UI.FOCUS_GLOW_OUTSET)
    UI.cleanupGlow:SetPoint("BOTTOMRIGHT", cleanupButton, "BOTTOMRIGHT", UI.FOCUS_GLOW_OUTSET, -UI.FOCUS_GLOW_OUTSET)
    UI.cleanupGlow:Hide()
end

-- [login]
function UI.CreateListArea()
    UI.listArea = CreateFrame("Frame", ns.FRAME_NAME.LIST_AREA, UI.inset, "SecureFrameTemplate")
    UI.listArea:SetPoint("TOPLEFT", UI.inset, "TOPLEFT", UI.LIST_AREA_LEFT, -UI.LIST_AREA_TOP)
    UI.listArea:SetPoint("BOTTOMRIGHT", UI.inset, "BOTTOMRIGHT", -UI.LIST_AREA_RIGHT, UI.LIST_AREA_BOTTOM)
    UI.listArea:EnableMouseWheel(true)
    -- Mouse wheel scrolls through secure code, so it works in combat.
    SecureHandlerSetFrameRef(UI.listArea, UI.FRAME_REF.CONTROLLER, UI.controller)
    SecureHandlerWrapScript(UI.listArea, "OnMouseWheel", UI.controller, UI.SNIPPET_LIST_WHEEL)

    -- Scroll bar: Blizzard's minimal scroll bar (the one in the professions
    -- window). Dragging the bar works out of combat; the mouse wheel works always.
    UI.scrollBar = CreateFrame("EventFrame", nil, UI.inset, "MinimalScrollBar")
    UI.scrollBar:SetPoint("TOPLEFT", UI.listArea, "TOPRIGHT", SCROLL_BAR_OFFSET_X, -SCROLL_BAR_INSET_Y)
    UI.scrollBar:SetPoint("BOTTOMLEFT", UI.listArea, "BOTTOMRIGHT", SCROLL_BAR_OFFSET_X, SCROLL_BAR_INSET_Y)
    UI.scrollBar:RegisterCallback(BaseScrollBoxEvents.OnScroll, function(_, scrollPercentage)
        if isUpdatingScrollBar or InCombatLockdown() or type(scrollPercentage) ~= "number" then return end
        ns.SetOffset(math.floor(scrollPercentage * GetMaxScrollOffset() + 0.5))
    end, UI.scrollBar)

    UI.fadeTop = CreateListEdgeFade("TOP")
    UI.fadeBottom = CreateListEdgeFade("BOTTOM")

    UI.emptyText = UI.listArea:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
    UI.emptyText:SetPoint("CENTER", UI.listArea, "CENTER", 0, 0)
    UI.emptyText:SetText(L.NO_ITEMS)
    UI.emptyText:Hide()
end
