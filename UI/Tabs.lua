-- briochieControllerFriendlyBags: tab flyout (secure icon tabs on the left of the window)
local _, ns = ...
local L = ns.L
local UI = ns.UI
local state = ns.state
local ATTRIBUTE, FRAME_REF = UI.ATTRIBUTE, UI.FRAME_REF
local tabButtons = UI.tabButtons

---------------------------------------------------------------------------
-- Tabs: a flyout of icon tabs on the left side of the window, like the
-- side tabs of the professions window. The flyout scrolls when the tabs
-- do not fit: LB / RB, the mouse wheel over the flyout, or the arrows.
-- Each tab is a secure button, and the flyout layout runs as a secure
-- snippet on the controller, so clicking and scrolling work in combat.
---------------------------------------------------------------------------
-- Blizzard's side tabs (SidePanelTabButtonMixin:OnEnter) place the tooltip
-- with ANCHOR_RIGHT, -4, -4. Our tabs are on the left, so it is mirrored.
local TAB_TOOLTIP_OFFSET_X, TAB_TOOLTIP_OFFSET_Y = 4, -4
local NEW_GLOW_SUBLEVEL = 2               -- above the selected texture
local NEW_PULSE_LOWEST_ALPHA = 0.2
local NEW_PULSE_SECONDS = 0.9
local EMPTY_TAB_ICON_ALPHA = 0.6          -- a tab with no items (only in combat)
local COUNT_TEXT_FROM_TAB_BOTTOM = 8      -- the count sits this far above the tab bottom
local UP_ARROW_OFFSET_Y = -2
-- The down arrow art sits higher in its texture than the up arrow art, so it
-- is moved further down to leave the same gap as the top arrow.
local DOWN_ARROW_OFFSET_Y = -6
local SCROLL_UP, SCROLL_DOWN = -1, 1

local tabScrollPixels = 0      -- copy of the controller's "tabscroll"

-- [combat-safe] Current flyout scroll and the largest scroll, read from the
-- controller. Same numbers as SNIPPET_TAB_LAYOUT (UI/SecureController.lua).
-- More tabs above: scroll > 0. More tabs below: scroll < maxScroll.
function UI.GetTabScrollRange()
    local controller = UI.controller
    if not controller then return 0, 0 end
    local tabCount = controller:GetAttribute(ATTRIBUTE.TAB_COUNT) or 0
    local stripHeight = controller:GetAttribute(ATTRIBUTE.STRIP_HEIGHT) or 0
    local maxScroll = math.max(0, UI.TAB_STRIP_END_SPACE + (tabCount - 1) * UI.TAB_SPACING + UI.TAB_HEIGHT
        + UI.TAB_STRIP_END_SPACE - stripHeight)
    local scroll = math.max(0, math.min(maxScroll, controller:GetAttribute(ATTRIBUTE.TAB_SCROLL) or 0))
    return scroll, maxScroll
end

-- [combat-safe] Top of a tab in the flyout, before scrolling (px down from
-- the flyout top). SNIPPET_TAB_LAYOUT places the tabs the same way.
local function GetTabTopOffset(tabIndex)
    return UI.TAB_STRIP_END_SPACE + (tabIndex - 1) * UI.TAB_SPACING
end

-- [combat-safe] Whole-pixel flyout height, as the secure layout uses it.
local function GetStripHeight()
    return math.floor(UI.tabStrip:GetHeight() or 0)
end

-- [combat-safe]
local function ShowTabTooltip(tabButton)
    local tab = state.tabs[tabButton.tabIndex]
    if not tab then return end
    GameTooltip:SetOwner(tabButton, "ANCHOR_LEFT", TAB_TOOLTIP_OFFSET_X, TAB_TOOLTIP_OFFSET_Y)
    GameTooltip:SetText(tab.name)
    GameTooltip:Show()
end

-- Mirror a texture left to right (the tab art faces right).
local function MirrorHorizontally(texture)
    local upperLeftX, upperLeftY, lowerLeftX, lowerLeftY, upperRightX, upperRightY, lowerRightX, lowerRightY =
        texture:GetTexCoord()
    texture:SetTexCoord(upperRightX, upperRightY, lowerRightX, lowerRightY, upperLeftX, upperLeftY, lowerLeftX, lowerLeftY)
