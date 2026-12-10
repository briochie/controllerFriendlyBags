-- briochieControllerFriendlyBags: item rows (secure buttons, look, clicks, cursor)
local _, ns = ...
local L = ns.L
local UI = ns.UI
local state = ns.state
local ATTRIBUTE, SECURE_ACTION, MOUSE_BUTTON = UI.ATTRIBUTE, UI.SECURE_ACTION, UI.MOUSE_BUTTON
local rows = UI.rows

---------------------------------------------------------------------------
-- Layout and look
---------------------------------------------------------------------------
local ICON_GAP = 4                        -- between the icon and the name box
local NAME_LEFT_PADDING = 10
local QUEST_ICON_SIZE = 16
local QUEST_ICON_OUTSET = 4               -- the quest mark sticks out of the icon corner
local COOLDOWN_FRAME_LEVEL_OFFSET = 2
local NAME_BOX_BACKDROP = {
    bgFile = UI.TEXTURE.TOOLTIP_BACKGROUND,
    edgeFile = UI.TEXTURE.TOOLTIP_BORDER,
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}
local NAME_BOX_BACKGROUND_ALPHA = 0.9
local SELECTED_GLOW_ALPHA = 0.55
local HOVER_HIGHLIGHT_ALPHA = 0.25
local HOVER_HIGHLIGHT_SUBLEVEL = -1       -- under the selected glow
local NAME_BOX_GLOW_SUBLEVEL = 1          -- above the selected glow
local NEW_ICON_GLOW_SUBLEVEL = 3
local NEW_GLOW_ALPHA = 0.6
local NEW_PULSE_LOWEST_ALPHA = 0.35
local NEW_PULSE_SECONDS = 0.8
local NEW_LABEL_GAP = 6                   -- between the name and "New"
local BAG_ICON_SIZE = 22
local BAG_ICON_RIGHT_PADDING = 8
local BAG_ICON_ALPHA = 0.45
local ITEM_LEVEL_WIDTH = 52
-- Item level right edge: next to the box edge, or left of the bag icon.
local ITEM_LEVEL_RIGHT_PADDING = 10
local ITEM_LEVEL_RIGHT_PADDING_WITH_BAG_ICON = 36
-- Name width: room taken by the item level and the bag icon; never
-- narrower than MIN_NAME_WIDTH; FALLBACK_NAME_ROOM before the box has a width.
local NAME_BOX_HORIZONTAL_PADDING = 20
local ITEM_LEVEL_ROOM = 58
local BAG_ICON_ROOM = 30
local MIN_NAME_WIDTH = 40
local FALLBACK_NAME_ROOM = 400
local NAME_WIDTH_SLACK = 2
local LOCKED_NAME_BOX_ALPHA = 0.55        -- item being sold, equipped or moved
local EMPTY_SLOT_ALPHA = 0.5              -- "Empty" row icon and name box
local SUBHEADING_TEXT_LEFT = 4
local SUBHEADING_TEXT_BOTTOM = 8
local SUBHEADING_DIVIDER_HEIGHT = 8
local ALPHA_EPSILON = 0.01                -- alpha changes smaller than this are skipped

-- Seconds a right-clicked slot stays grayed before the game locks it, and
-- when to look again.
local RIGHT_CLICK_GRAY_SECONDS = 1.5
local RIGHT_CLICK_RECHECK_SECONDS = 1.6
local CURSOR_REFRESH_SECONDS = 0.15

local hoveredBagID   -- bag whose bag bar button the mouse is over (its items glow)

---------------------------------------------------------------------------
-- Item rows
---------------------------------------------------------------------------
-- [combat-safe]
local function SetRowSelected(row, isSelected)
    if isSelected then
        row.nameBox:SetBackdropBorderColor(UI.UnpackColor(UI.COLOR_GOLD))
        row.selectedGlow:Show()
    else
        row.nameBox:SetBackdropBorderColor(UI.UnpackColor(UI.COLOR_BORDER))
        row.selectedGlow:Hide()
    end
end

-- [combat-safe] The bag and slot a row shows, or nil.
local function GetRowBagSlot(row)
    return ns.ParseSecureSlot(row:GetAttribute(ATTRIBUTE.ITEM))
end

