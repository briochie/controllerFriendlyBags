-- briochieControllerFriendlyBags: item tooltips (placement, comparison tooltips)
local _, ns = ...
local UI = ns.UI
local state = ns.state
local ATTRIBUTE = UI.ATTRIBUTE
local rows = UI.rows

-- Gaps between a row and its tooltip: right of the window (past the scroll
-- bar), or left of / right of the icon.
local TOOLTIP_GAP_RIGHT_OF_WINDOW = 34
local TOOLTIP_GAP_BESIDE_ICON = 6
-- Controller tooltip when no row shows the selected item: left of the window.
local FALLBACK_TOOLTIP_OFFSET_X, FALLBACK_TOOLTIP_OFFSET_Y = -4, -60
local SIDE = { RIGHT = "right", LEFT = "left", INSIDE = "inside" }
local COMPARISON_TOOLTIPS = { ShoppingTooltip1, ShoppingTooltip2 }

-- [combat-safe] Place the item tooltip next to a row, on the side of the
-- window that faces the middle of the screen: left of the icon when the
-- window is on the right half of the screen, right of the window when it
-- is on the left.
local function PlaceItemTooltip(row)
    GameTooltip:ClearAllPoints()
    local windowCenterX = UI.frame:GetCenter()
    if windowCenterX and windowCenterX > UIParent:GetWidth() / 2 then
        GameTooltip:SetPoint("TOPRIGHT", row.icon, "TOPLEFT", -TOOLTIP_GAP_BESIDE_ICON, 0)
    else
        GameTooltip:SetPoint("TOPLEFT", row, "TOPRIGHT", TOOLTIP_GAP_RIGHT_OF_WINDOW, 0)
    end
end

-- Item tooltip and comparison tooltips (the equipped items) are placed
-- together as one group: [item][equipped 1][equipped 2], always touching,
-- so the comparison is always next to the item tooltip. Blizzard measures
-- from the row (the full width of the window), so on its own it can put the
-- comparison on top of the window. We place the whole group ourselves:
--   1. The side that faces the middle of the screen (right of the window
--      when it is on the left half, left of the icon when it is on the
--      right half), if the whole group fits there.
--   2. The other side, if the whole group fits there.
--   3. Over the window: item tooltip to the right of the icon, comparison
--      to its right. If that goes off the screen, the group slides left
--      until it fits (it never goes past the left edge).
-- Positions are worked out in screen pixels, so UI scale does not matter.
local tooltipOwnerRow, isLayingOutTooltips

