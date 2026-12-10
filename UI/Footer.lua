-- briochieControllerFriendlyBags: footer: controller legend and glyphs, money,
-- currencies, and the special bag counts in the banner
local _, ns = ...
local L = ns.L
local UI = ns.UI
local currencyButtons = UI.currencyButtons
local legendEntries = UI.legendEntries

-- Controller legend (a footer box under the window).
local LEGEND_PADDING = 12
local LEGEND_ENTRY_SPACING = 16
local LEGEND_GLYPH_SIZE = 24
local LEGEND_GLYPH_TEXT_GAP = 4
local LEGEND_HEIGHT = 40
local LEGEND_OFFSET_X, LEGEND_OFFSET_Y = 16, 4
local LEGEND_FALLBACK_BACKGROUND_ALPHA = 0.8
-- LB / RB glyphs at the flyout ends. 36 px matches the shoulder button
-- glyphs on Blizzard's Gamepad UI windows (the glyph art has empty space
-- around the button).
local FLYOUT_GLYPH_SIZE = 36
local FLYOUT_GLYPH_OVERLAP = 6            -- overlaps the empty space above the first / below the last tab
local FLYOUT_GLYPH_ARROW_SIZE = 20
local FLYOUT_GLYPH_ARROW_OVERLAP_TOP = 8  -- the arrow overlaps the glyph's empty edge
local FLYOUT_GLYPH_ARROW_OFFSET_BOTTOM = 2  -- the down arrow art sits high in its texture
local ALPHA_EPSILON = 0.01
-- Money and currencies.
local MONEY_OFFSET_X, MONEY_OFFSET_Y = -14, 9
local MAX_TRACKED_CURRENCIES = 10
local CURRENCY_BUTTON_HEIGHT = 20
local CURRENCY_ICON_SIZE = 18
local CURRENCY_WIDTH_SLACK = 2
local CURRENCY_SPACING = 14
local CURRENCY_OFFSET_X, CURRENCY_OFFSET_Y = 16, 5
local QUESTION_MARK_ICON_FILE_ID = 134400  -- INV_Misc_QuestionMark
-- Special bags: icon as tall as the Cleanup button, the count right of it.
local SPECIAL_BAG_ICON_SIZE = 26
local SPECIAL_BAG_TEXT_GAP = 4
local SPECIAL_BAG_WIDTH_SLACK = 2
local SPECIAL_BAG_SPACING = 12
local SPECIAL_BAG_LEFT_OFFSET = 66        -- right of the portrait

---------------------------------------------------------------------------
-- Controller glyphs and the button legend (Gamepad UI only). The look is
-- the one Blizzard uses in the Gamepad UI: button glyphs from
-- InputIconTextureSetUtility and the footer box art (UI.ATLAS.LEGEND_*).
---------------------------------------------------------------------------
-- [combat-safe] The glyph atlas of a binding key, or nil.
local function GetGlyphAtlas(bindingKey)
    if not (bindingKey and InputIconTextureSetUtility
            and InputIconTextureSetUtility.GetNormalActiveInputIconButtonTexture) then
        return nil
    end
    local succeeded, atlasName = pcall(InputIconTextureSetUtility.GetNormalActiveInputIconButtonTexture, bindingKey)
    if succeeded and type(atlasName) == "string" and atlasName ~= "" then return atlasName end
    return nil
end

-- [combat-safe] Show the glyph for a key on a texture. Returns false if there is no glyph.
local function SetGlyph(texture, bindingKey)
    local atlasName = GetGlyphAtlas(bindingKey)
    if atlasName and pcall(texture.SetAtlas, texture, atlasName) then
        texture:Show()
        return true
    end
    texture:Hide()
    return false
end

-- [combat-safe]
local function GetLegendEntry(entryIndex)
    local legendEntry = legendEntries[entryIndex]
    if legendEntry then return legendEntry end
    legendEntry = {}
    legendEntry.glyph = UI.legend:CreateTexture(nil, "OVERLAY")
    legendEntry.glyph:SetSize(LEGEND_GLYPH_SIZE, LEGEND_GLYPH_SIZE)
    legendEntry.text = UI.legend:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    legendEntries[entryIndex] = legendEntry
    return legendEntry
end