-- [combat-safe]
local function IsRowHidden(row)
    return row:GetAlpha() < UI.HIDDEN_ROW_ALPHA
end

-- Cursor for the right-click action, as in the Blizzard bags
-- (ContainerFrameItemButtonMixin:OnUpdate): the repair cursor in repair
-- mode, the inspect cursor with the dress-up modifier, the sell cursor at a
-- vendor, the read cursor for readable items (letters, notes). Nothing
-- changes while a spell waits for a target (its cursor stays).
local ShowSellCursor = (C_Container and C_Container.ShowContainerSellCursor) or ShowContainerSellCursor

-- [combat-safe]
local function IsMerchantOpen()
    return ns.openTransferWindows[ns.TRANSFER_TARGET.MERCHANT] or (MerchantFrame and MerchantFrame:IsShown()) or false
end

-- [combat-safe]
local function UpdateRowCursor(row)
    local bagID, slot = GetRowBagSlot(row)
    if not bagID or SpellIsTargeting() then return end
    local itemInfo = C_Container.GetContainerItemInfo(bagID, slot)
    if InRepairMode and InRepairMode() and ShowRepairCursor then
        ShowRepairCursor()
    elseif itemInfo and IsModifiedClick("DRESSUP") and ShowInspectCursor then
        ShowInspectCursor()
    elseif IsMerchantOpen() and ShowSellCursor then
        ShowSellCursor(bagID, slot)
    elseif itemInfo and itemInfo.isReadable and ShowInspectCursor then
        ShowInspectCursor()
    elseif ResetCursor then
        ResetCursor()
    end
end

-- Keep the cursor right while the mouse stays on a row (the game can
-- reset it, for example when the item gets locked or a window opens).
local hoveredRow
local cursorRefreshFrame = CreateFrame("Frame")
cursorRefreshFrame:Hide()
local secondsUntilCursorRefresh = 0
cursorRefreshFrame:SetScript("OnUpdate", function(self, elapsedSeconds)
    secondsUntilCursorRefresh = secondsUntilCursorRefresh - elapsedSeconds
    if secondsUntilCursorRefresh > 0 then return end
    secondsUntilCursorRefresh = CURSOR_REFRESH_SECONDS
    if hoveredRow and hoveredRow:IsVisible() and hoveredRow:IsMouseOver() then
        UpdateRowCursor(hoveredRow)
    else
        hoveredRow = nil
        self:Hide()
    end
end)

-- [combat-safe]
local function OnRowEnter(row)
    local listIndex = row:GetAttribute(ATTRIBUTE.LIST_INDEX)
    -- Subheadings and hidden buffer rows: no hover, tooltip or selection.
    if (listIndex and UI.IsSubheading(listIndex)) or IsRowHidden(row) then return end
    row.hoverHighlight:Show()
    UpdateRowCursor(row)
    hoveredRow = row
    secondsUntilCursorRefresh = CURSOR_REFRESH_SECONDS
    cursorRefreshFrame:Show()
    if listIndex then ns.SetSelection(listIndex, ns.INPUT_SOURCE.MOUSE) end
    UI.ShowRowTooltip(row)
end

-- [combat-safe]
local function OnRowLeave(row)
    row.hoverHighlight:Hide()
    if hoveredRow == row then hoveredRow = nil end
    if ResetCursor then ResetCursor() end
    UI.HideTooltipIfOwner(row)
end

-- [combat-safe] Shift-click: Blizzard's split frame, or the addon's own
-- split popup if that is missing.
local function OpenSplitForRow(row, bagID, slot)
    local itemInfo = C_Container.GetContainerItemInfo(bagID, slot)
    local stackCount = itemInfo and itemInfo.stackCount or 1
    if stackCount < 2 then return end
    -- StackSplitFrame calls this method name on its owner.
    row.SplitStack = function(_, splitAmount) C_Container.SplitContainerItem(bagID, slot, splitAmount) end
    if StackSplitFrame and StackSplitFrame.OpenStackSplitFrame then
        local succeeded = pcall(StackSplitFrame.OpenStackSplitFrame, StackSplitFrame, stackCount, row, "BOTTOMLEFT", "TOPLEFT")
        if succeeded then return end
    elseif OpenStackSplitFrame then
        local succeeded = pcall(OpenStackSplitFrame, stackCount, row, "BOTTOMLEFT", "TOPLEFT")
        if succeeded then return end
    end
    local entry = state.currentList[row:GetAttribute(ATTRIBUTE.LIST_INDEX) or 0]
    if entry then ns.OpenSplit(entry) end
