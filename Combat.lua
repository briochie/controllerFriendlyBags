-- briochieControllerFriendlyBags: combat (what changes when combat starts and ends)
--
-- The list is every slot in bag order, and tabs are filters over it.
-- Rows are secure buttons, so in combat the lists cannot change: no row can
-- be added, removed, shown, hidden or moved by addon code. So, just before
-- combat starts (PLAYER_REGEN_DISABLED comes before the combat lock):
-- * the New Items tab shows (if there is an empty slot) and gets the combat
--   buffer: a hidden row for each empty slot under "Picked up in combat"
--   (Data/Lists.lua, opts.combat). A row shows when an item lands in its
--   slot, so loot is easy to find in combat;
-- * the tab strip stays as it is until combat ends (tab buttons cannot be
--   shown or hidden in combat);
-- * the search is cleared and the search box disabled.
-- A slot that empties in combat shows a faint "Empty" row in its place; if
-- an item lands there later, the row shows that item. A Cleanup in combat
-- moves items between slots; the rows follow their slots until combat ends.
-- During combat the rows update in place from their slots (ns.UpdateSlotsLive).
-- When combat ends, the normal lists come back.
local _, ns = ...
local UI = ns.UI
local state = ns.state
local shouldReopenAfterCombat   -- the window closed for combat ("close in combat" setting)

-- [combat-safe] Update every slot entry from what is in its slot now: an
-- item swapped in, an item landing in an empty slot, a slot emptied, a new
-- stack size. Entries are shared by all tabs, so every list follows. The
-- rows keep their places until combat ends. With skipRowUpdate, the caller
-- updates the rows itself.
function ns.UpdateSlotsLive(skipRowUpdate)
    local hasChanged = false
    for _, entry in ipairs(state.allSlots) do
        local itemInfo = C_Container.GetContainerItemInfo(entry.bag, entry.slot)
        if itemInfo and itemInfo.itemID then
            if entry.isEmpty or itemInfo.itemID ~= entry.itemID or itemInfo.hyperlink ~= entry.link then
                local wasEmpty = entry.isEmpty
                ns.FillEntry(entry, itemInfo)
                -- Loot landing in an empty slot is new (glows); a swap is not.
                entry.isNew = wasEmpty and not ns.WasUnequipped(entry.itemID) or false
                hasChanged = true
            elseif (itemInfo.stackCount or 1) ~= entry.count then
                entry.count = itemInfo.stackCount or 1
                hasChanged = true
            end
        elseif not entry.isEmpty then
            ns.ClearEntry(entry)
            hasChanged = true
        end
    end
    if hasChanged then
        -- The filled entries, for the tab counts.
        local filledSlots = {}
        for _, entry in ipairs(state.allSlots) do
            if not entry.isEmpty then filledSlots[#filledSlots + 1] = entry end
        end
        state.filledSlots = filledSlots
        UI.CountTabItems()
        ns.RefreshTabVisuals()
        ns.UpdateSpecialBags()
    end
    if not skipRowUpdate then ns.UpdateRows() end
    return hasChanged
end

-- [ooc] Just before combat starts: rebuild the tabs and lists with the
-- combat buffer, so the window is ready whether it is open now or opens
-- during combat.
function ns.PrepareForCombat()
    if not UI.frame then return end
    if state.searchText ~= "" then ns.ClearSearch() end
    ns.SetSearchEnabled(false)
    state.hasCombatBuffer = true
    ns.Refresh()
end

-- [ooc] Combat starts with the window open: give the controller back to the game.
function ns.EnterCombatView()
    ns.ClosePopup()
    ns.ClearSearchFocus()
    ns.isGamepadCompareOn = false
    UI.HideTooltipIfOwner(UI.frame)
    ns.ReleaseBindings()
    ns.NavUnregister()
end

-- [ooc] Combat ends: back to the normal lists, and take the controller
-- again if the window is still open.
function ns.LeaveCombatView()
    state.hasCombatBuffer = false
    ns.SetSearchEnabled(true)
    if not ns.IsShown() then
        ns.NavUnregister()
        ns.UpdateCleanupButton()
        return
    end
    ns.Refresh()
    ns.NavRegister()
    ns.ApplyBindings()
end

-- Combat starts (this event comes just before the combat lock).
ns.OnEvent("PLAYER_REGEN_DISABLED", function()
    ns.StopRepeat()
    ns.SetCloseOnEscape(false)
    ns.PrepareForCombat()
    if ns.IsShown() then
        if ns.GetActiveProfile().closeInCombat then
            shouldReopenAfterCombat = true
            ns.Close(true)
        else
            ns.EnterCombatView()
        end
    end
end)

-- Combat ends (this event comes just after the combat lock is lifted).
ns.OnEvent("PLAYER_REGEN_ENABLED", function()
    ns.SetCloseOnEscape(true)
    ns.SyncBagKeys()
    ns.HideBlizzardBags()
    local wasClosedForCombat = shouldReopenAfterCombat
    shouldReopenAfterCombat = false
    -- If the player opened the window again during combat, it is already
    -- shown: treat it like a window that stayed open.
    if wasClosedForCombat and not ns.IsShown() then
        state.hasCombatBuffer = false
        ns.SetSearchEnabled(true)
        ns.Open()
    else
        ns.LeaveCombatView()
    end
end)