-- [combat-safe] legendItems: { { key = "PAD1", text = "Use" }, ... }, or nil to hide.
function ns.SetLegend(legendItems)
    if not UI.legend then return end
    if not legendItems or #legendItems == 0 or not ns.IsGamepadUIEnabled() then
        UI.legend:Hide()
        return
    end
    local nextX = LEGEND_PADDING
    for entryIndex, legendItem in ipairs(legendItems) do
        local legendEntry = GetLegendEntry(entryIndex)
        legendEntry.glyph:ClearAllPoints()
        legendEntry.glyph:SetPoint("LEFT", UI.legend, "LEFT", nextX, 0)
        local text = legendItem.text
        if SetGlyph(legendEntry.glyph, legendItem.key) then
            nextX = nextX + LEGEND_GLYPH_SIZE + LEGEND_GLYPH_TEXT_GAP
        else
            text = L.KEY_ACTION_FORMAT:format(ns.GetKeyDisplayName(legendItem.key), text)
        end
        legendEntry.text:ClearAllPoints()
        legendEntry.text:SetPoint("LEFT", UI.legend, "LEFT", nextX, 0)
        legendEntry.text:SetText(text)
        legendEntry.text:Show()
        nextX = nextX + legendEntry.text:GetStringWidth() + LEGEND_ENTRY_SPACING
    end
    for entryIndex = #legendItems + 1, #legendEntries do
        legendEntries[entryIndex].glyph:Hide()
        legendEntries[entryIndex].text:Hide()
    end
    UI.legend:SetWidth(nextX - LEGEND_ENTRY_SPACING + LEGEND_PADDING)
    UI.legend:Show()
end

-- [combat-safe] LB / RB glyphs at the top and bottom of the tab flyout
-- (Gamepad UI only). In the Gamepad UI they take the place of the flyout
-- arrow buttons: those are made invisible (alpha, allowed in combat), and a
-- plain arrow is drawn above LB when there are more tabs above, and below
-- RB when there are more tabs below. Runs after every tab layout
-- (UI.OnTabLayout), so it follows the scroll in combat too.
function ns.UpdateTabGlyphs()
    if not UI.glyphHolder then return end
    local isGamepad = ns.IsGamepadUIEnabled()
    local bindings = ns.GetActiveProfile().bindings
    local arrowButtonAlpha = 1
    if isGamepad then
        local hasPreviousTabGlyph = SetGlyph(UI.previousTabGlyph, bindings.previousTab)
        local hasNextTabGlyph = SetGlyph(UI.nextTabGlyph, bindings.nextTab)
        if hasPreviousTabGlyph and hasNextTabGlyph then arrowButtonAlpha = 0 end
    else
        UI.previousTabGlyph:Hide()
        UI.nextTabGlyph:Hide()
    end
    for _, arrowButton in ipairs({ UI.tabUpArrow, UI.tabDownArrow }) do
        if arrowButton and math.abs(arrowButton:GetAlpha() - arrowButtonAlpha) > ALPHA_EPSILON then
            arrowButton:SetAlpha(arrowButtonAlpha)
        end
    end
    local scroll, maxScroll = UI.GetTabScrollRange()
    UI.previousTabGlyph.arrow:SetShown(UI.previousTabGlyph:IsShown() and scroll > 0)
    UI.nextTabGlyph.arrow:SetShown(UI.nextTabGlyph:IsShown() and scroll < maxScroll)
end

---------------------------------------------------------------------------
-- Money (bottom right) and tracked currencies (bottom left)
---------------------------------------------------------------------------
-- [combat-safe] name, quantity, icon, currency ID of a tracked currency, or nil.
local function GetBackpackCurrency(currencyIndex)
    if C_CurrencyInfo and C_CurrencyInfo.GetBackpackCurrencyInfo then
        local currencyInfo = C_CurrencyInfo.GetBackpackCurrencyInfo(currencyIndex)
        if currencyInfo then
            return currencyInfo.name, currencyInfo.quantity, currencyInfo.iconFileID, currencyInfo.currencyTypesID
        end
        return nil
    end
    if GetBackpackCurrencyInfo then return GetBackpackCurrencyInfo(currencyIndex) end
    return nil
end

-- [combat-safe]
local function GetCurrencyButton(currencyIndex)
    local currencyButton = currencyButtons[currencyIndex]
    if currencyButton then return currencyButton end
    currencyButton = CreateFrame("Button", nil, UI.frame)
    currencyButton:SetHeight(CURRENCY_BUTTON_HEIGHT)
    currencyButton.text = currencyButton:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    currencyButton.text:SetPoint("LEFT")
    currencyButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if self.currencyID and GameTooltip.SetCurrencyByID then
            GameTooltip:SetCurrencyByID(self.currencyID)
        elseif GameTooltip.SetBackpackToken then
            GameTooltip:SetBackpackToken(self.currencyIndex)
        end
        GameTooltip:Show()
    end)
    currencyButton:SetScript("OnLeave", UI.HideTooltipIfOwner)
    currencyButtons[currencyIndex] = currencyButton
    return currencyButton
end

-- [combat-safe] Texture markup for an icon in a line of text.
local function GetIconMarkup(icon, size)
    return ("|T%s:%d:%d:0:0|t"):format(icon, size, size)
