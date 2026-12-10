-- briochieControllerFriendlyBags: settings page (game AddOns settings)
-- All settings work with the mouse and with the controller.
local _, ns = ...
local L = ns.L
local UI = ns.UI

local PAGE_PADDING = 16
local SECTION_SPACING = 16
local CHECKBOX_SIZE = 26
local CHECKBOX_LABEL_GAP = 4
local CHECKBOX_SPACING = 4
local HEADER_SPACING = 20
local BINDING_ROW_SPACING = 8
local BINDING_LABEL_WIDTH = 160
local BINDING_BUTTON_WIDTH, BINDING_BUTTON_HEIGHT = 160, 22
local BINDING_BUTTON_GAP = 10
local RESET_BUTTON_WIDTH = 200
local FOCUS_GLOW_OUTSET_X = 6
local CAPTURE_FRAME_LEVEL_OFFSET = 20
local CAPTURE_BACKGROUND_ALPHA = 0.75
local CAPTURE_TEXT_WIDTH = 400
local CAPTURE_START_IGNORE_SECONDS = 0.2  -- ignore the press that started the capture
local ESCAPE_KEY = "ESCAPE"
local MODIFIER_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true }
-- The page's own navigation keys when the action has no binding.
local FALLBACK_NAV_KEY = { UP = "PADDUP", DOWN = "PADDDOWN", SELECT = "PAD1", BACK = "PAD2" }
local MOVE_UP, MOVE_DOWN = -1, 1

local panel, captureOverlay, focusGlow, gamepadHintText
local focusOrder = {}               -- controls in controller focus order
local bindingButtonByAction = {}
local characterProfileCheckbox, resetButton
-- Profile checkboxes, top to bottom: profile setting and label string key.
-- Defaults are in ns.DEFAULT_PROFILE (Core.lua).
local PROFILE_CHECKBOXES = {
    { setting = "closeInCombat",       labelKey = "SETTING_CLOSE_IN_COMBAT" },
    { setting = "showItemLevel",       labelKey = "SETTING_SHOW_ITEM_LEVEL" },
    { setting = "showBagIcon",         labelKey = "SETTING_SHOW_BAG_ICON" },
    { setting = "highlightBagOnHover", labelKey = "SETTING_BAG_HOVER_HIGHLIGHT" },
    { setting = "showSubheadings",     labelKey = "SETTING_SUBHEADINGS" },
}
local checkboxBySetting = {}
local navBindingOwner
local focusIndex = 1
local isControllerNavActive = false

---------------------------------------------------------------------------
-- Refresh the controls from the active profile
---------------------------------------------------------------------------
local function RefreshPanel()
    if not panel then return end
    characterProfileCheckbox:SetChecked(ns.characterDB.useCharacterProfile and true or false)
    local profile = ns.GetActiveProfile()
    for setting, checkbox in pairs(checkboxBySetting) do
        checkbox:SetChecked(profile[setting] and true or false)
    end
    for action, bindingButton in pairs(bindingButtonByAction) do
        bindingButton:SetText(ns.GetKeyDisplayName(profile.bindings[action]))
    end
end

local function OnSettingsChanged()
    RefreshPanel()
    if ns.IsShown() then
        ns.Refresh()
        ns.ApplyBindings()
    end
end

---------------------------------------------------------------------------
-- Button capture
---------------------------------------------------------------------------
local captureAction, captureStartTime = nil, 0

local function StopCapture()
    captureAction = nil
    ns.isCapturingBinding = false
    captureOverlay:Hide()
    ns.ApplyBindings()
    if isControllerNavActive then ns.SettingsTakeControllerNav() end
end

local function AssignCapturedKey(key)
    if not captureAction then return end
    if GetTime() - captureStartTime < CAPTURE_START_IGNORE_SECONDS then return end
    local bindings = ns.GetActiveProfile().bindings
    local previousKey = bindings[captureAction]
    -- If another action uses this button, give that action the old button.
    for action, boundKey in pairs(bindings) do
        if action ~= captureAction and boundKey == key then bindings[action] = previousKey end
    end
    bindings[captureAction] = key
    StopCapture()
    OnSettingsChanged()
end

local function StartCapture(action)
    if InCombatLockdown() then return end
    captureAction = action
    captureStartTime = GetTime()
    ns.isCapturingBinding = true
    if navBindingOwner then ClearOverrideBindings(navBindingOwner) end
    ns.ReleaseBindings()
    captureOverlay.text:SetText(L.SETTING_PRESS_BUTTON_FORMAT:format(L["ACTION_" .. action]))
    captureOverlay:Show()
end

---------------------------------------------------------------------------
-- Controller navigation on this page
---------------------------------------------------------------------------
local function UpdateFocus()
    local focusedControl = focusOrder[focusIndex]
    if not (isControllerNavActive and focusedControl and focusedControl:IsVisible()) then
        focusGlow:Hide()
        return
    end
    focusGlow:ClearAllPoints()
    focusGlow:SetPoint("TOPLEFT", focusedControl, "TOPLEFT", -FOCUS_GLOW_OUTSET_X, UI.FOCUS_GLOW_OUTSET)
    focusGlow:SetPoint("BOTTOMRIGHT", focusedControl.focusGlowRightAnchor or focusedControl, "BOTTOMRIGHT",
        FOCUS_GLOW_OUTSET_X, -UI.FOCUS_GLOW_OUTSET)
    focusGlow:Show()
