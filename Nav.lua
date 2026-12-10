-- briochieControllerFriendlyBags: controller input
-- The addon sets override bindings only while its window is open and the
-- player is not in combat. It does not let Blizzard's navigation move
-- inside the window (SmartNavigation_MarkFrameIgnored). It only registers
-- the window as a whole with the Gamepad UI (the approach of
-- KroGamepadBags, another controller bag addon), so the Gamepad UI cursor
-- does not fight the addon's own selection.
local _, ns = ...
local L = ns.L
local UI = ns.UI
local SECURE_ACTION, MOUSE_BUTTON = UI.SECURE_ACTION, UI.MOUSE_BUTTON

local REPEAT_INITIAL_DELAY = 0.35         -- seconds a D-pad button is held before it repeats
local REPEAT_INTERVAL = 0.08              -- seconds between repeats
local BINDING_WATCH_INTERVAL = 0.2        -- seconds between binding checks
local DIRECTIONAL_PAD_LEFT, DIRECTIONAL_PAD_RIGHT = "PADDLEFT", "PADDRIGHT"
local UP, DOWN, LEFT, RIGHT = -1, 1, -1, 1
-- Actions that are not bindable (fixed to the D-pad left / right).
local ACTION_LEFT, ACTION_RIGHT = "left", "right"

local isGamepadFocusElsewhere   -- the Gamepad UI moved its focus to another window
local lastTransferTarget        -- for the binding watcher (the mail window changes tabs without an event)
local bindingOwner, secureUseButton
local appliedBindings = {}      -- key -> binding action string we set
local repeatingAction, repeatHandler, secondsUntilRepeat = nil, nil, 0

---------------------------------------------------------------------------
-- Action handlers
---------------------------------------------------------------------------
local function DoPreviousRow()
    if ns.PopupActive() then ns.PopupMove(UP) return end
    ns.MoveSelection(UP)
end

local function DoNextRow()
    if ns.PopupActive() then ns.PopupMove(DOWN) return end
    ns.MoveSelection(DOWN)
end

local function DoPreviousTab()
    if ns.PopupActive() then return end
    ns.ClearSearchFocus()
    ns.CycleTab(UP)
end

local function DoNextTab()
    if ns.PopupActive() then return end
    ns.ClearSearchFocus()
    ns.CycleTab(DOWN)
end

-- A, when it does not go to a secure button.
local function DoUse()
    if ns.PopupActive() then ns.PopupActivate() return end
    if ns.IsCleanupSelected() then ns.Cleanup() return end
    if ns.IsSearchSelected() then
        if ns.IsSearchFocused() then ns.ClearSearchFocus() else ns.FocusSearch() end
        return
    end
    -- Carrying an item: it goes into the first free slot.
    if ns.IsCarryingItem() then
        ns.PutCursorItemInBagsOrShowError()
        return
    end
    local selectedEntry = ns.GetSelectedItemEntry()
    if selectedEntry and ns.GetTransferTarget() then ns.ConfirmTransfer(selectedEntry) end
end

local function DoClose()
    if ns.PopupActive() then ns.PopupCancel() return end
    if ns.IsSearchFocused() then ns.ClearSearchFocus() return end
    if ns.isGamepadCompareOn then
        ns.isGamepadCompareOn = false
        ns.ShowGamepadTooltip()
        return
    end
    ns.Close()
end

local function DoPickUp()
    if ns.PopupActive() or InCombatLockdown() then return end
    -- Carrying an item: it goes into the first free slot (never swaps).
    if ns.IsCarryingItem() then
        ns.PutCursorItemInBagsOrShowError()
        return
    end
    local selectedEntry = ns.GetSelectedItemEntry()
    if selectedEntry then C_Container.PickupContainerItem(selectedEntry.bag, selectedEntry.slot) end
end

local function DoItemMenu()
    if ns.PopupActive() then return end
    local selectedEntry = ns.GetSelectedItemEntry()
    if selectedEntry then ns.OpenMenu(selectedEntry) end
end

-- D-pad left / right: the split amount in a popup; next to the search box,
-- move between the search box and the Cleanup button.
local function DoLeft()
    if ns.PopupActive() then ns.PopupAdjust(LEFT) return end
    if ns.IsCleanupSelected() then ns.SelectCleanupButton(false) end
end

