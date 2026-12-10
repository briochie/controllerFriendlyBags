-- briochieControllerFriendlyBags: the bag window (create, open, close, show, hide)
local _, ns = ...
local L = ns.L
local UI = ns.UI
local state = ns.state
local FRAME_REF, SECURE_ACTION, MOUSE_BUTTON = UI.FRAME_REF, UI.SECURE_ACTION, UI.MOUSE_BUTTON

local DEFAULT_POSITION_OFFSET_X, DEFAULT_POSITION_OFFSET_Y = -100, 120   -- from the screen's bottom right
local LEGEND_CLAMP_SPACE = 40             -- keep the button legend under the window on screen
local BANNER_TOP_FALLBACK = -22           -- if the window template has no title bar texture
local HEADER_LEFT, HEADER_TOP = 16, -12   -- tab name in the inset
local HEADER_COUNT_GAP = 8                -- tab name to item count
local HEADER_DIVIDER_HEIGHT = 8
local HEADER_DIVIDER_INSET_X = 10
local HEADER_DIVIDER_TOP = -42
local HEADER_DIVIDER_ALPHA = 0.9
local USED_SLOTS_GAP = 14                 -- "Used slots" to the search box
local SECURE_CLOSE_FRAME_LEVEL_OFFSET = 3 -- above the template's close button
local CLOSE_BUTTON_SIZE = 24              -- fallback close button
local CLOSE_BUTTON_INSET = 4

local isClosingForCombat

---------------------------------------------------------------------------
-- Open / close
---------------------------------------------------------------------------
-- [ooc] (In combat, the keyboard bag keys open the window through the
-- secure toggle button.)
function ns.Open()
    if not UI.frame or InCombatLockdown() or UI.frame:IsShown() then return end
    UI.frame:Show()
end

-- [ooc] forCombat: the window closes because combat starts. New item marks stay.
function ns.Close(forCombat)
    if not UI.frame or not UI.frame:IsShown() or InCombatLockdown() then return end
    isClosingForCombat = forCombat and true or false
    UI.frame:Hide()
    isClosingForCombat = false
end

-- [ooc] Keyring button (mouse): open the window on the Keyring tab, switch
-- to it, or close the window if the Keyring tab already shows.
function ns.ToggleKeyringTab()
    if not UI.frame or InCombatLockdown() then return end
    local keyringTabIndex = ns.GetKeyringTabIndex()
    if ns.IsShown() then
        if not keyringTabIndex or state.tabIndex == keyringTabIndex then
            ns.Close()
        else
            ns.SelectTab(keyringTabIndex, ns.INPUT_SOURCE.MOUSE)
        end
        return
    end
    -- The window opens on the last used tab, so make that the Keyring tab.
    ns.characterDB.lastTab = ns.GetKeyringTabKey()
    ns.Open()
end

-- [ooc]
function ns.Toggle()
    if ns.IsShown() then ns.Close() else ns.Open() end
end

