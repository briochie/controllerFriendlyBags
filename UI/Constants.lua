-- briochieControllerFriendlyBags: shared sizes, textures and atlases for the bag window
local addonName, ns = ...

-- Private table shared by the UI files (widgets, constants, internal functions).
ns.UI = ns.UI or {}
local UI = ns.UI

local function Round(value)
    return math.floor(value + 0.5)
end

---------------------------------------------------------------------------
-- Textures and atlases
---------------------------------------------------------------------------
UI.MEDIA_PATH = "Interface\\AddOns\\" .. addonName .. "\\Media\\"

UI.TEXTURE = {
    HIGHLIGHT_BAR        = "Interface\\QuestFrame\\UI-QuestTitleHighlight",
    ARROW_UP             = "Interface\\Buttons\\Arrow-Up-Up",
    ARROW_UP_PUSHED      = "Interface\\Buttons\\Arrow-Up-Down",
    ARROW_DOWN           = "Interface\\Buttons\\Arrow-Down-Up",
    ARROW_DOWN_PUSHED    = "Interface\\Buttons\\Arrow-Down-Down",
    BUTTON_HIGHLIGHT     = "Interface\\Buttons\\UI-Common-MouseHilight",
    SQUARE_HIGHLIGHT     = "Interface\\Buttons\\ButtonHilight-Square",
    ICON_BORDER          = "Interface\\Common\\WhiteIconFrame",
    QUEST_ICON           = "Interface\\GossipFrame\\AvailableQuestIcon",
    TOOLTIP_BACKGROUND   = "Interface\\Tooltips\\UI-Tooltip-Background",
    TOOLTIP_BORDER       = "Interface\\Tooltips\\UI-Tooltip-Border",
    NEW_ITEM_GLOW        = "Interface\\Buttons\\CheckButtonHilight",
    ACTION_BUTTON_BORDER = "Interface\\Buttons\\UI-ActionButton-Border",
    DIVIDER              = "Interface\\Common\\UI-TooltipDivider-Transparent",
    SUBHEADING_DIVIDER   = "Interface\\Common\\UI-TooltipDivider-Transparent",   -- same file as DIVIDER; the Tooltips folder has no such texture
    CLOSE_BUTTON         = "Interface\\Buttons\\UI-Panel-MinimizeButton-Up",
    CLOSE_BUTTON_HIGHLIGHT = "Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight",
    TAB_FADE_TOP         = UI.MEDIA_PATH .. "TabFadeTop",
    TAB_FADE_BOTTOM      = UI.MEDIA_PATH .. "TabFadeBottom",
}

UI.ATLAS = {
    SIDE_TAB              = "common-sidetab",
    SIDE_TAB_MASK         = "common-sidetab-mask",
    SIDE_TAB_SELECTED     = "common-sidetab-selected",
    SIDE_TAB_HOVER        = "common-sidetab-hover",
    CLEANUP_BUTTON        = "bags-button-autosort-up",
    CLEANUP_BUTTON_PUSHED = "bags-button-autosort-down",
    LEGEND_BACKGROUND     = "gamepad-footer-slot-bg",
    LEGEND_BORDER         = "gamepad-footer-slot-frameneutral",
}

-- Icon edges cropped by 1/32 on each side (Blizzard's fillToInterior icons).
UI.ICON_CROP = 1 / 32

---------------------------------------------------------------------------
-- Tab flyout
---------------------------------------------------------------------------
-- Flyout tabs are drawn like Blizzard's LargeSideTabButtonTemplate (the
-- side tabs of the professions, character and bank windows): the side tab
-- atlas as the frame, the icon filling the inside (edges cropped) under the
-- rounded mask, the "selected" atlas for the current tab and the "hover"
-- atlas on mouse over. Values from Blizzard's Forever UI
-- (SidePanelTabButtonMixin). Blizzard's art faces right (tabs on the right
-- side of a window); ours are on the left, so the art is mirrored.
-- Everything is scaled by TAB_SCALE; the gap between tabs stays, so the
-- tabs still touch.
local TAB_SCALE = 0.8
local BLIZZARD_SIDE_TAB_EMPTY_HEIGHT = 5   -- empty space at the bottom of the side tab atlas
local BLIZZARD_SIDE_TAB_ICON_SIZE = 50
local BLIZZARD_SIDE_TAB_ICON_OFFSET_X = 3  -- icon offset toward the window
local BLIZZARD_SIDE_TAB_END_SPACE = 20     -- space above the first and below the last tab
local TAB_GAP = 2                          -- space between two tabs