end

-- Slots the player just right-clicked: gray them at once, before the game
-- locks the item (selling, equipping, moving to the bank).
local rightClickTimeBySlotKey = {}

-- [combat-safe]
local function WasRecentlyRightClicked(bagID, slot)
    local clickTime = rightClickTimeBySlotKey[ns.MakeSlotKey(bagID, slot)]
    return clickTime and GetTime() - clickTime < RIGHT_CLICK_GRAY_SECONDS
end

-- [combat-safe] Before the click. Right-click is a secure "use", which with
-- a vendor, bank, mail or trade window open sells, moves or uses the item as
-- the game decides (the same call as the Blizzard bags). Except equippable
-- items there: the secure action would equip them, so PostClick moves them
-- with addon code (see ns.TransferNeedsAddonCode).
local function OnRowPreClick(row, mouseButton, isDown)
    if mouseButton == MOUSE_BUTTON.LEFT then
        -- A spell or item waits for an item target (for example filling a
        -- Waylaid Crate: use the crate, then click the materials). Applying
        -- it is protected, so the left click must be a secure "use" of this
        -- slot (using an item while a target is pending applies the spell to
        -- it, as in the "/cast ... /use bag slot" macros). Out of combat only:
        -- the attribute cannot change in combat.
        -- Decide on the down click and keep it for the up click: the secure
        -- action runs on one of them (mouse clicks on the up click; key
        -- presses as "ActionButtonUseKeyDown" says), and after it the
        -- target is no longer pending.
        if isDown and not InCombatLockdown() then
            row.isApplyingPendingSpell = SpellIsTargeting() and true or false
            row:SetAttribute(SECURE_ACTION.TYPE_LEFT_CLICK, row.isApplyingPendingSpell and SECURE_ACTION.USE_ITEM or nil)
        end
        return
    end
    if mouseButton ~= MOUSE_BUTTON.RIGHT then return end
    local bagID, slot = GetRowBagSlot(row)
    -- Secure "use" unless a vendor, bank, mail or trade window is open and the
    -- item is equippable: then addon code moves it in PostClick (see
    -- ns.TransferNeedsAddonCode). The attribute cannot change in combat.
    if isDown and bagID and not InCombatLockdown() then
        local needsAddonCode = ns.TransferNeedsAddonCode(bagID, slot)
        row:SetAttribute(SECURE_ACTION.TYPE_RIGHT_CLICK, (not needsAddonCode) and SECURE_ACTION.USE_ITEM or nil)
    end
    if not isDown then
        if bagID then
            rightClickTimeBySlotKey[ns.MakeSlotKey(bagID, slot)] = GetTime()
            ns.UpdateRows()
            C_Timer.After(RIGHT_CLICK_RECHECK_SECONDS, function() if ns.IsShown() then ns.UpdateRows() end end)
        end
    end
end

-- [combat-safe] Left-click (right-click is the secure "use"): link, split or
-- pick up. The row gets both the down and the up click (see CreateRow), so
-- act on the up click only.
local function OnRowPostClick(row, mouseButton, isDown)
    if mouseButton == MOUSE_BUTTON.RIGHT then
        -- No secure action on this click (an equippable item at a vendor,
        -- bank, mail or trade window, see OnRowPreClick): move it, once, on
        -- the up click.
        if isDown or not ns.GetTransferTarget() or row:GetAttribute(SECURE_ACTION.TYPE_RIGHT_CLICK) then return end
        local bagID, slot = GetRowBagSlot(row)
        if bagID then C_Container.UseContainerItem(bagID, slot) end
        return
    end
    if mouseButton ~= MOUSE_BUTTON.LEFT or isDown then return end
    if row.isApplyingPendingSpell then
        -- The secure click applied the pending spell to this item.
        row.isApplyingPendingSpell = false
        return
    end
    -- Carrying an item: it goes into the first free slot (never swaps).
    if ns.IsCarryingItem() then
        ns.PutCursorItemInBagsOrShowError()
        return
    end
    local bagID, slot = GetRowBagSlot(row)
    if not bagID then return end
    local link = C_Container.GetContainerItemLink(bagID, slot)
    if link and HandleModifiedItemClick and HandleModifiedItemClick(link) then return end
    if IsModifiedClick("SPLITSTACK") then
        OpenSplitForRow(row, bagID, slot)
        return
    end
    C_Container.PickupContainerItem(bagID, slot)