-- [ooc] Escape closes the window, but not in combat (a protected window
-- cannot be hidden by Blizzard's Escape code in combat).
function ns.SetCloseOnEscape(isEnabled)
    if not UI.frame then return end
    local windowName = UI.frame:GetName()
    for i = #UISpecialFrames, 1, -1 do
        if UISpecialFrames[i] == windowName then table.remove(UISpecialFrames, i) end
    end
    if isEnabled then table.insert(UISpecialFrames, windowName) end
end

-- [combat-safe] In the Gamepad UI the window has a focus glow (a child
-- frame). Blizzard puts that glow one level below the first tab, so the
-- tabs draw on top (PanelTemplates_SetNumTabs). Do the same for the tab
-- flyout, its arrows, the LB / RB glyphs and the button legend.
local function GetGamepadFocusGlow()
    if UI.frame.GetFocusFrameGlow then
        local succeeded, focusGlow = pcall(UI.frame.GetFocusFrameGlow, UI.frame)
        if succeeded and focusGlow then return focusGlow end
    end
    return UI.frame.FrameGlow
end

-- [ooc]
local function RaiseFlyoutAboveFocusGlow()
    if not UI.tabStrip or InCombatLockdown() then return end
    local focusGlow = GetGamepadFocusGlow()
    if not focusGlow then return end
    local strata, level = focusGlow:GetFrameStrata(), focusGlow:GetFrameLevel() + 1
    for _, frame in ipairs({ UI.tabStrip, UI.tabUpArrow, UI.tabDownArrow, UI.glyphHolder, UI.legend }) do
        if frame:GetFrameStrata() ~= strata then frame:SetFrameStrata(strata) end
        if frame:GetFrameLevel() < level then frame:SetFrameLevel(level) end
    end
end

-- [combat-safe]
local function OnWindowShow()
    ns.windowOpenedAt = GetTime()
    RaiseFlyoutAboveFocusGlow()
    ns.UpdateTabGlyphs()
    UI.PlaySoundKit("IG_BACKPACK_OPEN")
    ns.UpdateMoney()
    if InCombatLockdown() then
        -- Opened in combat (keyboard bag key): show the lists written
        -- before combat. Bag changes while the window was closed were not
        -- applied, so update the rows from their slots first. The
        -- controller stays with the game.
        ns.UpdateSlotsLive(true)
        ns.OnRendered()
        return
    end
    ns.ClearSearch()
    state.selectedIndex = UI.SEARCH_ROW_INDEX
    state.scrollOffset = 0
    ns.Refresh()
    local inputSource = ns.IsGamepadUIEnabled() and ns.INPUT_SOURCE.GAMEPAD or ns.INPUT_SOURCE.MOUSE
    ns.SetSelection(UI.GetFirstSelectableIndex(), inputSource)
    ns.NavRegister()
    ns.ApplyBindings()
end

-- [combat-safe]
local function OnWindowHide()
    ns.windowClosedAt = GetTime()
    UI.PlaySoundKit("IG_BACKPACK_CLOSE")
    ns.ClosePopup()
    ns.ClearSearchFocus()
    ns.isGamepadCompareOn = false
    UI.HideTooltipIfOwner(UI.frame)
    if not isClosingForCombat then ns.MarkAllSeen() end
    ns.NavUnregister()
    ns.ApplyBindings()
end

---------------------------------------------------------------------------
-- Create the window
---------------------------------------------------------------------------
-- [ooc]
local function SavePosition()
    local point, _, relativePoint, offsetX, offsetY = UI.frame:GetPoint(1)
    ns.characterDB.windowPosition = { point = point, relativePoint = relativePoint, x = offsetX, y = offsetY }
end

-- [ooc]
local function RestorePosition()
    UI.frame:ClearAllPoints()
    local savedPosition = ns.characterDB.windowPosition
    if type(savedPosition) == "table" and savedPosition.point then
        UI.frame:SetPoint(savedPosition.point, UIParent, savedPosition.relativePoint, savedPosition.x, savedPosition.y)
    else
        UI.frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", DEFAULT_POSITION_OFFSET_X, DEFAULT_POSITION_OFFSET_Y)
    end
end

-- [login] The movable, protected window frame (ButtonFrameTemplate).
local function CreateWindowFrame()
    -- SecureFrameTemplate makes the window protected, so secure buttons can
    -- show and hide it during combat.
    local window = CreateFrame("Frame", ns.FRAME_NAME.WINDOW, UIParent, "ButtonFrameTemplate, SecureFrameTemplate")
    window:SetSize(UI.WINDOW_WIDTH, UI.WINDOW_HEIGHT)
    window:SetFrameStrata("MEDIUM")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    -- Keep the tab flyout and the button legend on the screen too.
    window:SetClampRectInsets(-(UI.TAB_STRIP_WIDTH - UI.TAB_STRIP_PADDING), 0, 0, -LEGEND_CLAMP_SPACE)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:RegisterForDrag(MOUSE_BUTTON.LEFT)
    window:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
    window:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition()
    end)
    -- Dropping an item on the window puts it in the first free bag slot.
    -- Dropping it on a row does the same (UI/Rows.lua).
    local function DropOnWindow()
        if CursorHasItem() then ns.PutCursorItemInBagsOrShowError() end
    end
    window:SetScript("OnReceiveDrag", DropOnWindow)
    window:SetScript("OnMouseUp", function(_, mouseButton)
        if mouseButton == MOUSE_BUTTON.LEFT then DropOnWindow() end
    end)
    window:Hide()

    if ButtonFrameTemplate_HideButtonBar then pcall(ButtonFrameTemplate_HideButtonBar, window) end
    if window.SetTitle then
        window:SetTitle(L.WINDOW_TITLE)
    elseif window.TitleText then
        window.TitleText:SetText(L.WINDOW_TITLE)
    end
    if window.SetPortraitToAsset then
        pcall(window.SetPortraitToAsset, window, ns.BAG_ICON)
    elseif window.portrait and SetPortraitToTexture then
        pcall(SetPortraitToTexture, window.portrait, ns.BAG_ICON)
    end
    return window
end