local function DoRight()
    if ns.PopupActive() then ns.PopupAdjust(RIGHT) return end
    if ns.IsSearchSelected() and not InCombatLockdown() then
        ns.ClearSearchFocus()
        ns.SelectCleanupButton(true)
    end
end

local function DoCleanup()
    if ns.PopupActive() then return end
    ns.Cleanup()
end

-- Handler of each action (the bindable actions of ns.BINDABLE_ACTIONS, plus D-pad left / right).
local ACTION_HANDLERS = {
    previousRow = DoPreviousRow, nextRow = DoNextRow, previousTab = DoPreviousTab, nextTab = DoNextTab,
    use = DoUse, close = DoClose, pickUp = DoPickUp, itemMenu = DoItemMenu, cleanup = DoCleanup,
    [ACTION_LEFT] = DoLeft, [ACTION_RIGHT] = DoRight,
}
-- Actions that repeat while the button is held.
local REPEATING_ACTIONS = { previousRow = true, nextRow = true, [ACTION_LEFT] = true, [ACTION_RIGHT] = true }

---------------------------------------------------------------------------
-- Hold to repeat (D-pad)
---------------------------------------------------------------------------
local repeatFrame = CreateFrame("Frame")
repeatFrame:Hide()
repeatFrame:SetScript("OnUpdate", function(_, elapsedSeconds)
    secondsUntilRepeat = secondsUntilRepeat - elapsedSeconds
    if secondsUntilRepeat <= 0 then
        secondsUntilRepeat = REPEAT_INTERVAL
        if repeatHandler then repeatHandler() end
    end
end)

local function StopRepeat()
    repeatingAction, repeatHandler = nil, nil
    repeatFrame:Hide()
end
ns.StopRepeat = StopRepeat   -- Combat.lua stops the D-pad repeat when combat starts

local function StartRepeat(action, handler)
    repeatingAction, repeatHandler = action, handler
    secondsUntilRepeat = REPEAT_INITIAL_DELAY
    repeatFrame:Show()
end

-- Name of the (insecure) button that runs an action when its binding is pressed.
local function GetActionButtonName(action)
    return ns.FRAME_NAME.ACTION_PREFIX .. action
end

local function CreateActionButton(action)
    local actionButton = CreateFrame("Button", GetActionButtonName(action), UIParent)
    actionButton:RegisterForClicks("AnyDown", "AnyUp")
    actionButton:SetScript("OnClick", function(_, _, isDown)
        if isDown == false then
            if repeatingAction == action then StopRepeat() end
            return
        end
        ACTION_HANDLERS[action]()
        if REPEATING_ACTIONS[action] then StartRepeat(action, ACTION_HANDLERS[action]) end
    end)
    return actionButton
end

---------------------------------------------------------------------------
-- Secure use button (A in the list)
---------------------------------------------------------------------------
function ns.UpdateUseButton()
    if not secureUseButton or InCombatLockdown() then return end
    local selectedEntry = ns.GetSelectedItemEntry()
    secureUseButton:SetAttribute(UI.ATTRIBUTE.ITEM,
        selectedEntry and ns.FormatSecureSlot(selectedEntry.bag, selectedEntry.slot) or nil)
end

---------------------------------------------------------------------------
-- Button legend
---------------------------------------------------------------------------
-- The A hint string key at a vendor, bank, mail or trade window (keys in Locales/enUS.lua).
local USE_HINT_STRING_KEYS = {
    [ns.TRANSFER_TARGET.MERCHANT] = "HINT_SELL",
    [ns.TRANSFER_TARGET.BANK]     = "HINT_BANK",
    [ns.TRANSFER_TARGET.MAIL]     = "HINT_MAIL",
    [ns.TRANSFER_TARGET.TRADE]    = "HINT_TRADE",
}
local DEFAULT_USE_HINT_STRING_KEY = "HINT_USE"