end

-- [combat-safe]
function ns.UpdateMoney()
    if not UI.moneyText then return end
    local money = GetMoney() or 0
    if GetMoneyString then
        UI.moneyText:SetText(GetMoneyString(money, true))
    elseif GetCoinTextureString then
        UI.moneyText:SetText(GetCoinTextureString(money))
    end
    local previousButton = nil
    local shownCount = 0
    for currencyIndex = 1, MAX_TRACKED_CURRENCIES do
        local name, quantity, icon, currencyID = GetBackpackCurrency(currencyIndex)
        if not name then break end
        shownCount = currencyIndex
        local currencyButton = GetCurrencyButton(currencyIndex)
        currencyButton.currencyIndex, currencyButton.currencyID = currencyIndex, currencyID
        local quantityText = BreakUpLargeNumbers and BreakUpLargeNumbers(quantity or 0) or tostring(quantity or 0)
        local iconMarkup = GetIconMarkup(icon or QUESTION_MARK_ICON_FILE_ID, CURRENCY_ICON_SIZE)
        currencyButton.text:SetText(L.CURRENCY_AMOUNT_FORMAT:format(quantityText, iconMarkup))
        currencyButton:SetWidth(currencyButton.text:GetStringWidth() + CURRENCY_WIDTH_SLACK)
        currencyButton:ClearAllPoints()
        if previousButton then
            currencyButton:SetPoint("LEFT", previousButton, "RIGHT", CURRENCY_SPACING, 0)
        else
            currencyButton:SetPoint("BOTTOMLEFT", UI.frame, "BOTTOMLEFT", CURRENCY_OFFSET_X, CURRENCY_OFFSET_Y)
        end
        currencyButton:Show()
        previousButton = currencyButton
    end
    for currencyIndex = shownCount + 1, #currencyButtons do currencyButtons[currencyIndex]:Hide() end
end

---------------------------------------------------------------------------
-- Special bags (banner, left): free slots in bags that only hold some item
-- types (mining, herb, enchanting, soul bags, quivers, ammo pouches). Their
-- free slots count in "Used slots", but most items cannot go there, so each
-- such bag shows its icon and its own used / total slots.
-- Hover: the bag's tooltip (what it holds) and its free slots.
---------------------------------------------------------------------------
local specialBagButtons = {}

-- [combat-safe]
local function GetSpecialBagButton(buttonIndex)
    local specialBagButton = specialBagButtons[buttonIndex]
    if specialBagButton then return specialBagButton end
    specialBagButton = CreateFrame("Button", nil, UI.frame)
    specialBagButton:SetHeight(SPECIAL_BAG_ICON_SIZE)
    specialBagButton.icon = specialBagButton:CreateTexture(nil, "ARTWORK")
    specialBagButton.icon:SetSize(SPECIAL_BAG_ICON_SIZE, SPECIAL_BAG_ICON_SIZE)
    specialBagButton.icon:SetPoint("LEFT")
    specialBagButton.text = specialBagButton:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    specialBagButton.text:SetPoint("LEFT", specialBagButton.icon, "RIGHT", SPECIAL_BAG_TEXT_GAP, 0)
    specialBagButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        local inventorySlotID = C_Container.ContainerIDToInventoryID and C_Container.ContainerIDToInventoryID(self.bagID)
        if inventorySlotID then GameTooltip:SetInventoryItem("player", inventorySlotID) end
        GameTooltip:AddLine(L.FREE_SLOTS_FORMAT:format(self.freeSlotCount or 0), UI.UnpackColor(UI.COLOR_WHITE))
        GameTooltip:Show()
    end)
    specialBagButton:SetScript("OnLeave", UI.HideTooltipIfOwner)
    specialBagButtons[buttonIndex] = specialBagButton
    return specialBagButton
end