-- [login] The inset (dark list background) and the banner above it.
local function CreateInsetAndBanner(window)
    UI.inset = window.Inset or CreateFrame("Frame", nil, window, "BackdropTemplate")
    UI.inset:ClearAllPoints()
    UI.inset:SetPoint("TOPLEFT", window, "TOPLEFT", UI.INSET_SIDE, -UI.INSET_TOP)
    UI.inset:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -UI.INSET_SIDE, UI.INSET_BOTTOM)

    -- The banner: from the bottom of the title bar to the top of the inset
    -- (right of the portrait). Used slots, the search box and the special
    -- bags go in it, anchored to its vertical middle.
    UI.banner = CreateFrame("Frame", nil, window)
    local titleBarAnchor = window.TitleContainer or window.TitleBg
        or (window:GetName() and _G[window:GetName() .. "TitleBg"])
    if titleBarAnchor then
        UI.banner:SetPoint("TOP", titleBarAnchor, "BOTTOM", 0, 0)
    else
        UI.banner:SetPoint("TOP", window, "TOP", 0, BANNER_TOP_FALLBACK)
    end
    UI.banner:SetPoint("BOTTOM", UI.inset, "TOP", 0, 0)
    UI.banner:SetPoint("LEFT", window, "LEFT", 0, 0)
    UI.banner:SetPoint("RIGHT", window, "RIGHT", 0, 0)
end

-- [login] Header: at the top of the inset, with a divider line under it
-- (the same layout as the spellbook page headers). The tab name is in a
-- large font, the item count after it.
local function CreateHeader()
    UI.tabLabel = UI.inset:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    if GameFontNormalHuge then UI.tabLabel:SetFontObject("GameFontNormalHuge") end
    UI.tabLabel:SetPoint("TOPLEFT", UI.inset, "TOPLEFT", HEADER_LEFT, HEADER_TOP)
    UI.tabLabel:SetJustifyH("LEFT")
    UI.tabCountText = UI.inset:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    UI.tabCountText:SetPoint("LEFT", UI.tabLabel, "RIGHT", HEADER_COUNT_GAP, 0)
    local divider = UI.inset:CreateTexture(nil, "ARTWORK")
    divider:SetTexture(UI.TEXTURE.DIVIDER)
    divider:SetHeight(HEADER_DIVIDER_HEIGHT)
    divider:SetPoint("TOPLEFT", UI.inset, "TOPLEFT", HEADER_DIVIDER_INSET_X, HEADER_DIVIDER_TOP)
    divider:SetPoint("TOPRIGHT", UI.inset, "TOPRIGHT", -HEADER_DIVIDER_INSET_X, HEADER_DIVIDER_TOP)
    divider:SetVertexColor(UI.UnpackColor(UI.COLOR_GOLD, HEADER_DIVIDER_ALPHA))
end

-- [login] Secure close button on top of the normal one. It works in combat too.
local function CreateSecureCloseButton(window)
    local blizzardCloseButton = window.CloseButton or (window:GetName() and _G[window:GetName() .. "CloseButton"])
    local secureCloseButton = CreateFrame("Button", ns.FRAME_NAME.SECURE_CLOSE, window, "SecureHandlerClickTemplate")
    if blizzardCloseButton then
        secureCloseButton:SetAllPoints(blizzardCloseButton)
        secureCloseButton:SetFrameLevel(blizzardCloseButton:GetFrameLevel() + SECURE_CLOSE_FRAME_LEVEL_OFFSET)
        -- Show the normal close button's hover and pushed look.
        secureCloseButton:HookScript("OnEnter", function() blizzardCloseButton:LockHighlight() end)
        secureCloseButton:HookScript("OnLeave", function()
            blizzardCloseButton:UnlockHighlight()
            blizzardCloseButton:SetButtonState("NORMAL")
        end)
        secureCloseButton:HookScript("OnMouseDown", function() blizzardCloseButton:SetButtonState("PUSHED") end)
        secureCloseButton:HookScript("OnMouseUp", function() blizzardCloseButton:SetButtonState("NORMAL") end)
    else
        secureCloseButton:SetSize(CLOSE_BUTTON_SIZE, CLOSE_BUTTON_SIZE)
        secureCloseButton:SetPoint("TOPRIGHT", window, "TOPRIGHT", -CLOSE_BUTTON_INSET, -CLOSE_BUTTON_INSET)
        secureCloseButton:SetNormalTexture(UI.TEXTURE.CLOSE_BUTTON)
        secureCloseButton:SetHighlightTexture(UI.TEXTURE.CLOSE_BUTTON_HIGHLIGHT, "ADD")
    end
    secureCloseButton:RegisterForClicks("LeftButtonUp")
    secureCloseButton:SetFrameRef(FRAME_REF.WINDOW, window)
    secureCloseButton:SetAttribute(SECURE_ACTION.ON_CLICK, UI.SNIPPET_CLOSE)
