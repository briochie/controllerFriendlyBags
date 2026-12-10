-- briochieControllerFriendlyBags: own popups (confirm, item menu, split stack)
-- The addon uses its own popups. Blizzard popups opened from addon code can
-- taint the Gamepad UI navigation.
local _, ns = ...
local L = ns.L
local UI = ns.UI
local SECURE_ACTION = UI.SECURE_ACTION

local POPUP_KIND = { CONFIRM = "confirm", MENU = "menu", SPLIT = "split" }
-- Item menu entries (their actions are in MENU_ACTIONS).
local MENU_ENTRY = { USE = "use", SPLIT = "split", DELETE = "delete", LINK = "link", COMPARE = "compare", SELL = "sell" }

-- Dialog look and layout.
local DIALOG_BACKDROP = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
}
local DIALOG_PADDING = 22                 -- item line and text from the dialog edges
local DIALOG_NAME_RIGHT_PADDING = 20
local GAMEPAD_HINT_BOTTOM = 14
local ITEM_ICON_SIZE = 32
local ITEM_NAME_GAP = 8
local DIALOG_OFFSET_ON_WINDOW_Y = 40      -- above the bag window's middle
local DIALOG_OFFSET_ON_SCREEN_Y = 100     -- above the screen's middle (window closed)
local BUTTON_ROW_BOTTOM = 32              -- Yes / No and Split / Cancel buttons
local BUTTON_ROW_GAP = 6                  -- from the dialog middle
local CONFIRM_WIDTH, CONFIRM_HEIGHT = 340, 150
local CONFIRM_TEXT_GAP = 10
local CONFIRM_BUTTON_WIDTH = 110
local MENU_WIDTH, MENU_INITIAL_HEIGHT = 260, 200
local MENU_BUTTON_WIDTH = 200
local MENU_FIRST_BUTTON_Y = -64
local MENU_BUTTON_SPACING = 28
local MENU_BOTTOM_PADDING = 40
local SPLIT_WIDTH, SPLIT_HEIGHT = 300, 170
local SPLIT_TITLE_TOP = -20
local SPLIT_ITEM_TOP = -44
local SPLIT_AMOUNT_TOP = -88
local SPLIT_ARROW_SIZE = 26
local SPLIT_ARROW_GAP = 16
local SPLIT_BUTTON_WIDTH = 100
local SPLIT_LARGE_STEP = 10               -- D-pad up / down changes the amount by this
local PREVIOUS_PAGE_TEXTURE = "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up"
local PREVIOUS_PAGE_PUSHED_TEXTURE = "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Down"
local NEXT_PAGE_TEXTURE = "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up"
local NEXT_PAGE_PUSHED_TEXTURE = "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Down"

local confirmDialog, menuDialog, splitDialog
local menuButtons = {}
local menuSecureUseButton, gamepadSecureUseButton, confirmYesButton

-- The popup that is open: { kind = POPUP_KIND..., entry = bag entry, frame = dialog, ... }
ns.activePopup = nil

local function CreateDialog(frameName, width, height)
    local dialog = CreateFrame("Frame", frameName, UIParent, "BackdropTemplate")
    dialog:SetSize(width, height)
    dialog:SetBackdrop(DIALOG_BACKDROP)
    dialog:SetFrameStrata("DIALOG")
    dialog:SetToplevel(true)
    dialog:EnableMouse(true)
    dialog:Hide()
    dialog.gamepadHint = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    dialog.gamepadHint:SetPoint("BOTTOM", dialog, "BOTTOM", 0, GAMEPAD_HINT_BOTTOM)
    return dialog
end