-- [combat-safe] Called after every bag scan (and live in combat).
function ns.UpdateSpecialBags()
    if not UI.frame then return end
    local shownCount, previousButton = 0, nil
    for _, bagID in ipairs(ns.GetBagIDs()) do
        if ns.IsSpecialBag(bagID) then
            shownCount = shownCount + 1
            local specialBagButton = GetSpecialBagButton(shownCount)
            local freeSlotCount = C_Container.GetContainerNumFreeSlots(bagID) or 0
            local totalSlotCount = C_Container.GetContainerNumSlots(bagID) or 0
            specialBagButton.bagID, specialBagButton.freeSlotCount = bagID, freeSlotCount
            specialBagButton.icon:SetTexture(ns.GetBagIcon(bagID))
            -- Used / total slots, like "Used slots".
            specialBagButton.text:SetText(L.USED_OF_TOTAL_FORMAT:format(totalSlotCount - freeSlotCount, totalSlotCount))
            specialBagButton:SetWidth(SPECIAL_BAG_ICON_SIZE + SPECIAL_BAG_TEXT_GAP
                + specialBagButton.text:GetStringWidth() + SPECIAL_BAG_WIDTH_SLACK)
            specialBagButton:ClearAllPoints()
            if previousButton then
                specialBagButton:SetPoint("LEFT", previousButton, "RIGHT", SPECIAL_BAG_SPACING, 0)
            else
                -- Left side of the banner, right of the portrait, level with
                -- "Used slots" and the search box.
                specialBagButton:SetPoint("LEFT", UI.banner, "LEFT", SPECIAL_BAG_LEFT_OFFSET, UI.BANNER_ITEM_OFFSET_Y)
            end
            specialBagButton:Show()
            previousButton = specialBagButton
        end
    end
    for buttonIndex = shownCount + 1, #specialBagButtons do specialBagButtons[buttonIndex]:Hide() end
end

---------------------------------------------------------------------------
-- Create
---------------------------------------------------------------------------
-- [login] An LB (direction -1, at the top, arrow above it) or RB glyph
-- (direction 1, at the bottom, arrow below it) at an end of the tab flyout.
local function CreateFlyoutGlyph(direction)
    local isTop = direction < 0
    local glyph = UI.glyphHolder:CreateTexture(nil, "OVERLAY")
    glyph:SetSize(FLYOUT_GLYPH_SIZE, FLYOUT_GLYPH_SIZE)
    if isTop then
        glyph:SetPoint("BOTTOM", UI.tabStrip, "TOP", UI.TAB_CENTER_OFFSET_X, -FLYOUT_GLYPH_OVERLAP)
    else
        glyph:SetPoint("TOP", UI.tabStrip, "BOTTOM", UI.TAB_CENTER_OFFSET_X, FLYOUT_GLYPH_OVERLAP)
    end
    glyph:Hide()
    -- Arrow: shown when there are more tabs past this end of the flyout.
    glyph.arrow = UI.glyphHolder:CreateTexture(nil, "OVERLAY")
    glyph.arrow:SetSize(FLYOUT_GLYPH_ARROW_SIZE, FLYOUT_GLYPH_ARROW_SIZE)
    if isTop then
        glyph.arrow:SetTexture(UI.TEXTURE.ARROW_UP)
        glyph.arrow:SetPoint("BOTTOM", glyph, "TOP", 0, -FLYOUT_GLYPH_ARROW_OVERLAP_TOP)
    else
        glyph.arrow:SetTexture(UI.TEXTURE.ARROW_DOWN)
        glyph.arrow:SetPoint("TOP", glyph, "BOTTOM", 0, FLYOUT_GLYPH_ARROW_OFFSET_BOTTOM)
    end
    glyph.arrow:Hide()
    return glyph
end

-- [login]
function UI.CreateFooter(window)
    -- Tracked currencies: bottom left (placed in ns.UpdateMoney).
    -- Money: bottom right, as in the default bags.
    UI.moneyText = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    UI.moneyText:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", MONEY_OFFSET_X, MONEY_OFFSET_Y)
    UI.moneyText:SetJustifyH("RIGHT")

    -- Controller button legend: a footer box under the window (Gamepad UI).
    UI.legend = CreateFrame("Frame", nil, window)
    UI.legend:SetHeight(LEGEND_HEIGHT)
    UI.legend:SetPoint("TOPLEFT", window, "BOTTOMLEFT", LEGEND_OFFSET_X, LEGEND_OFFSET_Y)
    local legendBackground = UI.legend:CreateTexture(nil, "BACKGROUND")
    legendBackground:SetAllPoints()
    if not pcall(legendBackground.SetAtlas, legendBackground, UI.ATLAS.LEGEND_BACKGROUND) then
        legendBackground:SetColorTexture(UI.UnpackColor(UI.COLOR_BLACK, LEGEND_FALLBACK_BACKGROUND_ALPHA))
    end
    local legendBorder = UI.legend:CreateTexture(nil, "BORDER")
    legendBorder:SetAllPoints()
    pcall(legendBorder.SetAtlas, legendBorder, UI.ATLAS.LEGEND_BORDER)
    UI.legend:Hide()

    -- LB / RB glyphs at the top and bottom of the tab flyout (Gamepad UI),
    -- in the place of the flyout arrows.
    UI.glyphHolder = CreateFrame("Frame", nil, window)
    UI.glyphHolder:SetAllPoints(window)
    UI.previousTabGlyph = CreateFlyoutGlyph(-1)
    UI.nextTabGlyph = CreateFlyoutGlyph(1)
end