end

-- [login]
local function CreateRow(rowIndex)
    local row = CreateFrame("Button", ns.FRAME_NAME.ROW_PREFIX .. rowIndex, UI.listArea, "SecureActionButtonTemplate")
    row:SetHeight(UI.ROW_HEIGHT)
    row:SetPoint("TOPLEFT", UI.listArea, "TOPLEFT", 0, -(rowIndex - 1) * (UI.ROW_HEIGHT + UI.ROW_SPACING))
    row:SetPoint("RIGHT", UI.listArea, "RIGHT", 0, 0)
    -- Register both down and up clicks: a mouse click runs the secure action
    -- on the up click, and key presses follow the "ActionButtonUseKeyDown"
    -- option. Registering both works in every case.
    row:RegisterForClicks("AnyDown", "AnyUp")
    row:RegisterForDrag(MOUSE_BUTTON.LEFT)
    row:SetAttribute(SECURE_ACTION.TYPE_RIGHT_CLICK, SECURE_ACTION.USE_ITEM)    -- right-click: use / equip

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(UI.ROW_HEIGHT, UI.ROW_HEIGHT)
    row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)

    row.iconBorder = row:CreateTexture(nil, "OVERLAY")
    row.iconBorder:SetTexture(UI.TEXTURE.ICON_BORDER)
    row.iconBorder:SetAllPoints(row.icon)

    row.countText = row:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    row.countText:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", -UI.COUNT_TEXT_INSET, UI.COUNT_TEXT_INSET)

    -- Cooldown swipe on the icon (potions, trinkets and other use items).
    row.cooldown = CreateFrame("Cooldown", nil, row, "CooldownFrameTemplate")
    row.cooldown:SetAllPoints(row.icon)
    row.cooldown:SetFrameLevel(row:GetFrameLevel() + COOLDOWN_FRAME_LEVEL_OFFSET)

    row.questIcon = row:CreateTexture(nil, "OVERLAY", nil, 2)
    row.questIcon:SetTexture(UI.TEXTURE.QUEST_ICON)
    row.questIcon:SetSize(QUEST_ICON_SIZE, QUEST_ICON_SIZE)
    row.questIcon:SetPoint("TOPLEFT", row.icon, "TOPLEFT", -QUEST_ICON_OUTSET, QUEST_ICON_OUTSET)

    -- The box right of the icon with the name, item level and bag icon.
    row.nameBox = CreateFrame("Frame", nil, row, "BackdropTemplate")
    row.nameBox:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", ICON_GAP, 0)
    row.nameBox:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    row.nameBox:SetBackdrop(NAME_BOX_BACKDROP)
    row.nameBox:SetBackdropColor(UI.UnpackColor(UI.COLOR_ROW_BACKGROUND, NAME_BOX_BACKGROUND_ALPHA))

    local function InsetInNameBox(texture)
        texture:SetPoint("TOPLEFT", UI.HIGHLIGHT_INSET, -UI.HIGHLIGHT_INSET)
        texture:SetPoint("BOTTOMRIGHT", -UI.HIGHLIGHT_INSET, UI.HIGHLIGHT_INSET)
    end
    row.selectedGlow = UI.CreateHighlight(row.nameBox, "ARTWORK", 0, UI.COLOR_GOLD, SELECTED_GLOW_ALPHA)
    InsetInNameBox(row.selectedGlow)

    row.hoverHighlight = UI.CreateHighlight(row.nameBox, "ARTWORK", HOVER_HIGHLIGHT_SUBLEVEL, UI.COLOR_WHITE,
        HOVER_HIGHLIGHT_ALPHA)
    InsetInNameBox(row.hoverHighlight)
    row.hoverHighlight:Hide()

    -- Gray icon of the bag that holds the item (setting, on by default).
    row.bagIcon = row.nameBox:CreateTexture(nil, "OVERLAY")
    row.bagIcon:SetSize(BAG_ICON_SIZE, BAG_ICON_SIZE)
    row.bagIcon:SetPoint("RIGHT", row.nameBox, "RIGHT", -BAG_ICON_RIGHT_PADDING, 0)
    row.bagIcon:SetDesaturated(true)
    row.bagIcon:SetAlpha(BAG_ICON_ALPHA)

    row.itemLevelText = row.nameBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.itemLevelText:SetPoint("RIGHT", row.nameBox, "RIGHT", -ITEM_LEVEL_RIGHT_PADDING, 0)
    row.itemLevelText:SetWidth(ITEM_LEVEL_WIDTH)
    row.itemLevelText:SetJustifyH("RIGHT")

    row.nameText = row.nameBox:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.nameText:SetPoint("LEFT", row.nameBox, "LEFT", NAME_LEFT_PADDING, 0)
    row.nameText:SetJustifyH("LEFT")
    row.nameText:SetWordWrap(false)

    -- "New" label right after the item name.
    row.newLabel = row.nameBox:CreateFontString(nil, "OVERLAY", "GameFontGreenSmall")
    row.newLabel:SetPoint("LEFT", row.nameText, "RIGHT", NEW_LABEL_GAP, 0)
    row.newLabel:SetText(L.NEW)

    -- New item glow on the icon (like a new spell in the spellbook).
    row.newIconGlow = row:CreateTexture(nil, "OVERLAY", nil, NEW_ICON_GLOW_SUBLEVEL)
    row.newIconGlow:SetTexture(UI.TEXTURE.NEW_ITEM_GLOW)
    row.newIconGlow:SetBlendMode("ADD")
    row.newIconGlow:SetVertexColor(UI.UnpackColor(UI.COLOR_GLOW))
    row.newIconGlow:SetPoint("TOPLEFT", row.icon, "TOPLEFT", -UI.HIGHLIGHT_INSET, UI.HIGHLIGHT_INSET)
    row.newIconGlow:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", UI.HIGHLIGHT_INSET, -UI.HIGHLIGHT_INSET)
    row.newIconGlow:Hide()
    -- The same glow on the name box.
    row.newNameBoxGlow = UI.CreateHighlight(row.nameBox, "ARTWORK", NAME_BOX_GLOW_SUBLEVEL, UI.COLOR_GLOW, NEW_GLOW_ALPHA)
    InsetInNameBox(row.newNameBoxGlow)
    row.newNameBoxGlow:Hide()

    row.newIconPulse = UI.CreatePulse(row.newIconGlow, NEW_PULSE_LOWEST_ALPHA, NEW_PULSE_SECONDS)
    row.newNameBoxPulse = UI.CreatePulse(row.newNameBoxGlow, NEW_PULSE_LOWEST_ALPHA, NEW_PULSE_SECONDS)

    -- "Empty" label for empty slots, in place of the name.
    row.emptyLabel = row.nameBox:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    row.emptyLabel:SetPoint("LEFT", row.nameBox, "LEFT", NAME_LEFT_PADDING, 0)
    row.emptyLabel:SetText(L.EMPTY_SLOT)
    row.emptyLabel:Hide()

    -- Subheading look (used when this row shows a subheading): gold text at
    -- the bottom of the row with a divider line under it, like the tab header.
    row.subheadingText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.subheadingText:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", SUBHEADING_TEXT_LEFT, SUBHEADING_TEXT_BOTTOM)
    row.subheadingText:SetJustifyH("LEFT")
    row.subheadingText:Hide()
    row.subheadingDivider = row:CreateTexture(nil, "ARTWORK")
    row.subheadingDivider:SetTexture(UI.TEXTURE.SUBHEADING_DIVIDER)
    row.subheadingDivider:SetHeight(SUBHEADING_DIVIDER_HEIGHT)
    row.subheadingDivider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.subheadingDivider:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    row.subheadingDivider:Hide()

    row:SetScript("OnEnter", OnRowEnter)
    row:SetScript("OnLeave", OnRowLeave)
    row:SetScript("PreClick", OnRowPreClick)
    row:SetScript("PostClick", OnRowPostClick)
    row:SetScript("OnDragStart", function(self)
        local bagID, slot = GetRowBagSlot(self)
        if bagID then C_Container.PickupContainerItem(bagID, slot) end
    end)
    row:SetScript("OnReceiveDrag", function()
        -- A dragged item goes into the first free slot (never swaps).
        if ns.IsCarryingItem() then ns.PutCursorItemInBagsOrShowError() end
    end)
    row:Hide()

    UI.controller:SetFrameRef(UI.FRAME_REF.ROW_PREFIX .. rowIndex, row)
    rows[rowIndex] = row
    return row