local SIDE_TAB_ATLAS_INFO = C_Texture.GetAtlasInfo(UI.ATLAS.SIDE_TAB)
UI.TAB_SCALE = TAB_SCALE
UI.TAB_WIDTH = Round(SIDE_TAB_ATLAS_INFO.width * TAB_SCALE)
UI.TAB_HEIGHT = Round((SIDE_TAB_ATLAS_INFO.height - BLIZZARD_SIDE_TAB_EMPTY_HEIGHT) * TAB_SCALE)
UI.TAB_SPACING = UI.TAB_HEIGHT + TAB_GAP                 -- from the top of one tab to the next
UI.TAB_ICON_SIZE = Round(BLIZZARD_SIDE_TAB_ICON_SIZE * TAB_SCALE)
UI.TAB_ICON_OFFSET_X = BLIZZARD_SIDE_TAB_ICON_OFFSET_X * TAB_SCALE
-- Empty space above the first tab (and below the last one). It is also the
-- height of the edge fade bands.
UI.TAB_STRIP_END_SPACE = Round(BLIZZARD_SIDE_TAB_END_SPACE * TAB_SCALE)
-- The tabs sit TAB_STRIP_PADDING px from each side of the flyout, and the
-- flyout overlaps the window border by the same amount.
UI.TAB_STRIP_PADDING = 4
UI.TAB_STRIP_WIDTH = UI.TAB_WIDTH + 2 * UI.TAB_STRIP_PADDING
-- Tab center, measured from the flyout center (tabs sit at its right edge).
UI.TAB_CENTER_OFFSET_X = UI.TAB_STRIP_WIDTH / 2 - UI.TAB_STRIP_PADDING - UI.TAB_WIDTH / 2
-- Flyout top and bottom, from the window's top and bottom (below the portrait).
UI.TAB_STRIP_TOP_OFFSET = 80
UI.TAB_STRIP_BOTTOM_OFFSET = 40
UI.TAB_ARROW_SIZE = 20

---------------------------------------------------------------------------
-- Item rows
---------------------------------------------------------------------------
UI.ROW_HEIGHT = 40
UI.ROW_SPACING = 3
UI.ROW_COUNT = 10
-- Alpha below which a row counts as hidden (combat buffer rows): no hover,
-- tooltip or selection.
UI.HIDDEN_ROW_ALPHA = 0.5
-- Highlight bars are inset this much from the row's name box.
UI.HIGHLIGHT_INSET = 3
-- Stack counts and tab counts sit this far from the icon corner.
UI.COUNT_TEXT_INSET = 2

---------------------------------------------------------------------------
-- Window layout (px)
---------------------------------------------------------------------------
-- The inset is the dark list background; the list area sits inside it,
-- under the tab header.
-- Inset from the window edges.
UI.INSET_TOP = 62
UI.INSET_BOTTOM = 28
UI.INSET_SIDE = 8
UI.LIST_AREA_TOP = 52                     -- list area from the inset top (header + divider)
UI.LIST_AREA_LEFT = 8
UI.LIST_AREA_RIGHT = 22                   -- room for the scroll bar
UI.LIST_AREA_BOTTOM = 8
-- Space above and below the rows. The window height fits the rows exactly,
-- so there is no empty space under the last row.
local LIST_MARGIN_TOP = UI.INSET_TOP + UI.LIST_AREA_TOP
local LIST_MARGIN_BOTTOM = UI.INSET_BOTTOM + UI.LIST_AREA_BOTTOM
UI.WINDOW_WIDTH = 620
UI.WINDOW_HEIGHT = LIST_MARGIN_TOP + UI.ROW_COUNT * (UI.ROW_HEIGHT + UI.ROW_SPACING) - UI.ROW_SPACING
    + LIST_MARGIN_BOTTOM

-- Banner items (search box, Cleanup button, slot counts) sit this far below
-- the banner's vertical middle.
UI.BANNER_ITEM_OFFSET_Y = -5
-- Gold focus glow (search box, Cleanup button, settings controls).
UI.FOCUS_GLOW_ALPHA = 0.6
UI.FOCUS_GLOW_OUTSET = 4
-- Standard button height (popups and settings).
UI.BUTTON_HEIGHT = 24