end

-- Blizzard's tab art at TAB_SCALE of its atlas size.
local function SetScaledAtlas(texture, atlasName)
    texture:SetAtlas(atlasName)
    local atlasInfo = C_Texture.GetAtlasInfo(atlasName)
    if atlasInfo then texture:SetSize(atlasInfo.width * UI.TAB_SCALE, atlasInfo.height * UI.TAB_SCALE) end
end

-- [ooc]
local function CreateTabButton(tabIndex)
    local tabButton = CreateFrame("Button", ns.FRAME_NAME.TAB_PREFIX .. tabIndex, UI.tabStrip, "SecureHandlerClickTemplate")
    tabButton:SetSize(UI.TAB_WIDTH, UI.TAB_HEIGHT)
    tabButton.tabIndex = tabIndex   -- the tab tooltip looks up the tab by this

    local function CreateSideTabTexture(drawLayer, subLevel, atlasName)
        local texture = tabButton:CreateTexture(nil, drawLayer, nil, subLevel)
        SetScaledAtlas(texture, atlasName)
        MirrorHorizontally(texture)
        texture:SetPoint("CENTER")
        return texture
    end

    tabButton.background = CreateSideTabTexture("BACKGROUND", 0, UI.ATLAS.SIDE_TAB)

    tabButton.icon = tabButton:CreateTexture(nil, "ARTWORK")
    tabButton.icon:SetSize(UI.TAB_ICON_SIZE, UI.TAB_ICON_SIZE)
    tabButton.icon:SetPoint("CENTER", UI.TAB_ICON_OFFSET_X, 0)
    -- Icon edges cropped, as Blizzard's fillToInterior does.
    tabButton.icon:SetTexCoord(UI.ICON_CROP, 1 - UI.ICON_CROP, UI.ICON_CROP, 1 - UI.ICON_CROP)
    -- Rounded corners. The mask art also faces right; it is not mirrored,
    -- so it is moved by twice the icon offset to sit on the icon.
    local iconMask = tabButton:CreateMaskTexture()
    SetScaledAtlas(iconMask, UI.ATLAS.SIDE_TAB_MASK)
    iconMask:SetPoint("CENTER", UI.TAB_ICON_OFFSET_X * 2, 0)
    tabButton.icon:AddMaskTexture(iconMask)

    tabButton.selectedTexture = CreateSideTabTexture("OVERLAY", 0, UI.ATLAS.SIDE_TAB_SELECTED)
    tabButton.selectedTexture:Hide()

    -- New items: Blizzard's tab glow (the selected art, added, pulsing).
    tabButton.newGlow = CreateSideTabTexture("OVERLAY", NEW_GLOW_SUBLEVEL, UI.ATLAS.SIDE_TAB_SELECTED)
    tabButton.newGlow:SetBlendMode("ADD")
    tabButton.newGlow:SetVertexColor(UI.UnpackColor(UI.COLOR_GLOW))
    tabButton.newGlow:Hide()
    tabButton.newPulse = UI.CreatePulse(tabButton.newGlow, NEW_PULSE_LOWEST_ALPHA, NEW_PULSE_SECONDS)

    tabButton.highlightTexture = CreateSideTabTexture("HIGHLIGHT", 0, UI.ATLAS.SIDE_TAB_HOVER)

    tabButton.countText = tabButton:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    tabButton.countText:SetPoint("BOTTOMRIGHT", tabButton.icon, "BOTTOMRIGHT", -UI.COUNT_TEXT_INSET, UI.COUNT_TEXT_INSET)

    -- Edge fade: two gradient masks fixed to the top and bottom edges of the
    -- flyout (not to the tab), so a tab fades out as it scrolls past an
    -- edge, like the fades at the ends of the item list. The fade bands are
    -- as tall as the empty space above the first tab, so tabs that are not
    -- cut off are never faded. CLAMP extends the edge pixels of the mask:
    -- fully visible on the inner side, hidden on the outer side.
    local function CreateEdgeFadeMask(texturePath, edge)
        local fadeMask = tabButton:CreateMaskTexture()
        fadeMask:SetTexture(texturePath, "CLAMP", "CLAMP")
        fadeMask:SetPoint(edge .. "LEFT", UI.tabStrip, edge .. "LEFT", 0, 0)
        fadeMask:SetPoint(edge .. "RIGHT", UI.tabStrip, edge .. "RIGHT", 0, 0)
        fadeMask:SetHeight(UI.TAB_STRIP_END_SPACE)
        return fadeMask
    end
    local topFadeMask = CreateEdgeFadeMask(UI.TEXTURE.TAB_FADE_TOP, "TOP")
    local bottomFadeMask = CreateEdgeFadeMask(UI.TEXTURE.TAB_FADE_BOTTOM, "BOTTOM")
    for _, texture in ipairs({ tabButton.background, tabButton.icon, tabButton.selectedTexture,
                               tabButton.newGlow, tabButton.highlightTexture }) do
        texture:AddMaskTexture(topFadeMask)
        texture:AddMaskTexture(bottomFadeMask)
    end

    tabButton:RegisterForClicks("LeftButtonUp")
    tabButton:SetFrameRef(FRAME_REF.CONTROLLER, UI.controller)
    tabButton:SetAttribute(ATTRIBUTE.TAB_INDEX, tabIndex)
    tabButton:SetAttribute(UI.SECURE_ACTION.ON_CLICK, UI.SNIPPET_TAB_CLICK)
    tabButton:HookScript("OnEnter", ShowTabTooltip)
    tabButton:HookScript("OnLeave", UI.HideTooltipIfOwner)
    UI.WrapTabWheel(tabButton)
    UI.controller:SetFrameRef(FRAME_REF.TAB_PREFIX .. tabIndex, tabButton)

    tabButtons[tabIndex] = tabButton
    return tabButton