end

-- [combat-safe] Show or stop the new-item glow (icon and name box).
local function SetRowGlowing(row, isGlowing)
    UI.SetPulsing(row.newIconGlow, row.newIconPulse, isGlowing)
    UI.SetPulsing(row.newNameBoxGlow, row.newNameBoxPulse, isGlowing)
end

-- [combat-safe] True if this entry's bag is the one hovered on the bag bar.
local function IsInHoveredBag(entry)
    return hoveredBagID ~= nil and entry.bag == hoveredBagID and ns.GetActiveProfile().highlightBagOnHover
        and true or false
end

-- [combat-safe] Show a row as a subheading, or back as an item row.
local function SetRowSubheadingLook(row, isSubheading)
    if (row.isSubheading or false) == isSubheading then return end
    row.isSubheading = isSubheading
    row.subheadingText:SetShown(isSubheading)
    row.subheadingDivider:SetShown(isSubheading)
    row.icon:SetShown(not isSubheading)
    row.nameBox:SetShown(not isSubheading)
    row.cooldown:SetShown(not isSubheading)
    if isSubheading then
        row.iconBorder:Hide()
        row.questIcon:Hide()
        row.countText:SetText("")
        SetRowGlowing(row, false)
        row.cooldown:Clear()
    end
end

-- [combat-safe] Show a row as an empty slot (faint "Empty" row). The icon is
-- the icon of the bag the slot is in, grayed out.
local function SetRowEmptyLook(row, entry)
    row.icon:SetTexture(ns.GetBagIcon(entry.bag))
    row.icon:SetDesaturated(true)
    row.icon:SetAlpha(EMPTY_SLOT_ALPHA)
    row.iconBorder:Hide()
    row.questIcon:Hide()
    row.countText:SetText("")
    row.itemLevelText:SetText("")
    row.nameText:SetText("")
    row.newLabel:Hide()
    row.emptyLabel:Show()
    row.nameBox:SetAlpha(EMPTY_SLOT_ALPHA)
    row.cooldown:Clear()
    row.bagIcon:Hide()        -- the row icon already shows the bag
    SetRowGlowing(row, IsInHoveredBag(entry))