-- [combat-safe]
local function GetShownComparisonTooltips()
    local shownTooltips = {}
    for _, tooltip in ipairs(COMPARISON_TOOLTIPS) do
        if tooltip and tooltip:IsShown() then shownTooltips[#shownTooltips + 1] = tooltip end
    end
    return shownTooltips
end

-- [combat-safe] Which side the tooltip group goes on (SIDE), from the
-- screen positions of the three candidate edges and the group width.
local function ChooseTooltipSide(groupLeftIfRight, groupRightIfLeft, groupWidth, screenWidth, windowIsOnLeftHalf)
    local fitsRight = groupLeftIfRight + groupWidth <= screenWidth
    local fitsLeft = groupRightIfLeft - groupWidth >= 0
    local preferredSide = windowIsOnLeftHalf and SIDE.RIGHT or SIDE.LEFT
    if (preferredSide == SIDE.RIGHT and fitsRight) or (preferredSide == SIDE.LEFT and not fitsLeft and fitsRight) then
        return SIDE.RIGHT
    elseif fitsLeft then
        return SIDE.LEFT
    end
    return SIDE.INSIDE
end

-- [combat-safe]
local function LayoutTooltipGroup(row)
    if isLayingOutTooltips or not (row and UI.frame and UI.frame:IsShown() and GameTooltip:IsShown()) then return end
    local tooltipOwner = GameTooltip:GetOwner()
    if tooltipOwner ~= row and tooltipOwner ~= UI.frame then return end
    local icon = row.icon
    local rowScale, tooltipScale = row:GetEffectiveScale(), GameTooltip:GetEffectiveScale()
    local rowRight, iconLeft, iconRight = row:GetRight(), icon:GetLeft(), icon:GetRight()
    local windowCenterX = UI.frame:GetCenter()
    if not (rowRight and iconLeft and iconRight and windowCenterX) then return end

    local comparisonTooltips = GetShownComparisonTooltips()
    local groupWidth = GameTooltip:GetWidth() * tooltipScale
    for _, tooltip in ipairs(comparisonTooltips) do
        groupWidth = groupWidth + tooltip:GetWidth() * tooltip:GetEffectiveScale()
    end

    local screenWidth = UIParent:GetWidth() * UIParent:GetEffectiveScale()
    local groupLeftIfRight = rowRight * rowScale + TOOLTIP_GAP_RIGHT_OF_WINDOW * tooltipScale
    local groupRightIfLeft = iconLeft * rowScale - TOOLTIP_GAP_BESIDE_ICON * tooltipScale
    local groupLeftIfInside = iconRight * rowScale + TOOLTIP_GAP_BESIDE_ICON * tooltipScale
    local windowIsOnLeftHalf = windowCenterX * UI.frame:GetEffectiveScale() < screenWidth / 2
    local side = ChooseTooltipSide(groupLeftIfRight, groupRightIfLeft, groupWidth, screenWidth, windowIsOnLeftHalf)

    isLayingOutTooltips = true
    GameTooltip:ClearAllPoints()
    if side == SIDE.RIGHT then
        GameTooltip:SetPoint("TOPLEFT", row, "TOPRIGHT", TOOLTIP_GAP_RIGHT_OF_WINDOW, 0)
    elseif side == SIDE.LEFT then
        GameTooltip:SetPoint("TOPRIGHT", icon, "TOPLEFT", -TOOLTIP_GAP_BESIDE_ICON, 0)
    else
        local slideX = 0
        if groupLeftIfInside + groupWidth > screenWidth then
            slideX = math.max(screenWidth - (groupLeftIfInside + groupWidth), -groupLeftIfInside)
        end
        GameTooltip:SetPoint("TOPLEFT", icon, "TOPRIGHT", TOOLTIP_GAP_BESIDE_ICON + slideX / tooltipScale, 0)
    end
    -- The comparison tooltips go on the outer side of the item tooltip.
    local previousTooltip = GameTooltip
    for _, tooltip in ipairs(comparisonTooltips) do
        tooltip:ClearAllPoints()
        if side == SIDE.LEFT then
            tooltip:SetPoint("TOPRIGHT", previousTooltip, "TOPLEFT", 0, 0)
        else
            tooltip:SetPoint("TOPLEFT", previousTooltip, "TOPRIGHT", 0, 0)
        end
        previousTooltip = tooltip
    end
    isLayingOutTooltips = false
end

-- [combat-safe] Hide the comparison tooltips (equipped items) before the
-- item tooltip shows another item. When the controller moves from one row
-- to the next, the item tooltip never hides in between, so the game does
-- not clear the comparison tooltips by itself, and they would stay up for
-- an item that has nothing to compare (for example after changing tabs).
local function HideComparisonTooltips()
    if TooltipComparisonManager and TooltipComparisonManager.Clear then
        pcall(TooltipComparisonManager.Clear, TooltipComparisonManager, GameTooltip)
    end
    for _, tooltip in ipairs(COMPARISON_TOOLTIPS) do
        if tooltip and tooltip:IsShown() then tooltip:Hide() end
    end
end

-- [combat-safe] What a row's tooltip shows: its slot and the item link.
local function GetRowTooltipContentKey(row, bagID, slot)
    local link = bagID and C_Container.GetContainerItemLink(bagID, slot) or ""
    return (row:GetAttribute(ATTRIBUTE.ITEM) or "") .. ":" .. link
end

-- [combat-safe] True if comparison tooltips should show with the item tooltip.
local function ShouldCompare()
    return GameTooltip_ShowCompareItem and (IsModifiedClick("COMPAREITEMS") or GetCVarBool("alwaysCompareItems"))
end

-- [combat-safe]
local function ShowRowTooltip(row)
    local bagID, slot = UI.GetRowBagSlot(row)
    if not bagID then return end
    -- Empty slot ("Empty" row): no tooltip. Read from the slot, so it is
    -- right in combat too.
    if not C_Container.GetContainerItemInfo(bagID, slot) then
        UI.HideTooltipIfOwner(row)
        HideComparisonTooltips()
        return
    end
    GameTooltip:SetOwner(row, "ANCHOR_NONE")
    PlaceItemTooltip(row)
    tooltipOwnerRow = row
    row.tooltipContentKey = GetRowTooltipContentKey(row, bagID, slot)
    HideComparisonTooltips()
    GameTooltip:SetBagItem(bagID, slot)
    if ShouldCompare() then pcall(GameTooltip_ShowCompareItem, GameTooltip) end
    GameTooltip:Show()
    LayoutTooltipGroup(row)
end

---------------------------------------------------------------------------
-- Tooltip for controller selection
---------------------------------------------------------------------------
-- [combat-safe]
function ns.ShowGamepadTooltip()
    local selectedEntry = ns.GetSelectedItemEntry()
    if not (selectedEntry and UI.frame and UI.frame:IsShown()) or ns.PopupActive() then
        UI.HideTooltipIfOwner(UI.frame)
        return
    end
    GameTooltip:SetOwner(UI.frame, "ANCHOR_NONE")
    -- Next to the selected row (same sides as the mouse tooltip).
    local selectedRow
    for _, candidateRow in ipairs(rows) do
        if candidateRow:IsShown() and candidateRow:GetAttribute(ATTRIBUTE.LIST_INDEX) == state.selectedIndex then
            selectedRow = candidateRow
            break
        end
    end
    if selectedRow then
        PlaceItemTooltip(selectedRow)
    else
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint("TOPRIGHT", UI.frame, "TOPLEFT", FALLBACK_TOOLTIP_OFFSET_X, FALLBACK_TOOLTIP_OFFSET_Y)
    end
    tooltipOwnerRow = selectedRow
    HideComparisonTooltips()
    GameTooltip:SetBagItem(selectedEntry.bag, selectedEntry.slot)
    if ns.isGamepadCompareOn and GameTooltip_ShowCompareItem then
        pcall(GameTooltip_ShowCompareItem, GameTooltip)
    end
    GameTooltip:Show()
    LayoutTooltipGroup(selectedRow)
end

-- [login]
function UI.InstallTooltipHooks()
    -- Blizzard places the comparison tooltips again whenever they change
    -- (Shift pressed, item cycled, data loaded). Each time, if the tooltip
    -- belongs to one of our rows, place the group again. Also when the item
    -- tooltip changes size (item data loads after the first show).
    local function LayoutForOwnerRow()
        if tooltipOwnerRow then LayoutTooltipGroup(tooltipOwnerRow) end
    end
    if TooltipComparisonManager and TooltipComparisonManager.AnchorShoppingTooltips then
        hooksecurefunc(TooltipComparisonManager, "AnchorShoppingTooltips", function(comparisonManager)
            if comparisonManager.tooltip == GameTooltip then LayoutForOwnerRow() end
        end)
    elseif GameTooltip_ShowCompareItem then
        hooksecurefunc("GameTooltip_ShowCompareItem", function(tooltip)
            if tooltip == GameTooltip then LayoutForOwnerRow() end
        end)
    end
    GameTooltip:HookScript("OnSizeChanged", LayoutForOwnerRow)
    for _, tooltip in ipairs(COMPARISON_TOOLTIPS) do
        if tooltip then tooltip:HookScript("OnSizeChanged", LayoutForOwnerRow) end
    end
end

-- [combat-safe] After the rows update: if a row's tooltip is up but the row
-- now shows something else (the item was sold, used up or moved, or the
-- list changed under the mouse), show the tooltip for what the row shows
-- now, or hide it if the row is hidden, a subheading or an empty slot.
function UI.SyncRowTooltip()
    local row = tooltipOwnerRow
    if not row or GameTooltip:GetOwner() ~= row then return end
    local bagID, slot = UI.GetRowBagSlot(row)
    if GetRowTooltipContentKey(row, bagID, slot) == row.tooltipContentKey then return end
    local listIndex = row:GetAttribute(ATTRIBUTE.LIST_INDEX)
    local isItemRow = bagID and not (listIndex and UI.IsSubheading(listIndex))
    if row:IsVisible() and row:IsMouseOver() and not UI.IsRowHidden(row) and isItemRow then
        ShowRowTooltip(row)       -- hides it itself for an empty slot
    else
        GameTooltip:Hide()
        HideComparisonTooltips()
        tooltipOwnerRow = nil
    end
end

-- Shared with the other UI files.
UI.ShowRowTooltip = ShowRowTooltip
