-- briochieControllerFriendlyBags: replace the Blizzard bags
-- The Blizzard bag frames go into a hidden parent. Post-hooks on the bag
-- functions open and close the addon window instead. Blizzard's code runs
-- without changes, so this does not taint it.
local _, ns = ...

local BLIZZARD_BAG_FRAME_PREFIX = "ContainerFrame"   -- .. frame number
local CONTAINER_FRAME_COUNT = NUM_CONTAINER_FRAMES or 13
local GAMEPAD_KEY_PREFIX = "PAD"          -- every gamepad binding key starts with this
-- Binding actions of the keyboard bag keys.
local BAG_BINDING_ACTIONS = { "OPENALLBAGS", "TOGGLEBACKPACK", "TOGGLEBAG1", "TOGGLEBAG2", "TOGGLEBAG3", "TOGGLEBAG4" }
local KEYRING_BINDING_ACTION = "TOGGLEKEYRING"
-- Setting override bindings also fires UPDATE_BINDINGS: ignore it for this
-- many seconds after our own sync, and sync this long after a real change.
local OWN_SYNC_IGNORE_SECONDS = 1
local BINDING_SYNC_DELAY_SECONDS = 0.1
local NEXT_FRAME = 0

local hiddenParent = CreateFrame("Frame")
hiddenParent:Hide()
local originalParentByFrame = {}
local isHidingBlizzardFrame = false

-- The combined bag frame and the frames for the backpack and the equipped
-- bags (ContainerFrame1 to ContainerFrame5, or 6 with a reagent bag slot).
-- Bank bags use higher frame numbers, so the Blizzard bank still works.
local function GetBlizzardBagFrames()
    local bagFrames = {}
    if ContainerFrameCombinedBags then bagFrames[#bagFrames + 1] = ContainerFrameCombinedBags end
    -- One frame per bag: bag IDs 0 to the last bag are frames 1 to last + 1.
    for frameNumber = 1, ns.GetLastEquippedBagID() + 1 do
        local bagFrame = _G[BLIZZARD_BAG_FRAME_PREFIX .. frameNumber]
        if bagFrame then bagFrames[#bagFrames + 1] = bagFrame end
    end
    return bagFrames
end

-- Hide a Blizzard bag frame without the close hook closing our window.
local function HideBlizzardFrame(bagFrame)
    isHidingBlizzardFrame = true
    bagFrame:Hide()
    isHidingBlizzardFrame = false
end

-- Put the Blizzard bag frames in the hidden parent and close any that are open.
function ns.HideBlizzardBags()
    if InCombatLockdown() then return end
    for _, bagFrame in ipairs(GetBlizzardBagFrames()) do
        if not originalParentByFrame[bagFrame] then
            originalParentByFrame[bagFrame] = bagFrame:GetParent() or UIParent
            bagFrame:SetParent(hiddenParent)
        end
        if bagFrame:IsShown() then HideBlizzardFrame(bagFrame) end
    end
end

local function OnOpenRequest()
    if InCombatLockdown() then return end
    ns.HideBlizzardBags()
    if not ns.IsShown() then ns.Open() end
end

local function OnToggleRequest()
    if InCombatLockdown() then return end
    ns.HideBlizzardBags()
    local now = GetTime()
    -- One button press can call several bag functions in the same frame.
    if ns.windowOpenedAt == now or ns.windowClosedAt == now then return end
    ns.Toggle()
end

local function OnCloseRequest()
    if isHidingBlizzardFrame or InCombatLockdown() then return end
    if ns.windowOpenedAt == GetTime() then return end
    if ns.IsShown() then ns.Close() end
end

-- Keyboard bag keys: bind them to the secure toggle button, so they open
-- and close the window in combat too. Controller buttons are left alone
-- (the Gamepad UI opens the bags through the hooks below).
local bagKeyOwner = CreateFrame("Frame", ns.FRAME_NAME.BAG_KEY_OWNER, UIParent)
local lastBagKeySyncTime = 0

-- Bind the keyboard keys of a binding action to a button.
local function BindKeyboardKeys(bindingAction, buttonName)
    for _, key in ipairs({ GetBindingKey(bindingAction) }) do
        if key and not key:find(GAMEPAD_KEY_PREFIX) then
            SetOverrideBindingClick(bagKeyOwner, false, key, buttonName)
        end
    end
end

function ns.SyncBagKeys()
    if InCombatLockdown() then return end
    lastBagKeySyncTime = GetTime()
    ClearOverrideBindings(bagKeyOwner)
    for _, bindingAction in ipairs(BAG_BINDING_ACTIONS) do
        BindKeyboardKeys(bindingAction, ns.FRAME_NAME.TOGGLE)
    end
    -- Keyring hotkey: open the window on the Keyring tab.
    BindKeyboardKeys(KEYRING_BINDING_ACTION, ns.FRAME_NAME.KEYRING_TOGGLE)
end

-- Close the Blizzard keyring window if it opened.
local function HideBlizzardKeyring()
    if InCombatLockdown() then return end
    local keyringBagID = ns.GetKeyringBagID()
    if not keyringBagID then return end
    for frameNumber = 1, CONTAINER_FRAME_COUNT do
        local bagFrame = _G[BLIZZARD_BAG_FRAME_PREFIX .. frameNumber]
        if bagFrame and bagFrame:IsShown() and bagFrame.GetID and bagFrame:GetID() == keyringBagID then
            HideBlizzardFrame(bagFrame)
        end
    end
end

function ns.InstallBagHooks()
    ns.HideBlizzardBags()
    ns.SyncBagKeys()
    ns.OnEvent("UPDATE_BINDINGS", function()
        if InCombatLockdown() or GetTime() - lastBagKeySyncTime < OWN_SYNC_IGNORE_SECONDS then return end
        C_Timer.After(BINDING_SYNC_DELAY_SECONDS, ns.SyncBagKeys)
    end)
    hooksecurefunc("OpenAllBags", OnOpenRequest)
    if OpenBackpack then hooksecurefunc("OpenBackpack", OnOpenRequest) end
    hooksecurefunc("ToggleAllBags", OnToggleRequest)
    if ToggleBackpack then hooksecurefunc("ToggleBackpack", OnToggleRequest) end
    if ToggleBag then
        hooksecurefunc("ToggleBag", function(bagID)
            if type(bagID) == "number" and bagID >= ns.BACKPACK_BAG_ID and bagID <= ns.GetLastEquippedBagID() then
                OnToggleRequest()
            end
        end)
    end
    if CloseAllBags then hooksecurefunc("CloseAllBags", OnCloseRequest) end
    if CloseBackpack then hooksecurefunc("CloseBackpack", OnCloseRequest) end
    -- Keyring button on the bag bar: open the window on the Keyring tab.
    if ToggleKeyRing then
        hooksecurefunc("ToggleKeyRing", function()
            if InCombatLockdown() then return end
            HideBlizzardKeyring()
            ns.ToggleKeyringTab()
        end)
    end

    -- Blizzard can show its bag frames in other ways. Keep them hidden.
    for _, bagFrame in ipairs(GetBlizzardBagFrames()) do
        bagFrame:HookScript("OnShow", function()
            if not InCombatLockdown() then C_Timer.After(NEXT_FRAME, ns.HideBlizzardBags) end
        end)
    end
end