end

-- [login] Secure toggles for the keyboard bag keys and the keyring hotkey
-- (bound in BagHooks.lua). They work in and out of combat.
local function CreateSecureToggles(window)
    local secureToggleButton = CreateFrame("Button", ns.FRAME_NAME.TOGGLE, UIParent, "SecureHandlerClickTemplate")
    secureToggleButton:RegisterForClicks("AnyDown")
    secureToggleButton:SetFrameRef(FRAME_REF.WINDOW, window)
    secureToggleButton:SetAttribute(SECURE_ACTION.ON_CLICK, UI.SNIPPET_TOGGLE)

    -- Opens the window on the Keyring tab, or closes it if the Keyring tab already shows.
    local secureKeyringToggleButton = CreateFrame("Button", ns.FRAME_NAME.KEYRING_TOGGLE, UIParent,
        "SecureHandlerClickTemplate")
    secureKeyringToggleButton:RegisterForClicks("AnyDown")
    secureKeyringToggleButton:SetFrameRef(FRAME_REF.WINDOW, window)
    secureKeyringToggleButton:SetFrameRef(FRAME_REF.CONTROLLER, UI.controller)
    secureKeyringToggleButton:SetAttribute(SECURE_ACTION.ON_CLICK, UI.SNIPPET_KEYRING_TOGGLE)
end

-- [login] Bag, money and currency events.
local function RegisterWindowEvents()
    local function OnBagChange() ns.RequestRefresh() end
    local function UpdateRowsIfShown() if ns.IsShown() then ns.UpdateRows() end end
    local function OnMoneyChange() if ns.IsShown() then ns.UpdateMoney() end end
    ns.OnEvent("BAG_UPDATE_DELAYED", OnBagChange)
    -- Equip / swap (also in combat). Data/NewItems.lua handles this event
    -- first (it loads earlier), so the unequipped item is known.
    ns.OnEvent("PLAYER_EQUIPMENT_CHANGED", OnBagChange)
    ns.OnEvent("ITEM_LOCK_CHANGED", function(_, bagID, slot)
        if bagID and slot then UI.ForgetRightClick(bagID, slot) end
        UpdateRowsIfShown()     -- gray / ungray at once
        OnBagChange()
    end)
    ns.OnEvent("GET_ITEM_INFO_RECEIVED", OnBagChange)
    ns.OnEvent("QUEST_LOG_UPDATE", OnBagChange)
    ns.OnEvent("PLAYER_MONEY", OnMoneyChange)
    -- Item cooldowns started or ended: update the cooldown swipes.
    ns.OnEvent("BAG_UPDATE_COOLDOWN", UpdateRowsIfShown)
    ns.OnEvent("CURRENCY_DISPLAY_UPDATE", OnMoneyChange)
    if BackpackTokenFrame and BackpackTokenFrame.Update then
        hooksecurefunc(BackpackTokenFrame, "Update", OnMoneyChange)
    elseif ManageBackpackTokenFrame then
        hooksecurefunc("ManageBackpackTokenFrame", OnMoneyChange)
    end
end

-- [login]
function ns.CreateWindow()
    if UI.frame then return UI.frame end
    local window = CreateWindowFrame()
    UI.frame = window

    UI.CreateController(window)
    UI.CreateTabStrip(window)
    CreateInsetAndBanner(window)
    CreateHeader()
    UI.CreateSearchBox(window)
    UI.CreateCleanupButton(window)
    UI.CreateListArea()

    -- Used slots: in the banner, left of the search box.
    UI.usedSlotsText = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    UI.usedSlotsText:SetPoint("RIGHT", UI.searchBox, "LEFT", -USED_SLOTS_GAP, 0)
    UI.usedSlotsText:SetJustifyH("RIGHT")

    UI.CreateFooter(window)

    -- Row pool: ROW_COUNT rows; the window height is sized to fit them
    -- exactly (UI/Constants.lua).
    for rowIndex = 1, UI.ROW_COUNT do UI.CreateRow(rowIndex) end
    UI.controller:SetAttribute(UI.ATTRIBUTE.ROW_COUNT, UI.ROW_COUNT)

    window:SetScript("OnShow", OnWindowShow)
    window:SetScript("OnHide", OnWindowHide)
    ns.SetCloseOnEscape(true)
    RestorePosition()

    CreateSecureCloseButton(window)
    CreateSecureToggles(window)
    RegisterWindowEvents()
    UI.HookBagBarButtons()
    UI.InstallTooltipHooks()
    UI.InstallRowHooks()
    return window
end