end

-- [combat-safe] Combat buffer rows are hidden with alpha (allowed in combat;
-- showing and hiding the secure rows is not). A hidden buffer row is always
-- an empty slot, so clicking it does nothing.
local function SetRowAlpha(row, alpha)
    if math.abs(row:GetAlpha() - alpha) > ALPHA_EPSILON then pcall(row.SetAlpha, row, alpha) end
end

-- [combat-safe] True if any combat buffer slot of the current list has an item.
local function IsAnyCombatBufferSlotFilled()
    for _, entry in ipairs(state.currentList) do
        if entry.isCombatBuffer and not entry.isEmpty then return true end
    end
    return false
end

-- [combat-safe] Width of the name text: as wide as the name, but leaving room
-- for the "New" label, the item level and the bag icon.
local function FitNameWidth(row, hasItemLevel, showBagIcon, isNew)
    row.nameText:SetWidth(0)
    local fullNameWidth = row.nameText.GetUnboundedStringWidth and row.nameText:GetUnboundedStringWidth()
        or row.nameText:GetStringWidth()
    local availableNameWidth = (row.nameBox:GetWidth() or 0) - NAME_BOX_HORIZONTAL_PADDING
    if availableNameWidth <= 0 then availableNameWidth = FALLBACK_NAME_ROOM end
    if hasItemLevel then availableNameWidth = availableNameWidth - ITEM_LEVEL_ROOM end
    if showBagIcon then availableNameWidth = availableNameWidth - BAG_ICON_ROOM end
    if isNew then availableNameWidth = availableNameWidth - (row.newLabel:GetStringWidth() + NEW_LABEL_GAP) end
    row.nameText:SetWidth(math.max(MIN_NAME_WIDTH, math.min(fullNameWidth + NAME_WIDTH_SLACK, availableNameWidth)))