end

-- [combat-safe] The count text cannot be masked, so it fades by alpha as
-- its tab moves into the edge fade bands (see the edge masks in CreateTabButton).
local function UpdateTabCountFade()
    if not UI.tabStrip or not UI.controller then return end
    local stripHeight = UI.controller:GetAttribute(ATTRIBUTE.STRIP_HEIGHT) or GetStripHeight()
    local scroll = UI.controller:GetAttribute(ATTRIBUTE.TAB_SCROLL) or 0
    for tabIndex, tabButton in ipairs(tabButtons) do
        if tabButton:IsShown() then
            local countY = GetTabTopOffset(tabIndex) - scroll + UI.TAB_HEIGHT - COUNT_TEXT_FROM_TAB_BOTTOM
            local distanceToEdge = math.min(countY, stripHeight - countY)
            local alpha = math.max(0, math.min(1, distanceToEdge / UI.TAB_STRIP_END_SPACE))
            tabButton.countText:SetAlpha(alpha)
        end
    end
end

-- [ooc] Run the secure tab layout with the current scroll.
function ns.LayoutTabs()
    if not UI.tabStrip or not UI.controller or InCombatLockdown() then return end
    UI.controller:SetAttribute(ATTRIBUTE.TAB_COUNT, #state.tabs)
    UI.controller:SetAttribute(ATTRIBUTE.STRIP_HEIGHT, GetStripHeight())
    UI.controller:SetAttribute(ATTRIBUTE.TAB_SCROLL, tabScrollPixels)
    SecureHandlerExecute(UI.controller, [[ self:RunAttribute("layouttabs") ]])
    tabScrollPixels = UI.controller:GetAttribute(ATTRIBUTE.TAB_SCROLL) or 0
end

-- [ooc] Scroll the flyout so a tab is fully visible.
local function ScrollTabIntoView(tabIndex)
    if InCombatLockdown() or not UI.tabStrip then return end
    -- Keep the same empty space around the tab as at the ends of the flyout,
    -- so the first tab scrolls to exactly 0 and the last tab to exactly the
    -- end (with a smaller margin the "more tabs" arrows showed at both ends).
    local wantedTop = GetTabTopOffset(tabIndex) - UI.TAB_STRIP_END_SPACE
    local wantedBottom = GetTabTopOffset(tabIndex) + UI.TAB_HEIGHT + UI.TAB_STRIP_END_SPACE
    local stripHeight = GetStripHeight()
    if wantedTop < tabScrollPixels then
        tabScrollPixels = wantedTop
    elseif wantedBottom > tabScrollPixels + stripHeight then
        tabScrollPixels = wantedBottom - stripHeight
    end
    ns.LayoutTabs()
end

-- [combat-safe] The header: tab name and item count.
local function UpdateTabLabel()
    local currentTab = state.tabs[state.tabIndex]
    if UI.tabLabel and currentTab then
        UI.tabLabel:SetText(currentTab.name)
        -- While searching (always All Items): the number of matches.
        local shownCount = (state.searchText ~= "") and #state.currentList or (state.tabItemCounts[state.tabIndex] or 0)
        UI.tabCountText:SetText(L.TAB_COUNT_FORMAT:format(shownCount))
    end
end

-- [combat-safe] Tab look that can change in combat: icon state, count, new
-- mark, selected texture, label.
function ns.RefreshTabVisuals()
    for tabIndex, tabButton in ipairs(tabButtons) do
        local tab = state.tabs[tabIndex]
        if tab then
            local itemCount = state.tabItemCounts[tabIndex] or 0
            -- A tab with no items only shows in combat (New Items buffer, or
            -- a tab emptied during combat): dim its icon.
            local looksEmpty = itemCount == 0 and tab.key ~= ns.TAB_KEY.ALL
            tabButton.icon:SetTexture(tab.icon)
            tabButton.icon:SetDesaturated(looksEmpty)
            tabButton.icon:SetAlpha(looksEmpty and EMPTY_TAB_ICON_ALPHA or 1)
            tabButton.countText:SetText(itemCount > 0 and itemCount or "")
            -- Glow tabs with new items (not the current tab: its new items
            -- glow in the list).
            local showNewGlow = state.tabHasNewItems[tabIndex] and tabIndex ~= state.tabIndex and true or false
            UI.SetPulsing(tabButton.newGlow, tabButton.newPulse, showNewGlow)
            tabButton.selectedTexture:SetShown(tabIndex == state.tabIndex)
        end
    end
    UpdateTabLabel()
end

-- [ooc] Full tab update. Out of combat only (the tabs are protected).
function ns.RebuildTabButtons()
    if InCombatLockdown() then
        ns.RefreshTabVisuals()
        return
    end
    for tabIndex in ipairs(state.tabs) do
        local tabButton = tabButtons[tabIndex] or CreateTabButton(tabIndex)
        tabButton:Show()
    end
    for tabIndex = #state.tabs + 1, #tabButtons do tabButtons[tabIndex]:Hide() end
    ns.RefreshTabVisuals()
    ns.LayoutTabs()
    ScrollTabIntoView(state.tabIndex)
end

---------------------------------------------------------------------------
-- Tab sound, select and cycle
---------------------------------------------------------------------------
-- [combat-safe] Sound when the tab changes: the game's normal tab click
-- sound (the one the character window tabs use).
local function PlayTabSound()
    if not SOUNDKIT then return end
    local soundKitID = SOUNDKIT.IG_CHARACTER_INFO_TAB or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON
    if soundKitID then PlaySound(soundKitID) end
end

-- [ooc] Out of combat (controller, keys or code). In combat the secure tab
-- buttons change the tab. Selecting another tab ends a search, and leaving
-- New Items clears the new marks.
function ns.SelectTab(tabIndex, inputSource)
    if not state.tabs[tabIndex] or InCombatLockdown() then return end
    local isChangingTab = tabIndex ~= state.tabIndex
    local previousTab = state.tabs[state.tabIndex]
    local isLeavingNewItemsTab = isChangingTab and previousTab and previousTab.key == ns.TAB_KEY.NEW
    if isChangingTab then PlayTabSound() end
    if isChangingTab and state.searchText ~= "" then ns.ClearSearch() end
    state.tabIndex = tabIndex
    ns.characterDB.lastTab = state.tabs[tabIndex].key
    state.scrollOffset = 0
    UI.BuildLists()
    UI.WriteAttributes()
    ns.RebuildTabButtons()
    UI.Render()
    local selectionSource = inputSource == ns.INPUT_SOURCE.MOUSE and ns.INPUT_SOURCE.MOUSE or ns.INPUT_SOURCE.GAMEPAD
    ns.SetSelection(UI.GetFirstSelectableIndex(), selectionSource)
    if isLeavingNewItemsTab then ns.OnLeftNewTab() end
end

-- [ooc] LB / RB: go to the previous or next tab (direction -1 or 1). Tabs
-- with no items are skipped.
function ns.CycleTab(direction)
    local tabCount = #state.tabs
    for distance = 1, tabCount - 1 do
        local candidateIndex = ((state.tabIndex - 1 + direction * distance) % tabCount) + 1
        if (state.tabItemCounts[candidateIndex] or 0) > 0 or state.tabs[candidateIndex].key == ns.TAB_KEY.ALL then
            ns.SelectTab(candidateIndex, ns.INPUT_SOURCE.GAMEPAD)
            return
        end
    end
end

-- [combat-safe] After the secure tab layout runs (attribute "tablayout" changed).
function UI.OnTabLayout()
    tabScrollPixels = UI.controller:GetAttribute(ATTRIBUTE.TAB_SCROLL) or 0
    UpdateTabCountFade()
    ns.UpdateTabGlyphs()       -- the glyph arrows follow the scroll
end

-- [login]
function UI.CreateTabStrip(window)
    -- Tab flyout on the left side, outside the window border, below the
    -- portrait. It is clipped, so only the tabs that fit show.
    UI.tabStrip = CreateFrame("Frame", ns.FRAME_NAME.TAB_STRIP, window, "SecureFrameTemplate")
    UI.tabStrip:SetPoint("TOPRIGHT", window, "TOPLEFT", UI.TAB_STRIP_PADDING, -UI.TAB_STRIP_TOP_OFFSET)
    UI.tabStrip:SetPoint("BOTTOMRIGHT", window, "BOTTOMLEFT", UI.TAB_STRIP_PADDING, UI.TAB_STRIP_BOTTOM_OFFSET)
    UI.tabStrip:SetWidth(UI.TAB_STRIP_WIDTH)
    UI.tabStrip:SetClipsChildren(true)
    UI.WrapTabWheel(UI.tabStrip)
    UI.tabStrip:SetScript("OnSizeChanged", function() ns.LayoutTabs() end)
    UI.controller:SetFrameRef(FRAME_REF.TAB_STRIP, UI.tabStrip)

    -- Arrows above and below the flyout (secure, so they work in combat).
    local function CreateTabArrow(direction)
        local arrowButton = CreateFrame("Button", nil, window, "SecureHandlerClickTemplate")
        arrowButton:SetSize(UI.TAB_ARROW_SIZE, UI.TAB_ARROW_SIZE)
        local isUp = direction == SCROLL_UP
        arrowButton:SetNormalTexture(isUp and UI.TEXTURE.ARROW_UP or UI.TEXTURE.ARROW_DOWN)
        arrowButton:SetPushedTexture(isUp and UI.TEXTURE.ARROW_UP_PUSHED or UI.TEXTURE.ARROW_DOWN_PUSHED)
        arrowButton:SetHighlightTexture(UI.TEXTURE.BUTTON_HIGHLIGHT, "ADD")
        arrowButton:RegisterForClicks("LeftButtonUp")
        arrowButton:SetFrameRef(FRAME_REF.CONTROLLER, UI.controller)
        arrowButton:SetAttribute(ATTRIBUTE.DIRECTION, direction)
        arrowButton:SetAttribute(UI.SECURE_ACTION.ON_CLICK, UI.SNIPPET_TAB_ARROW)
        UI.WrapTabWheel(arrowButton)
        arrowButton:Hide()
        return arrowButton
    end
    UI.tabUpArrow = CreateTabArrow(SCROLL_UP)
    UI.tabUpArrow:SetPoint("BOTTOM", UI.tabStrip, "TOP", UI.TAB_CENTER_OFFSET_X, UP_ARROW_OFFSET_Y)
    UI.tabDownArrow = CreateTabArrow(SCROLL_DOWN)
    UI.tabDownArrow:SetPoint("TOP", UI.tabStrip, "BOTTOM", UI.TAB_CENTER_OFFSET_X, DOWN_ARROW_OFFSET_Y)
    UI.controller:SetFrameRef(FRAME_REF.TAB_UP_ARROW, UI.tabUpArrow)
    UI.controller:SetFrameRef(FRAME_REF.TAB_DOWN_ARROW, UI.tabDownArrow)
end

-- Shared with the other UI files.
UI.PlayTabSound = PlayTabSound
