-- briochieControllerFriendlyBags: small widget helpers shared by the UI files
-- (glows, pulses, colors). All of them only make or change textures, so
-- they are allowed in combat.
local _, ns = ...
local UI = ns.UI

-- Colors used across the window, as { r, g, b }.
UI.COLOR_GOLD = { 1, 0.82, 0 }            -- Blizzard's gold: selection, headers, focus glows
UI.COLOR_GLOW = { 1, 0.85, 0.2 }          -- new item glows (rows, tabs) and the bag-hover glow
UI.COLOR_BORDER = { 0.45, 0.45, 0.45 }    -- row border when not selected
UI.COLOR_WHITE = { 1, 1, 1 }
UI.COLOR_BLACK = { 0, 0, 0 }
UI.COLOR_DISABLED_TEXT = { 0.5, 0.5, 0.5 }    -- a locked item's name
UI.COLOR_ROW_BACKGROUND = { 0.06, 0.06, 0.06 }
UI.COLOR_HINT_TEXT = { 0.6, 0.6, 0.6 }

-- [combat-safe] r, g, b, a of a color, for SetVertexColor and similar.
function UI.UnpackColor(color, alpha)
    return color[1], color[2], color[3], alpha or 1
end

-- [combat-safe] A soft highlight bar (the quest title highlight, added):
-- used for the selected row, row hover, new item glow on the name box, and
-- the search box and settings focus glows. The caller places it.
function UI.CreateHighlight(parent, drawLayer, subLevel, color, alpha)
    local texture = parent:CreateTexture(nil, drawLayer, nil, subLevel)
    texture:SetTexture(UI.TEXTURE.HIGHLIGHT_BAR)
    texture:SetBlendMode("ADD")
    texture:SetVertexColor(UI.UnpackColor(color, alpha))
    return texture
end

-- [combat-safe] A looping fade (pulse) for a texture, from fully shown to
-- lowestAlpha and back. Returns the animation group; start and stop it with
-- UI.SetPulsing.
function UI.CreatePulse(texture, lowestAlpha, durationSeconds)
    local animationGroup = texture:CreateAnimationGroup()
    animationGroup:SetLooping("BOUNCE")
    local fadeAnimation = animationGroup:CreateAnimation("Alpha")
    fadeAnimation:SetFromAlpha(1)
    fadeAnimation:SetToAlpha(lowestAlpha)
    fadeAnimation:SetDuration(durationSeconds)
    fadeAnimation:SetSmoothing("IN_OUT")
    return animationGroup
end

-- [combat-safe] Show a texture and play its pulse, or hide it and stop.
function UI.SetPulsing(texture, animationGroup, isPulsing)
    texture:SetShown(isPulsing)
    if isPulsing then
        if not animationGroup:IsPlaying() then animationGroup:Play() end
    elseif animationGroup:IsPlaying() then
        animationGroup:Stop()
    end
end

-- [combat-safe] Hide the game tooltip if this frame owns it.
function UI.HideTooltipIfOwner(owner)
    if GameTooltip:GetOwner() == owner then GameTooltip:Hide() end
end

-- Play a game sound by its SOUNDKIT name, if this client has it.
function UI.PlaySoundKit(soundKitName)
    if SOUNDKIT and SOUNDKIT[soundKitName] then PlaySound(SOUNDKIT[soundKitName]) end
end