end

-- [combat-safe] Cooldown swipe from the slot.
local function UpdateRowCooldown(row, entry, slotStillHoldsItem)
    local cooldownStart, cooldownDuration, cooldownEnabled = 0, 0, 0
    if slotStillHoldsItem and C_Container.GetContainerItemCooldown then
        cooldownStart, cooldownDuration, cooldownEnabled = C_Container.GetContainerItemCooldown(entry.bag, entry.slot)
    end
    if CooldownFrame_Set then
        CooldownFrame_Set(row.cooldown, cooldownStart or 0, cooldownDuration or 0, cooldownEnabled)
    elseif (cooldownDuration or 0) > 0 and cooldownEnabled ~= 0 then
        row.cooldown:SetCooldown(cooldownStart, cooldownDuration)
    else
        row.cooldown:Clear()
    end
end

-- [combat-safe] Set the icon and text of one row.
local function UpdateRowLook(row, entry, isCombatBufferFilled)
    if not entry then return end
    if entry.isSubheading then
        SetRowAlpha(row, (not entry.isCombatBufferSubheading or isCombatBufferFilled) and 1 or 0)
        SetRowSubheadingLook(row, true)
        row.subheadingText:SetText(entry.name)
        return
    end
    SetRowSubheadingLook(row, false)
    if entry.isEmpty then
        -- Buffer slot not filled yet: hidden. A slot emptied in combat: faint "Empty" row.
        SetRowAlpha(row, entry.isCombatBuffer and 0 or 1)
        SetRowEmptyLook(row, entry)
        return
    end
    SetRowAlpha(row, 1)
    row.emptyLabel:Hide()
    row.icon:SetAlpha(1)
    local itemInfo = C_Container.GetContainerItemInfo(entry.bag, entry.slot)
    local slotStillHoldsItem = itemInfo and itemInfo.itemID == entry.itemID
    row.icon:SetTexture(slotStillHoldsItem and itemInfo.iconFileID or entry.icon)
    -- Gray while the item is locked (being sold, equipped or moved), or just
    -- after a right-click, the same as the Blizzard bags.
    local isLocked = slotStillHoldsItem and (itemInfo.isLocked or WasRecentlyRightClicked(entry.bag, entry.slot))
        and true or false
    local isGrayedOut = (not slotStillHoldsItem) or isLocked
    row.icon:SetDesaturated(isGrayedOut)
    row.nameBox:SetAlpha(isLocked and LOCKED_NAME_BOX_ALPHA or 1)
    local qualityColor = ns.GetQualityColor(entry.quality)
    row.nameText:SetText(entry.name)
    if isGrayedOut then
        row.nameText:SetTextColor(UI.UnpackColor(UI.COLOR_DISABLED_TEXT))
    else
        row.nameText:SetTextColor(qualityColor.r, qualityColor.g, qualityColor.b)
    end
    if (entry.quality or Enum.ItemQuality.Common) >= Enum.ItemQuality.Uncommon then
        row.iconBorder:SetVertexColor(qualityColor.r, qualityColor.g, qualityColor.b)
        row.iconBorder:Show()
    else
        row.iconBorder:Hide()
    end
    local stackCount = slotStillHoldsItem and (itemInfo.stackCount or 1) or 0
    row.countText:SetText(stackCount > 1 and stackCount or "")
    local itemLevelText = (entry.itemLevel and ns.GetActiveProfile().showItemLevel)
        and L.ITEM_LEVEL_FORMAT:format(entry.itemLevel) or ""
    row.itemLevelText:SetText(itemLevelText)
    row.questIcon:SetShown(entry.isQuest and true or false)
    local isNew = entry.isNew and true or false
    row.newLabel:SetShown(isNew)

    -- Bag icon on the right; the item level moves left of it.
    local showBagIcon = ns.GetActiveProfile().showBagIcon and true or false
    if showBagIcon then row.bagIcon:SetTexture(ns.GetBagIcon(entry.bag)) end
    row.bagIcon:SetShown(showBagIcon)
    row.itemLevelText:ClearAllPoints()
    row.itemLevelText:SetPoint("RIGHT", row.nameBox, "RIGHT",
        showBagIcon and -ITEM_LEVEL_RIGHT_PADDING_WITH_BAG_ICON or -ITEM_LEVEL_RIGHT_PADDING, 0)

    -- Glow: new items, and items in the bag the mouse is over (bag bar).
    SetRowGlowing(row, isNew or IsInHoveredBag(entry))
    FitNameWidth(row, itemLevelText ~= "", showBagIcon, isNew)
    UpdateRowCooldown(row, entry, slotStillHoldsItem)