-- The item icon and name at the top of a dialog.
local function CreateItemLine(dialog)
    local iconTexture = dialog:CreateTexture(nil, "ARTWORK")
    iconTexture:SetSize(ITEM_ICON_SIZE, ITEM_ICON_SIZE)
    local nameText = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameText:SetPoint("LEFT", iconTexture, "RIGHT", ITEM_NAME_GAP, 0)
    nameText:SetPoint("RIGHT", dialog, "RIGHT", -DIALOG_NAME_RIGHT_PADDING, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    dialog.icon, dialog.name = iconTexture, nameText
end

local function SetItemLine(dialog, entry)
    dialog.icon:SetTexture(entry.icon)
    local qualityColor = ns.GetQualityColor(entry.quality)
    local text = entry.name
    if (entry.count or 1) > 1 then text = L.STACK_COUNT_FORMAT:format(text, entry.count) end
    dialog.name:SetText(text)
    dialog.name:SetTextColor(qualityColor.r, qualityColor.g, qualityColor.b)
end

local function PlaceDialog(dialog)
    dialog:ClearAllPoints()
    local window = ns.GetWindow()
    if window and window:IsShown() then
        dialog:SetPoint("CENTER", window, "CENTER", 0, DIALOG_OFFSET_ON_WINDOW_Y)
    else
        dialog:SetPoint("CENTER", UIParent, "CENTER", 0, DIALOG_OFFSET_ON_SCREEN_Y)
    end
end

local function CreateDialogButton(dialog, width, text, onClick)
    local button = CreateFrame("Button", nil, dialog, "UIPanelButtonTemplate")
    button:SetSize(width, UI.BUTTON_HEIGHT)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

-- [combat-safe] Display name of the button bound to an action.
local function GetActionKeyName(action)
    return ns.GetKeyDisplayName(ns.GetActiveProfile().bindings[action])
end

-- Controller hint line for a popup: { { label = ..., text = ... }, ... } ->
-- "A: Yes    B: No". label is an action name ("use", "close") or plain
-- text (for example the D-pad). Empty when the Gamepad UI is off.
local function BuildGamepadHint(hintParts)
    if not ns.IsGamepadUIEnabled() then return "" end
    local hintTexts = {}
    for _, hintPart in ipairs(hintParts) do
        local buttonName = ns.DEFAULT_BINDINGS[hintPart.label] and GetActionKeyName(hintPart.label) or hintPart.label
        hintTexts[#hintTexts + 1] = L.KEY_ACTION_FORMAT:format(buttonName, hintPart.text)
    end
    return table.concat(hintTexts, L.HINT_SEPARATOR)
end

local function OnPopupChanged()
    ns.ApplyBindings()
    ns.ShowGamepadTooltip()
end

-- OnHide of a popup frame: forget the popup if it was this one.
local function ClearPopupOnHide(dialog)
    dialog:SetScript("OnHide", function()
        if ns.activePopup and ns.activePopup.frame == dialog then
            ns.activePopup = nil
            OnPopupChanged()
        end
    end)
end

-- The open popup if it is of this kind, else nil.
local function GetActivePopupOfKind(popupKind)
    local popup = ns.activePopup
    if popup and popup.kind == popupKind then return popup end
    return nil
end

function ns.PopupActive()
    return ns.activePopup ~= nil
end

function ns.ClosePopup()
    if not ns.activePopup or InCombatLockdown() then return end
    local popup = ns.activePopup
    ns.activePopup = nil
    if popup.frame then popup.frame:Hide() end
    OnPopupChanged()
end

---------------------------------------------------------------------------
-- Confirm
---------------------------------------------------------------------------
-- usesSecureUse: Yes is a secure "use" of the entry's slot (mouse and A)
-- instead of onConfirm. Needed when the game may cast the item's spell
-- (see ns.TransferNeedsAddonCode): addon code would be blocked.
function ns.ShowConfirm(message, entry, onConfirm, usesSecureUse)
    if InCombatLockdown() or not entry then return end
    ns.ClosePopup()
    usesSecureUse = usesSecureUse and true or false
    for _, secureButton in ipairs({ confirmYesButton, gamepadSecureUseButton }) do
        secureButton:SetAttribute(SECURE_ACTION.TYPE, usesSecureUse and SECURE_ACTION.USE_ITEM or nil)
        secureButton:SetAttribute(UI.ATTRIBUTE.ITEM, usesSecureUse and ns.FormatSecureSlot(entry.bag, entry.slot) or nil)
    end
    confirmDialog.text:SetText(message)
    SetItemLine(confirmDialog, entry)
    confirmDialog.gamepadHint:SetText(BuildGamepadHint({
        { label = "use", text = L.HINT_YES }, { label = "close", text = L.HINT_NO },
    }))
    PlaceDialog(confirmDialog)
    ns.activePopup = {
        kind = POPUP_KIND.CONFIRM, entry = entry, onConfirm = onConfirm,
        usesSecureUse = usesSecureUse, frame = confirmDialog,
    }
    confirmDialog:Show()
    OnPopupChanged()
end

local function ConfirmYes()
    local popup = GetActivePopupOfKind(POPUP_KIND.CONFIRM)
    if not popup then return end
    local onConfirm = popup.onConfirm
    ns.ClosePopup()
    if onConfirm then onConfirm() end
end

-- A secure Yes uses whatever is in the slot, so close the confirm if the
-- slot no longer holds the item it shows (never use an unexpected item).
ns.OnEvent("BAG_UPDATE_DELAYED", function()
    local popup = GetActivePopupOfKind(POPUP_KIND.CONFIRM)
    if popup and popup.usesSecureUse and not ns.SlotStillHoldsItem(popup.entry) then ns.ClosePopup() end
end)

---------------------------------------------------------------------------
-- Transfers (A at a vendor, bank, mailbox or trade window)
---------------------------------------------------------------------------
-- Confirmation string key of each transfer target (keys in Locales/enUS.lua).
local TRANSFER_CONFIRM_STRING_KEYS = {
    [ns.TRANSFER_TARGET.MERCHANT] = "CONFIRM_SELL",
    [ns.TRANSFER_TARGET.BANK]     = "CONFIRM_BANK",
    [ns.TRANSFER_TARGET.MAIL]     = "CONFIRM_MAIL",
    [ns.TRANSFER_TARGET.TRADE]    = "CONFIRM_TRADE",
}

-- Equippable items are moved by addon code; anything else gets a secure
-- Yes (see ns.TransferNeedsAddonCode).
function ns.ConfirmTransfer(entry)
    local transferTarget = ns.GetTransferTarget()
    if not (transferTarget and entry) then return end
    local usesSecureUse = not ns.TransferNeedsAddonCode(entry.bag, entry.slot)
    ns.ShowConfirm(L[TRANSFER_CONFIRM_STRING_KEYS[transferTarget]], entry, function()
        if ns.SlotStillHoldsItem(entry) then C_Container.UseContainerItem(entry.bag, entry.slot) end
    end, usesSecureUse)
end

---------------------------------------------------------------------------
-- Item menu (Y)
---------------------------------------------------------------------------
local function InsertItemLinkInChat(entry)
    if not entry.link then return end
    if ChatFrameUtil and ChatFrameUtil.InsertLink and ChatFrameUtil.InsertLink(entry.link) then return end
    if ChatEdit_InsertLink and ChatEdit_InsertLink(entry.link) then return end
    if ChatFrameUtil and ChatFrameUtil.OpenChat then
        ChatFrameUtil.OpenChat(entry.link)
    elseif ChatFrame_OpenChat then
        ChatFrame_OpenChat(entry.link)
    end
end

local function ConfirmDelete(entry)
    ns.ShowConfirm(L.CONFIRM_DELETE_FORMAT:format(entry.name or ""), entry, function()
        if not ns.SlotStillHoldsItem(entry) then return end
        ClearCursor()
        C_Container.PickupContainerItem(entry.bag, entry.slot)
        if CursorHasItem() then DeleteCursorItem() end
        if CursorHasItem() then ClearCursor() end
    end)
end

local MENU_ACTIONS = {
    [MENU_ENTRY.USE] = function(entry)
        -- Only reached when another window is open (vendor, bank, mail, trade).
        -- Normal use goes through the secure buttons.
        ns.ClosePopup()
        if ns.GetTransferTarget() then ns.ConfirmTransfer(entry) end
    end,
    [MENU_ENTRY.SPLIT] = function(entry) ns.OpenSplit(entry) end,
    [MENU_ENTRY.DELETE] = function(entry) ConfirmDelete(entry) end,
    [MENU_ENTRY.LINK] = function(entry)
        ns.ClosePopup()
        InsertItemLinkInChat(entry)
    end,
    [MENU_ENTRY.COMPARE] = function()
        ns.ClosePopup()
        ns.isGamepadCompareOn = true
        ns.ShowGamepadTooltip()
    end,
    [MENU_ENTRY.SELL] = function(entry)
        local usesSecureUse = not ns.TransferNeedsAddonCode(entry.bag, entry.slot)
        ns.ShowConfirm(L.CONFIRM_SELL, entry, function()
            if ns.SlotStillHoldsItem(entry) and ns.openTransferWindows[ns.TRANSFER_TARGET.MERCHANT] then
                C_Container.UseContainerItem(entry.bag, entry.slot)
            end
        end, usesSecureUse)
    end,
}

local function GetMenuEntries(entry)
    local menuEntries = { { key = MENU_ENTRY.USE, text = L.MENU_USE } }
    if (entry.count or 1) > 1 then menuEntries[#menuEntries + 1] = { key = MENU_ENTRY.SPLIT, text = L.MENU_SPLIT } end
    menuEntries[#menuEntries + 1] = { key = MENU_ENTRY.DELETE, text = L.MENU_DELETE }
    menuEntries[#menuEntries + 1] = { key = MENU_ENTRY.LINK, text = L.MENU_LINK }
    if ns.IsEquippableItem(entry.link or entry.itemID) then menuEntries[#menuEntries + 1] = { key = MENU_ENTRY.COMPARE, text = L.MENU_COMPARE } end
    if ns.openTransferWindows[ns.TRANSFER_TARGET.MERCHANT] then
        menuEntries[#menuEntries + 1] = { key = MENU_ENTRY.SELL, text = L.MENU_SELL }
    end
    return menuEntries
end

local function UpdateMenuHighlight()
    local popup = GetActivePopupOfKind(POPUP_KIND.MENU)
    if not popup then return end
    for buttonIndex, menuButton in ipairs(popup.buttons) do
        if buttonIndex == popup.selectedIndex then menuButton:LockHighlight() else menuButton:UnlockHighlight() end
    end
end

local function GetMenuButton(buttonIndex)
    local menuButton = menuButtons[buttonIndex]
    if not menuButton then
        menuButton = CreateFrame("Button", nil, menuDialog, "UIPanelButtonTemplate")
        menuButton:SetSize(MENU_BUTTON_WIDTH, UI.BUTTON_HEIGHT)
        menuButtons[buttonIndex] = menuButton
    end
    return menuButton
end

function ns.OpenMenu(entry)
    if InCombatLockdown() or not entry then return end
    ns.ClosePopup()
    SetItemLine(menuDialog, entry)
    local menuEntries = GetMenuEntries(entry)
    local shownButtons = {}
    for _, menuButton in ipairs(menuButtons) do menuButton:Hide() end
    menuSecureUseButton:Hide()

    -- Secure use buttons: item attribute set to this bag slot.
    local transferTarget = ns.GetTransferTarget()
    for _, secureUseButton in ipairs({ menuSecureUseButton, gamepadSecureUseButton }) do
        secureUseButton:SetAttribute(SECURE_ACTION.TYPE, (not transferTarget) and SECURE_ACTION.USE_ITEM or nil)
        secureUseButton:SetAttribute(UI.ATTRIBUTE.ITEM, ns.FormatSecureSlot(entry.bag, entry.slot))
    end

    local nextButtonY = MENU_FIRST_BUTTON_Y
    local extraButtonCount = 0
    for entryIndex, menuEntry in ipairs(menuEntries) do
        local menuButton
        if menuEntry.key == MENU_ENTRY.USE then
            menuButton = menuSecureUseButton
        else
            extraButtonCount = extraButtonCount + 1
            menuButton = GetMenuButton(extraButtonCount)
            menuButton:SetScript("OnClick", function() MENU_ACTIONS[menuEntry.key](entry) end)
        end
        menuButton:SetText(menuEntry.text)
        menuButton:ClearAllPoints()
        menuButton:SetPoint("TOP", menuDialog, "TOP", 0, nextButtonY)
        menuButton:Show()
        shownButtons[entryIndex] = menuButton
        nextButtonY = nextButtonY - MENU_BUTTON_SPACING
    end
    menuDialog:SetHeight(-nextButtonY + MENU_BOTTOM_PADDING)
    menuDialog.gamepadHint:SetText(BuildGamepadHint({
        { label = "use", text = L.HINT_USE }, { label = "close", text = L.HINT_BACK },
    }))
    PlaceDialog(menuDialog)
    ns.activePopup = {
        kind = POPUP_KIND.MENU, entry = entry, entries = menuEntries, buttons = shownButtons,
        selectedIndex = 1, frame = menuDialog,
    }
    menuDialog:Show()
    UpdateMenuHighlight()
    OnPopupChanged()
end

---------------------------------------------------------------------------
-- Split stack
---------------------------------------------------------------------------
local function UpdateSplitAmountText()
    local popup = GetActivePopupOfKind(POPUP_KIND.SPLIT)
    if not popup then return end
    splitDialog.amount:SetText(L.SPLIT_AMOUNT_FORMAT:format(popup.splitAmount, popup.entry.count))
end

function ns.OpenSplit(entry)
    if InCombatLockdown() or not entry or (entry.count or 1) < 2 then return end
    ns.ClosePopup()
    SetItemLine(splitDialog, entry)
    splitDialog.gamepadHint:SetText(BuildGamepadHint({
        { label = L.HINT_DIRECTIONAL_PAD, text = L.HINT_AMOUNT },
        { label = "use", text = L.MENU_SPLIT },
        { label = "close", text = L.HINT_BACK },
    }))
    PlaceDialog(splitDialog)
    ns.activePopup = {
        kind = POPUP_KIND.SPLIT, entry = entry, splitAmount = math.max(1, math.floor(entry.count / 2)),
        frame = splitDialog,
    }
    splitDialog:Show()
    UpdateSplitAmountText()
    OnPopupChanged()
end

local function AdjustSplitAmount(change)
    local popup = GetActivePopupOfKind(POPUP_KIND.SPLIT)
    if not popup then return end
    local maxAmount = popup.entry.count - 1
    popup.splitAmount = math.max(1, math.min(maxAmount, popup.splitAmount + change))
    UpdateSplitAmountText()
end

local function ConfirmSplit()
    local popup = GetActivePopupOfKind(POPUP_KIND.SPLIT)
    if not popup then return end
    local entry, splitAmount = popup.entry, popup.splitAmount
    ns.ClosePopup()
    if not ns.SlotStillHoldsItem(entry) then return end
    local freeBagID, freeSlot = ns.FindFreeSlot(entry.itemID)   -- a slot that can hold this item
    if not freeBagID then
        ns.ShowError(L.INVENTORY_FULL)
        return
    end
    ClearCursor()
    C_Container.SplitContainerItem(entry.bag, entry.slot, splitAmount)
    if CursorHasItem() then C_Container.PickupContainerItem(freeBagID, freeSlot) end
end

---------------------------------------------------------------------------
-- Controller input for popups (called from Nav.lua)
---------------------------------------------------------------------------
-- D-pad up / down (direction -1 or 1)
function ns.PopupMove(direction)
    local popup = ns.activePopup
    if not popup then return end
    if popup.kind == POPUP_KIND.MENU then
        local buttonCount = #popup.buttons
        popup.selectedIndex = ((popup.selectedIndex - 1 + direction) % buttonCount) + 1
        UpdateMenuHighlight()
        ns.ApplyBindings()
    elseif popup.kind == POPUP_KIND.SPLIT then
        AdjustSplitAmount(-direction * SPLIT_LARGE_STEP)
    end
end

-- D-pad left / right (direction -1 or 1)
function ns.PopupAdjust(direction)
    if GetActivePopupOfKind(POPUP_KIND.SPLIT) then AdjustSplitAmount(direction) end
end

-- A (when it is not sent to a secure button)
function ns.PopupActivate()
    local popup = ns.activePopup
    if not popup then return end
    if popup.kind == POPUP_KIND.CONFIRM then
        ConfirmYes()
    elseif popup.kind == POPUP_KIND.MENU then
        local menuEntry = popup.entries[popup.selectedIndex]
        if menuEntry then MENU_ACTIONS[menuEntry.key](popup.entry) end
    elseif popup.kind == POPUP_KIND.SPLIT then
        ConfirmSplit()
    end
end

-- B
function ns.PopupCancel()
    ns.ClosePopup()
end

-- Name of the button that A must click: the secure use button for a
-- confirm with a secure Yes, or when "Use" is selected in the menu and no
-- other window changes what use does; else the addon's own "use" action button.
function ns.PopupUseTarget()
    local confirmPopup = GetActivePopupOfKind(POPUP_KIND.CONFIRM)
    if confirmPopup and confirmPopup.usesSecureUse then return ns.FRAME_NAME.GAMEPAD_MENU_USE end
    local popup = GetActivePopupOfKind(POPUP_KIND.MENU)
    if popup then
        local menuEntry = popup.entries[popup.selectedIndex]
        if menuEntry and menuEntry.key == MENU_ENTRY.USE and not ns.GetTransferTarget() then
            return ns.FRAME_NAME.GAMEPAD_MENU_USE
        end
    end
    return ns.FRAME_NAME.ACTION_PREFIX .. "use"
end

---------------------------------------------------------------------------
-- Create
---------------------------------------------------------------------------
local function CreateConfirmDialog()
    confirmDialog = CreateDialog(ns.FRAME_NAME.CONFIRM_DIALOG, CONFIRM_WIDTH, CONFIRM_HEIGHT)
    CreateItemLine(confirmDialog)
    confirmDialog.icon:SetPoint("TOPLEFT", confirmDialog, "TOPLEFT", DIALOG_PADDING, -DIALOG_PADDING)
    confirmDialog.text = confirmDialog:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    confirmDialog.text:SetPoint("TOPLEFT", confirmDialog.icon, "BOTTOMLEFT", 0, -CONFIRM_TEXT_GAP)
    confirmDialog.text:SetPoint("RIGHT", confirmDialog, "RIGHT", -DIALOG_PADDING, 0)
    confirmDialog.text:SetJustifyH("LEFT")
    -- Yes is a secure button: a secure "use" when ns.ShowConfirm sets one,
    -- else it runs the confirm's function. Down and up registered like the
    -- menu's secure Use; act on the up click.
    confirmYesButton = CreateFrame("Button", ns.FRAME_NAME.CONFIRM_YES, confirmDialog,
        "SecureActionButtonTemplate, UIPanelButtonTemplate")
    confirmYesButton:SetSize(CONFIRM_BUTTON_WIDTH, UI.BUTTON_HEIGHT)
    confirmYesButton:SetText(L.HINT_YES)
    confirmYesButton:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    confirmYesButton:SetScript("PostClick", function(self, _, isDown)
        if isDown then return end
        if self:GetAttribute(SECURE_ACTION.TYPE) then ns.ClosePopup() else ConfirmYes() end
    end)
    confirmYesButton:SetPoint("BOTTOMRIGHT", confirmDialog, "BOTTOM", -BUTTON_ROW_GAP, BUTTON_ROW_BOTTOM)
    local noButton = CreateDialogButton(confirmDialog, CONFIRM_BUTTON_WIDTH, L.HINT_NO, function() ns.ClosePopup() end)
    noButton:SetPoint("BOTTOMLEFT", confirmDialog, "BOTTOM", BUTTON_ROW_GAP, BUTTON_ROW_BOTTOM)
    ClearPopupOnHide(confirmDialog)
end

local function CreateMenuDialog()
    menuDialog = CreateDialog(ns.FRAME_NAME.MENU_DIALOG, MENU_WIDTH, MENU_INITIAL_HEIGHT)
    CreateItemLine(menuDialog)
    menuDialog.icon:SetPoint("TOPLEFT", menuDialog, "TOPLEFT", DIALOG_PADDING, -DIALOG_PADDING)
    ClearPopupOnHide(menuDialog)

    -- Secure "Use" for the mouse (visible menu button).
    menuSecureUseButton = CreateFrame("Button", ns.FRAME_NAME.MENU_USE, menuDialog,
        "SecureActionButtonTemplate, UIPanelButtonTemplate")
    menuSecureUseButton:SetSize(MENU_BUTTON_WIDTH, UI.BUTTON_HEIGHT)
    -- Both down and up: a mouse click runs the secure action on the up
    -- click; "ActionButtonUseKeyDown" decides for key presses (bindings).
    -- Close the menu on the up click.
    menuSecureUseButton:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
    menuSecureUseButton:SetScript("PostClick", function(self, _, isDown)
        if isDown then return end
        local popup = ns.activePopup
        if self:GetAttribute(SECURE_ACTION.TYPE) then
            ns.ClosePopup()
        elseif popup and popup.entry then
            MENU_ACTIONS[MENU_ENTRY.USE](popup.entry)
        end
    end)

    -- Secure "Use" for the controller (hidden, clicked by the A binding).
    gamepadSecureUseButton = CreateFrame("Button", ns.FRAME_NAME.GAMEPAD_MENU_USE, UIParent, "SecureActionButtonTemplate")
    gamepadSecureUseButton:RegisterForClicks("AnyDown", "AnyUp")
    gamepadSecureUseButton:SetAttribute(SECURE_ACTION.USE_ON_KEY_DOWN, true)
    gamepadSecureUseButton:Hide()
    gamepadSecureUseButton:SetScript("PostClick", function(_, _, isDown)
        if isDown ~= false then ns.ClosePopup() end
    end)
end

local function CreateSplitDialog()
    splitDialog = CreateDialog(ns.FRAME_NAME.SPLIT_DIALOG, SPLIT_WIDTH, SPLIT_HEIGHT)
    splitDialog.title = splitDialog:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    splitDialog.title:SetPoint("TOP", splitDialog, "TOP", 0, SPLIT_TITLE_TOP)
    splitDialog.title:SetText(L.SPLIT_TITLE)
    CreateItemLine(splitDialog)
    splitDialog.icon:SetPoint("TOPLEFT", splitDialog, "TOPLEFT", DIALOG_PADDING, SPLIT_ITEM_TOP)
    splitDialog.amount = splitDialog:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    splitDialog.amount:SetPoint("TOP", splitDialog, "TOP", 0, SPLIT_AMOUNT_TOP)

    local function CreateArrowButton(normalTexture, pushedTexture, change)
        local arrowButton = CreateFrame("Button", nil, splitDialog)
        arrowButton:SetSize(SPLIT_ARROW_SIZE, SPLIT_ARROW_SIZE)
        arrowButton:SetNormalTexture(normalTexture)
        arrowButton:SetPushedTexture(pushedTexture)
        arrowButton:SetHighlightTexture(UI.TEXTURE.BUTTON_HIGHLIGHT, "ADD")
        arrowButton:SetScript("OnClick", function() AdjustSplitAmount(change) end)
        return arrowButton
    end
    local decreaseButton = CreateArrowButton(PREVIOUS_PAGE_TEXTURE, PREVIOUS_PAGE_PUSHED_TEXTURE, -1)
    decreaseButton:SetPoint("RIGHT", splitDialog.amount, "LEFT", -SPLIT_ARROW_GAP, 0)
    local increaseButton = CreateArrowButton(NEXT_PAGE_TEXTURE, NEXT_PAGE_PUSHED_TEXTURE, 1)
    increaseButton:SetPoint("LEFT", splitDialog.amount, "RIGHT", SPLIT_ARROW_GAP, 0)

    local splitButton = CreateDialogButton(splitDialog, SPLIT_BUTTON_WIDTH, L.MENU_SPLIT, ConfirmSplit)
    splitButton:SetPoint("BOTTOMRIGHT", splitDialog, "BOTTOM", -BUTTON_ROW_GAP, BUTTON_ROW_BOTTOM)
    local cancelButton = CreateDialogButton(splitDialog, SPLIT_BUTTON_WIDTH, L.CANCEL, function() ns.ClosePopup() end)
    cancelButton:SetPoint("BOTTOMLEFT", splitDialog, "BOTTOM", BUTTON_ROW_GAP, BUTTON_ROW_BOTTOM)
    ClearPopupOnHide(splitDialog)
end

function ns.CreatePopups()
    CreateConfirmDialog()
    CreateMenuDialog()
    CreateSplitDialog()
end