end

local function MoveFocus(direction)
    focusIndex = ((focusIndex - 1 + direction) % #focusOrder) + 1
    UpdateFocus()
end

local function ActivateFocusedControl()
    local focusedControl = focusOrder[focusIndex]
    if focusedControl then focusedControl:Click() end
end

local NAV_BUTTONS = {
    { frameName = ns.FRAME_NAME.SETTINGS_NAV_UP, onClick = function() MoveFocus(MOVE_UP) end },
    { frameName = ns.FRAME_NAME.SETTINGS_NAV_DOWN, onClick = function() MoveFocus(MOVE_DOWN) end },
    { frameName = ns.FRAME_NAME.SETTINGS_NAV_SELECT, onClick = ActivateFocusedControl },
    { frameName = ns.FRAME_NAME.SETTINGS_NAV_BACK, onClick = function() ns.SettingsReleaseNav() end },
}

function ns.SettingsTakeControllerNav()
    if InCombatLockdown() or not ns.IsGamepadUIEnabled() or not panel:IsVisible() then return end
    isControllerNavActive = true
    ClearOverrideBindings(navBindingOwner)
    local bindings = ns.GetActiveProfile().bindings
    local function BindNavKey(key, frameName)
        if key and key ~= "" then SetOverrideBindingClick(navBindingOwner, true, key, frameName) end
    end
    BindNavKey(bindings.previousRow or FALLBACK_NAV_KEY.UP, ns.FRAME_NAME.SETTINGS_NAV_UP)
    BindNavKey(bindings.nextRow or FALLBACK_NAV_KEY.DOWN, ns.FRAME_NAME.SETTINGS_NAV_DOWN)
    BindNavKey(bindings.use or FALLBACK_NAV_KEY.SELECT, ns.FRAME_NAME.SETTINGS_NAV_SELECT)
    BindNavKey(bindings.close or FALLBACK_NAV_KEY.BACK, ns.FRAME_NAME.SETTINGS_NAV_BACK)
    gamepadHintText:Show()
    UpdateFocus()
end

function ns.SettingsReleaseNav()
    isControllerNavActive = false
    if navBindingOwner and not InCombatLockdown() then ClearOverrideBindings(navBindingOwner) end
    if gamepadHintText then gamepadHintText:Hide() end
    if focusGlow then focusGlow:Hide() end
end

---------------------------------------------------------------------------
-- Create
---------------------------------------------------------------------------
local function CreateCheckbox(labelText, onClick)
    local checkbox = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    checkbox:SetSize(CHECKBOX_SIZE, CHECKBOX_SIZE)
    local label = checkbox.Text or checkbox.text
    if not label then
        label = checkbox:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("LEFT", checkbox, "RIGHT", CHECKBOX_LABEL_GAP, 0)
    end
    label:SetText(labelText)
    checkbox.focusGlowRightAnchor = label
    checkbox:SetScript("OnClick", function(self) onClick(self:GetChecked() and true or false) end)
    return checkbox
end

-- [login] The checkboxes; returns the last one (the next section anchors to it).
local function CreateCheckboxes(title)
    characterProfileCheckbox = CreateCheckbox(L.SETTING_CHARACTER_PROFILE, function(isChecked)
        ns.SetUseCharacterProfile(isChecked)
        OnSettingsChanged()
    end)
    characterProfileCheckbox:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -SECTION_SPACING)
    focusOrder = { characterProfileCheckbox }
    local previousControl = characterProfileCheckbox
    for _, checkboxInfo in ipairs(PROFILE_CHECKBOXES) do
        local setting = checkboxInfo.setting
        local checkbox = CreateCheckbox(L[checkboxInfo.labelKey], function(isChecked)
            ns.GetActiveProfile()[setting] = isChecked
            OnSettingsChanged()
        end)
        checkbox:SetPoint("TOPLEFT", previousControl, "BOTTOMLEFT", 0, -CHECKBOX_SPACING)
        checkboxBySetting[setting] = checkbox
        focusOrder[#focusOrder + 1] = checkbox
        previousControl = checkbox
    end
    return previousControl
end

-- [login] The controller button rows and the reset button.
local function CreateBindingControls(previousControl)
    local header = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header:SetPoint("TOPLEFT", previousControl, "BOTTOMLEFT", 0, -HEADER_SPACING)
    header:SetText(L.SETTING_CONTROLLER_BUTTONS)

    local previousLabel = header
    for _, action in ipairs(ns.BINDABLE_ACTIONS) do
        local label = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("TOPLEFT", previousLabel, "BOTTOMLEFT", 0, -BINDING_ROW_SPACING)
        label:SetWidth(BINDING_LABEL_WIDTH)
        label:SetJustifyH("LEFT")
        label:SetText(L["ACTION_" .. action])
        local bindingButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        bindingButton:SetSize(BINDING_BUTTON_WIDTH, BINDING_BUTTON_HEIGHT)
        bindingButton:SetPoint("LEFT", label, "RIGHT", BINDING_BUTTON_GAP, 0)
        bindingButton:SetScript("OnClick", function() StartCapture(action) end)
        bindingButtonByAction[action] = bindingButton
        focusOrder[#focusOrder + 1] = bindingButton
        previousLabel = label
    end

    resetButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    resetButton:SetSize(RESET_BUTTON_WIDTH, UI.BUTTON_HEIGHT)
    resetButton:SetPoint("TOPLEFT", previousLabel, "BOTTOMLEFT", 0, -HEADER_SPACING)
    resetButton:SetText(L.SETTING_RESET_BUTTONS)
    resetButton:SetScript("OnClick", function()
        ns.ResetBindingsToDefault()
        OnSettingsChanged()
    end)
    focusOrder[#focusOrder + 1] = resetButton

    gamepadHintText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    gamepadHintText:SetPoint("TOPLEFT", resetButton, "BOTTOMLEFT", 0, -SECTION_SPACING)
    -- "D-pad: move   A: select   B: return to the game settings". The page's
    -- own navigation uses these fallback buttons when an action is unbound.
    gamepadHintText:SetText(table.concat({
        L.KEY_ACTION_FORMAT:format(L.HINT_DIRECTIONAL_PAD, L.SETTINGS_HINT_MOVE),
        L.KEY_ACTION_FORMAT:format(ns.GetKeyDisplayName(FALLBACK_NAV_KEY.SELECT), L.SETTINGS_HINT_SELECT),
        L.KEY_ACTION_FORMAT:format(ns.GetKeyDisplayName(FALLBACK_NAV_KEY.BACK), L.SETTINGS_HINT_BACK),
    }, L.SETTINGS_HINT_SEPARATOR))
    gamepadHintText:Hide()
end

-- [login] Capture overlay: catches the next keyboard key or controller button.
local function CreateCaptureOverlay()
    captureOverlay = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    captureOverlay:SetAllPoints(panel)
    captureOverlay:SetFrameLevel(panel:GetFrameLevel() + CAPTURE_FRAME_LEVEL_OFFSET)
    captureOverlay:EnableMouse(true)
    captureOverlay:SetBackdrop({ bgFile = UI.TEXTURE.TOOLTIP_BACKGROUND })
    captureOverlay:SetBackdropColor(UI.UnpackColor(UI.COLOR_BLACK, CAPTURE_BACKGROUND_ALPHA))
    captureOverlay.text = captureOverlay:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    captureOverlay.text:SetPoint("CENTER")
    captureOverlay.text:SetWidth(CAPTURE_TEXT_WIDTH)
    captureOverlay:EnableKeyboard(true)
    if captureOverlay.SetPropagateKeyboardInput then captureOverlay:SetPropagateKeyboardInput(false) end
    if captureOverlay.EnableGamePadButton then pcall(captureOverlay.EnableGamePadButton, captureOverlay, true) end
    captureOverlay:SetScript("OnKeyDown", function(_, key)
        if key == ESCAPE_KEY then StopCapture() return end
        if MODIFIER_KEYS[key] then return end
        AssignCapturedKey(key)
    end)
    captureOverlay:SetScript("OnGamePadButtonDown", function(_, gamepadButton) AssignCapturedKey(gamepadButton) end)
    captureOverlay:SetScript("OnMouseDown", function() StopCapture() end)
    captureOverlay:Hide()
end

function ns.CreateSettings()
    panel = CreateFrame("Frame", ns.FRAME_NAME.SETTINGS_PANEL)
    panel.name = L.SETTINGS_TITLE

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", PAGE_PADDING, -PAGE_PADDING)
    title:SetText(L.SETTINGS_TITLE)

    local lastCheckbox = CreateCheckboxes(title)
    CreateBindingControls(lastCheckbox)

    focusGlow = UI.CreateHighlight(panel, "BACKGROUND", 0, UI.COLOR_GOLD, UI.FOCUS_GLOW_ALPHA)
    focusGlow:Hide()

    CreateCaptureOverlay()

    navBindingOwner = CreateFrame("Frame", ns.FRAME_NAME.SETTINGS_BINDING_OWNER, UIParent)
    for _, navButtonInfo in ipairs(NAV_BUTTONS) do
        local navButton = CreateFrame("Button", navButtonInfo.frameName, UIParent)
        navButton:RegisterForClicks("AnyDown")
        navButton:SetScript("OnClick", navButtonInfo.onClick)
    end

    panel:SetScript("OnShow", function()
        RefreshPanel()
        focusIndex = 1
        ns.SettingsTakeControllerNav()
    end)
    panel:SetScript("OnHide", function()
        if captureAction then StopCapture() end
        ns.SettingsReleaseNav()
    end)

    -- Register with the game settings.
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, L.SETTINGS_TITLE)
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end

    ns.OnEvent("PLAYER_REGEN_DISABLED", function()
        if captureAction then StopCapture() end
        ns.SettingsReleaseNav()
    end)
end