end

-- [combat-safe]
function ns.UpdateRows()
    if not UI.frame then return end
    local isCombatBufferFilled = IsAnyCombatBufferSlotFilled()
    for _, row in ipairs(rows) do
        local listIndex = row:GetAttribute(ATTRIBUTE.LIST_INDEX)
        local entry = listIndex and state.currentList[listIndex]
        if entry and row:IsShown() then
            UpdateRowLook(row, entry, isCombatBufferFilled)
            SetRowSelected(row, not entry.isSubheading and listIndex == state.selectedIndex)
        end
    end
    UI.emptyText:SetShown(#state.currentList == 0)
    if UI.searchGlow then UI.searchGlow:SetShown(ns.IsSearchSelected()) end
    ns.UpdateCleanupButton()
    UI.SyncRowTooltip()
end

-- [login]
function UI.HookBagBarButtons()
    -- Highlight the items of a bag while the mouse is over its button on the
    -- bag bar (the backpack, the bag slots and the keyring button).
    local KEYRING = "keyring"   -- marker: look up the keyring bag ID when hovered
    local BAG_BAR_BUTTONS = {
        { frameName = "MainMenuBarBackpackButton", bagID = Enum.BagIndex.Backpack },
        { frameName = "CharacterBag0Slot", bagID = Enum.BagIndex.Bag_1 },
        { frameName = "CharacterBag1Slot", bagID = Enum.BagIndex.Bag_2 },
        { frameName = "CharacterBag2Slot", bagID = Enum.BagIndex.Bag_3 },
        { frameName = "CharacterBag3Slot", bagID = Enum.BagIndex.Bag_4 },
        { frameName = "CharacterReagentBag0Slot", bagID = Enum.BagIndex.ReagentBag },
        { frameName = "KeyRingButton", bagID = KEYRING },
    }
    for _, bagButtonInfo in ipairs(BAG_BAR_BUTTONS) do
        local bagButton = _G[bagButtonInfo.frameName]
        if bagButton and bagButton.HookScript then
            bagButton:HookScript("OnEnter", function()
                local bagID = bagButtonInfo.bagID
                if bagID == KEYRING then bagID = ns.GetKeyringBagID() end
                hoveredBagID = bagID
                if ns.IsShown() then ns.UpdateRows() end
            end)
            bagButton:HookScript("OnLeave", function()
                hoveredBagID = nil
                if ns.IsShown() then ns.UpdateRows() end
            end)
        end
    end
end

-- [login]
function UI.InstallRowHooks()
    -- Shift (compare) or the dress-up key changes while the mouse is over a row.
    ns.OnEvent("MODIFIER_STATE_CHANGED", function()
        local tooltipOwner = GameTooltip:GetOwner()
        for _, row in ipairs(rows) do
            if tooltipOwner == row and row:IsMouseOver() then
                UI.ShowRowTooltip(row)
                UpdateRowCursor(row)
                break
            end
        end
    end)
end

-- [combat-safe] Forget a right-click on a slot (the slot changed).
function UI.ForgetRightClick(bagID, slot)
    rightClickTimeBySlotKey[ns.MakeSlotKey(bagID, slot)] = nil
end

-- Shared with the other UI files.
UI.CreateRow = CreateRow
UI.GetRowBagSlot = GetRowBagSlot
UI.IsRowHidden = IsRowHidden