local function UpdateLegend()
    if not ns.IsGamepadUIEnabled() or not ns.IsShown() then
        ns.SetLegend(nil)
        return
    end
    local bindings = ns.GetActiveProfile().bindings
    local legendItems = {}
    local function AddLegendItem(action, text)
        local key = bindings[action]
        if key and key ~= "" then legendItems[#legendItems + 1] = { key = key, text = text } end
    end
    if ns.IsCleanupSelected() then
        AddLegendItem("use", L.HINT_CLEANUP)
    elseif ns.IsSearchSelected() then
        AddLegendItem("use", L.HINT_SEARCH)
    elseif ns.IsCarryingItem() then
        AddLegendItem("use", L.HINT_PUT_IN_BAGS)
    else
        AddLegendItem("use", L[USE_HINT_STRING_KEYS[ns.GetTransferTarget()] or DEFAULT_USE_HINT_STRING_KEY])
        AddLegendItem("pickUp", L.HINT_PICKUP)
        AddLegendItem("itemMenu", L.HINT_MENU)
    end
    AddLegendItem("close", L.HINT_CLOSE)
    ns.SetLegend(legendItems)
    ns.UpdateTabGlyphs()
end

---------------------------------------------------------------------------
-- Bindings
---------------------------------------------------------------------------
local wantedBindings = {}   -- key -> button name

-- The binding action string for a click binding.
local function GetClickBindingAction(buttonName)
    return "CLICK " .. buttonName .. ":" .. MOUSE_BUTTON.LEFT
end

local function WantBinding(key, buttonName)
    if not key or key == "" then return end
    wantedBindings[key] = buttonName
end

-- Set the bindings in wantedBindings. Do nothing if they did not change, so
-- a held D-pad button keeps repeating.
local function ApplyWantedBindings()
    local isUnchanged = true
    for key, buttonName in pairs(wantedBindings) do
        if appliedBindings[key] ~= GetClickBindingAction(buttonName) then
            isUnchanged = false
            break
        end
    end
    if isUnchanged then
        for key in pairs(appliedBindings) do
            if not wantedBindings[key] then
                isUnchanged = false
                break
            end
        end
    end
    if isUnchanged then return end
    ClearOverrideBindings(bindingOwner)
    wipe(appliedBindings)
    for key, buttonName in pairs(wantedBindings) do
        SetOverrideBindingClick(bindingOwner, true, key, buttonName)
        appliedBindings[key] = GetClickBindingAction(buttonName)
    end
end

-- D-pad left / right (if no bindable action uses them).
local function WantDirectionalPadSideBindings(bindings)
    local keysInUse = {}
    for _, key in pairs(bindings) do keysInUse[key] = true end
    if not keysInUse[DIRECTIONAL_PAD_LEFT] then WantBinding(DIRECTIONAL_PAD_LEFT, GetActionButtonName(ACTION_LEFT)) end
    if not keysInUse[DIRECTIONAL_PAD_RIGHT] then WantBinding(DIRECTIONAL_PAD_RIGHT, GetActionButtonName(ACTION_RIGHT)) end
end

function ns.ApplyBindings()
    if not bindingOwner or InCombatLockdown() then return end
    wipe(wantedBindings)
    if not ns.IsShown() or ns.isCapturingBinding or isGamepadFocusElsewhere then
        StopRepeat()
        ApplyWantedBindings()
        UpdateLegend()
        return
    end

    local bindings = ns.GetActiveProfile().bindings
    WantBinding(bindings.previousRow, GetActionButtonName("previousRow"))
    WantBinding(bindings.nextRow, GetActionButtonName("nextRow"))
    WantBinding(bindings.close, GetActionButtonName("close"))
    -- D-pad left / right: the split amount in a popup; next to the search box in the list.
    WantDirectionalPadSideBindings(bindings)
    if ns.PopupActive() then
        WantBinding(bindings.use, ns.PopupUseTarget())
    else
        WantBinding(bindings.previousTab, GetActionButtonName("previousTab"))
        WantBinding(bindings.nextTab, GetActionButtonName("nextTab"))
        WantBinding(bindings.pickUp, GetActionButtonName("pickUp"))
        WantBinding(bindings.itemMenu, GetActionButtonName("itemMenu"))
        WantBinding(bindings.cleanup, GetActionButtonName("cleanup"))
        -- A goes to the secure use button, except while carrying an item
        -- (then A puts it in the bags) or at a vendor, bank, mail or trade window.
        if ns.GetSelectedItemEntry() and not ns.GetTransferTarget() and not ns.IsCarryingItem() then
            WantBinding(bindings.use, ns.FRAME_NAME.USE_BUTTON)
        else
            WantBinding(bindings.use, GetActionButtonName("use"))
        end
    end
    ApplyWantedBindings()
    UpdateLegend()
end

-- Set all bindings again (used by the binding watcher).
local function ReapplyAllBindings()
    wipe(appliedBindings)
    ClearOverrideBindings(bindingOwner)
    ns.ApplyBindings()
end

function ns.ReleaseBindings()
    if not bindingOwner or InCombatLockdown() then return end
    ClearOverrideBindings(bindingOwner)
    wipe(appliedBindings)
    StopRepeat()
end

-- Another window opened or closed (vendor, bank, mail, trade).
function ns.OnTransferWindowChanged()
    if not ns.IsShown() then return end
    if ns.PopupActive() then ns.ClosePopup() end
    ns.ApplyBindings()
    ns.RequestRefresh()
end

---------------------------------------------------------------------------
-- Gamepad UI window registration (window level only)
---------------------------------------------------------------------------
local isRegisteredWithGamepadUI, isMarkedIgnoredBySmartNavigation = false, false

local function GetFrameControlsManager()
    return GamepadMode and GamepadMode.FrameControlsManager
end

function ns.NavRegister()
    local frameControlsManager = GetFrameControlsManager()
    local window = ns.GetWindow()
    if not (frameControlsManager and frameControlsManager.FrameShown and window and ns.IsGamepadUIEnabled())
        or InCombatLockdown() then
        return
    end
    if not isMarkedIgnoredBySmartNavigation and SmartNavigation_MarkFrameIgnored then
        pcall(SmartNavigation_MarkFrameIgnored, window)
        isMarkedIgnoredBySmartNavigation = true
    end
    -- The Gamepad UI calls these methods (by name) when its focus moves.
    if not window.FocusGamepad then
        window.FocusGamepad = function()
            isGamepadFocusElsewhere = false
            ns.ApplyBindings()
        end
        window.UnfocusGamepad = function()
            if ns.PopupActive() then return end
            isGamepadFocusElsewhere = true
            ns.ApplyBindings()
        end
    end
    if isRegisteredWithGamepadUI then pcall(frameControlsManager.FrameHidden, frameControlsManager, window) end
    isRegisteredWithGamepadUI = pcall(frameControlsManager.FrameShown, frameControlsManager, window, false, true)
end

function ns.NavUnregister()
    isGamepadFocusElsewhere = false
    if not isRegisteredWithGamepadUI or InCombatLockdown() then return end
    isRegisteredWithGamepadUI = false
    local frameControlsManager = GetFrameControlsManager()
    if frameControlsManager and frameControlsManager.FrameHidden then
        pcall(frameControlsManager.FrameHidden, frameControlsManager, ns.GetWindow())
    end
end

---------------------------------------------------------------------------
-- Watcher: put our bindings back if something else replaced them.
---------------------------------------------------------------------------
local bindingWatcherFrame = CreateFrame("Frame")
local secondsSinceWatch = 0
bindingWatcherFrame:SetScript("OnUpdate", function(_, elapsedSeconds)
    secondsSinceWatch = secondsSinceWatch + elapsedSeconds
    if secondsSinceWatch < BINDING_WATCH_INTERVAL then return end
    secondsSinceWatch = 0
    if not ns.IsShown() or InCombatLockdown() or ns.isCapturingBinding or isGamepadFocusElsewhere then return end
    for key, bindingAction in pairs(appliedBindings) do
        if GetBindingAction(key, true) ~= bindingAction then
            ReapplyAllBindings()
            return
        end
    end
    -- The mail window can change tabs without an event.
    local transferTarget = ns.GetTransferTarget() or ""
    if transferTarget ~= (lastTransferTarget or "") then
        lastTransferTarget = transferTarget
        ns.ApplyBindings()
    end
end)

-- Picking up or putting down an item changes what A does (use, or put the
-- carried item in the bags) and the legend.
ns.OnEvent("CURSOR_CHANGED", function()
    if ns.IsShown() and not InCombatLockdown() then ns.ApplyBindings() end
end)

---------------------------------------------------------------------------
-- Create
---------------------------------------------------------------------------
function ns.CreateNav()
    bindingOwner = CreateFrame("Frame", ns.FRAME_NAME.BINDING_OWNER, UIParent)
    for action in pairs(ACTION_HANDLERS) do CreateActionButton(action) end

    secureUseButton = CreateFrame("Button", ns.FRAME_NAME.USE_BUTTON, UIParent, "SecureActionButtonTemplate")
    secureUseButton:RegisterForClicks("AnyDown", "AnyUp")
    secureUseButton:SetAttribute(SECURE_ACTION.TYPE, SECURE_ACTION.USE_ITEM)
    secureUseButton:SetAttribute(SECURE_ACTION.USE_ON_KEY_DOWN, true)
    secureUseButton:Hide()
end
