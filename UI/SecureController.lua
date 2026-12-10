-- briochieControllerFriendlyBags: the secure controller and all secure snippets
--
-- Why this file exists
-- --------------------
-- Using an item is a protected action: only Blizzard's secure code may do
-- it. The item rows are secure action buttons ("use the item in bag B,
-- slot S"). In combat the game locks secure frames: addon code cannot change
-- their attributes, or show, hide or move them. Only secure snippets
-- (restricted Lua, stored as strings and run by Blizzard's secure handler
-- templates) may change them in combat, and only when the player clicks or
-- scrolls. Snippets run in a sandbox with no access to the bags.
--
-- So the design is:
-- * Out of combat, normal addon code writes each tab's list to the
--   controller as attributes (WriteAttributes).
-- * A snippet ("render") gives each row its bag slot from those attributes
--   and shows or hides the rows. Tab clicks, the mouse wheel, the tab
--   arrows, the close button and the keyboard bag keys run snippets too, so
--   they all work in combat.
-- * Snippets cannot call addon code. After a snippet changes something, it
--   increases a "signal attribute" ("rendered", "tablayout"). The
--   controller's OnAttributeChanged hook sees that and runs the normal addon
--   code that updates the look (ns.OnRendered, UI.OnTabLayout). Changing the
--   look (icons, text, colors, alpha) is allowed in combat.
-- * There is one list of slots in bag order, and each tab is a filter
--   over it (Data/Lists.lua). The per-tab lists are written before combat,
--   so a tab switch in combat only picks another written list.
-- * The lists cannot change in combat. Just before combat starts, the New
--   Items tab gets hidden rows for the empty slots (the combat buffer,
--   Data/Lists.lua), so items that land in them during combat have a row.
--
-- Function labels (used in the UI files and Combat.lua)
-- ------------------------------------------------------
--   [secure]       a snippet (restricted Lua string), runs in combat
--   [combat-safe]  may run in combat: it only changes looks or data, and any
--                  part that needs to be out of combat skips itself
--   [ooc]          out of combat only: it returns at once in combat, or it is
--                  only called out of combat (combat start and end events
--                  come just before and just after the combat lock)
--   [login]        runs once, when the window is created at login
--
-- Controller attribute contract
-- -----------------------------
-- Writer: "ooc" = normal addon code, out of combat only; "secure" = a
-- snippet (also in combat); "both" = either. Every attribute below is set
-- in UI.CreateController or by the first refresh before any snippet reads it.
--
--   Lists (WriteAttributes, ooc)
--     tab<N>entry<I>  list entry I of tab N: "bag slot" (e.g. "0 4"; the
--                     slot may be empty), or "-" for a subheading row (no item)
--     tab<N>count     number of entries in tab N
--     keyringtab      index of the Keyring tab, 0 if there is none
--   Layout constants (CreateController, ooc)
--     rowcount     number of row buttons (refs row1..row<rowcount>)
--     tabspacing   distance from the top of one tab to the next (px)
--     tabendspace  empty space above the first tab (px)
--     tabheight    tab height (px)
--     tabpadding   space between the tabs and the flyout's right edge (px)
--     wheelrows    rows moved per mouse wheel step
--   View state (both)
--     tab          index of the current tab
--     offset       index of the first visible list entry, minus 1
--     tabscroll    how far the tab flyout is scrolled (px)
--     tabcount     number of tabs (ooc: ns.LayoutTabs)
--     stripheight  flyout height (ooc: ns.LayoutTabs)
--   Signal attributes (secure; counters whose only job is to fire
--   OnAttributeChanged so normal addon code updates the look)
--     rendered     after "render"     -> ns.OnRendered (UI/ListView.lua)
--     tablayout    after "layouttabs" -> UI.OnTabLayout (UI/Tabs.lua)
--   Snippets stored on the controller (run with RunAttribute)
--     render       SNIPPET_RENDER
--     layouttabs   SNIPPET_TAB_LAYOUT
--
-- Frame references on the controller
--     row<I>         row button I (UI/Rows.lua)
--     tab<I>         tab button I (UI/Tabs.lua)
--     tabstrip       the tab flyout
--     tabuparrow, tabdownarrow   the flyout arrows
--
-- Row button attributes (set by "render")
--     item         "bag slot" used by the secure right-click (type2 "item"),
--                  nil for subheadings and hidden rows
--     listindex    list index the row shows (read by normal code)
-- Tab button attribute: tabindex (its index). Flyout arrow attribute:
-- direction (-1 up, 1 down).
--
-- Other secure buttons: every button that runs a snippet has a frame
-- reference "controller" to the controller, and "window" to the window
-- where needed. Popups.lua and Nav.lua have secure action buttons too;
-- they use items directly and run no snippets.
--
-- Normal Lua code names these attributes through UI.ATTRIBUTE and
-- UI.FRAME_REF below. Snippets cannot see addon tables, so they write the
-- same names as literals: keep both in sync with this contract.
local _, ns = ...
local UI = ns.UI
local state = ns.state

-- Attribute names (see the contract above).
UI.ATTRIBUTE = {
    TAB            = "tab",
    OFFSET         = "offset",
    KEYRING_TAB    = "keyringtab",
    ROW_COUNT      = "rowcount",
    TAB_SPACING    = "tabspacing",
    TAB_END_SPACE  = "tabendspace",
    TAB_HEIGHT     = "tabheight",
    TAB_PADDING    = "tabpadding",
    WHEEL_ROWS     = "wheelrows",
    TAB_SCROLL     = "tabscroll",
    TAB_COUNT      = "tabcount",
    STRIP_HEIGHT   = "stripheight",
    RENDERED       = "rendered",
    TAB_LAYOUT     = "tablayout",
    RENDER_SNIPPET = "render",
    LAYOUT_TABS_SNIPPET = "layouttabs",
    ITEM           = "item",           -- Blizzard's secure action attribute
    LIST_INDEX     = "listindex",
    TAB_INDEX      = "tabindex",
    DIRECTION      = "direction",
}
-- Frame reference names.
UI.FRAME_REF = {
    CONTROLLER     = "controller",
    WINDOW         = "window",
    TAB_STRIP      = "tabstrip",
    TAB_UP_ARROW   = "tabuparrow",
    TAB_DOWN_ARROW = "tabdownarrow",
    ROW_PREFIX     = "row",            -- .. row index
    TAB_PREFIX     = "tab",            -- .. tab index
}
-- Blizzard's secure action button attributes and values (SecureTemplates.lua).
UI.SECURE_ACTION = {
    TYPE             = "type",     -- action for any mouse button
    TYPE_LEFT_CLICK  = "type1",    -- action for the left button
    TYPE_RIGHT_CLICK = "type2",    -- action for the right button
    USE_ITEM         = "item",     -- action value: use the item in the "item" attribute
    ON_CLICK         = "_onclick", -- SecureHandlerClickTemplate snippet attribute
    USE_ON_KEY_DOWN  = "useOnKeyDown",  -- act on the key press, not the release
}
UI.MOUSE_BUTTON = { LEFT = "LeftButton", RIGHT = "RightButton" }
local ATTRIBUTE, FRAME_REF = UI.ATTRIBUTE, UI.FRAME_REF

-- List entry value of a subheading row (no item).
local SUBHEADING_ENTRY_VALUE = "-"
local LIST_ROWS_PER_WHEEL_STEP = 3

-- Attribute holding list entry entryIndex of tab tabIndex.
function UI.GetTabEntryAttribute(tabIndex, entryIndex)
    return "tab" .. tabIndex .. "entry" .. entryIndex
end

-- Attribute holding the number of entries of tab tabIndex.
function UI.GetTabCountAttribute(tabIndex)
    return "tab" .. tabIndex .. "count"
end

---------------------------------------------------------------------------
-- Snippets (restricted Lua). In a snippet, "self" is the frame that runs
-- it. Values come from attributes (see the contract above), never from
-- addon variables.
---------------------------------------------------------------------------

-- [secure] On the controller: give each row its list entry for the current
-- tab and offset, and show or hide it.
UI.SNIPPET_RENDER = [[
    local tab = self:GetAttribute("tab") or 1
    local entryCount = self:GetAttribute("tab" .. tab .. "count") or 0
    local rowCount = self:GetAttribute("rowcount")
    local maxOffset = entryCount - rowCount
    if maxOffset < 0 then maxOffset = 0 end
    local scrollOffset = self:GetAttribute("offset") or 0
    if scrollOffset > maxOffset then scrollOffset = maxOffset end
    if scrollOffset < 0 then scrollOffset = 0 end
    self:SetAttribute("offset", scrollOffset)
    for rowIndex = 1, rowCount do
        local row = self:GetFrameRef("row" .. rowIndex)
        local listIndex = scrollOffset + rowIndex
        local entryValue = self:GetAttribute("tab" .. tab .. "entry" .. listIndex)
        if entryValue then
            -- "-" is a subheading row: no item, so clicks do nothing.
            if entryValue == "-" then row:SetAttribute("item", nil) else row:SetAttribute("item", entryValue) end
            row:SetAttribute("listindex", listIndex)
            row:Show()
        else
            row:SetAttribute("item", nil)
            row:SetAttribute("listindex", nil)
            row:Hide()
        end
    end
    self:SetAttribute("rendered", (self:GetAttribute("rendered") or 0) + 1)
]]

-- [secure] On the controller: place the tabs in a column, moved up by
-- "tabscroll", and show the arrows when there are more tabs above or below.
UI.SNIPPET_TAB_LAYOUT = [[
    local tabCount = self:GetAttribute("tabcount") or 0
    local tabSpacing = self:GetAttribute("tabspacing")
    local endSpace = self:GetAttribute("tabendspace")
    local tabHeight = self:GetAttribute("tabheight")
    local stripHeight = self:GetAttribute("stripheight") or 0
    -- Same empty space below the last tab as above the first one.
    local maxScroll = endSpace + (tabCount - 1) * tabSpacing + tabHeight + endSpace - stripHeight
    if maxScroll < 0 then maxScroll = 0 end
    local scroll = self:GetAttribute("tabscroll") or 0
    if scroll > maxScroll then scroll = maxScroll end
    if scroll < 0 then scroll = 0 end
    self:SetAttribute("tabscroll", scroll)
    local tabStrip = self:GetFrameRef("tabstrip")
    local tabPadding = self:GetAttribute("tabpadding")
    for tabIndex = 1, tabCount do
        local tabButton = self:GetFrameRef("tab" .. tabIndex)
        if tabButton then
            -- Same position as GetTabTopOffset in UI/Tabs.lua.
            tabButton:ClearAllPoints()
            tabButton:SetPoint("TOPRIGHT", tabStrip, "TOPRIGHT", -tabPadding,
                -(endSpace + (tabIndex - 1) * tabSpacing - scroll))
        end
    end
    local upArrow, downArrow = self:GetFrameRef("tabuparrow"), self:GetFrameRef("tabdownarrow")
    if upArrow then if scroll > 0 then upArrow:Show() else upArrow:Hide() end end
    if downArrow then if scroll < maxScroll then downArrow:Show() else downArrow:Hide() end end
    self:SetAttribute("tablayout", (self:GetAttribute("tablayout") or 0) + 1)
]]

-- [secure] _onclick of a tab button: show that tab from the top.
-- Needs: attribute "tabindex" on the tab, frame ref "controller".
UI.SNIPPET_TAB_CLICK = [[
    local controller = self:GetFrameRef("controller")
    controller:SetAttribute("tab", self:GetAttribute("tabindex"))
    controller:SetAttribute("offset", 0)
    controller:RunAttribute("render")
]]

-- [secure] _onclick of a flyout arrow: scroll the tabs one tab up or down.
-- Needs: attribute "direction" on the arrow (-1 up, 1 down), frame ref "controller".
UI.SNIPPET_TAB_ARROW = [[
    local controller = self:GetFrameRef("controller")
    local tabSpacing = controller:GetAttribute("tabspacing")
    controller:SetAttribute("tabscroll",
        (controller:GetAttribute("tabscroll") or 0) + self:GetAttribute("direction") * tabSpacing)
    controller:RunAttribute("layouttabs")
]]

-- [secure] Wrapped OnMouseWheel of the flyout, a tab or an arrow: scroll
-- the tabs. Blizzard's wheel wrapper passes the wheel direction (1 up,
-- -1 down) in a variable named "offset" (not the list offset).
-- Needs: frame ref "controller".
UI.SNIPPET_TAB_WHEEL = [[
    local controller = self:GetFrameRef("controller")
    local wheelDirection = offset or 0
    controller:SetAttribute("tabscroll",
        (controller:GetAttribute("tabscroll") or 0) - wheelDirection * controller:GetAttribute("tabspacing"))
    controller:RunAttribute("layouttabs")
]]

-- [secure] Wrapped OnMouseWheel of the list area: scroll the list. The
-- wheel direction comes in "offset" (Blizzard's wrapper), as above.
-- Needs: frame ref "controller".
UI.SNIPPET_LIST_WHEEL = [[
    local controller = self:GetFrameRef("controller")
    local wheelDirection = offset or 0
    controller:SetAttribute("offset",
        (controller:GetAttribute("offset") or 0) - wheelDirection * controller:GetAttribute("wheelrows"))
    controller:RunAttribute("render")
]]

-- [secure] _onclick of the secure close button: hide the window.
-- Needs: frame ref "window".
UI.SNIPPET_CLOSE = [[
    self:GetFrameRef("window"):Hide()
]]

-- [secure] _onclick of the toggle button (keyboard bag keys): show or hide the window.
-- Needs: frame ref "window".
UI.SNIPPET_TOGGLE = [[
    local window = self:GetFrameRef("window")
    if window:IsShown() then window:Hide() else window:Show() end
]]

-- [secure] _onclick of the keyring toggle (keyring key): open the window on
-- the Keyring tab, or close it if the Keyring tab already shows. With no
-- keys (no Keyring tab) it opens or closes the window like the bag keys.
-- Needs: frame refs "window" and "controller".
UI.SNIPPET_KEYRING_TOGGLE = [[
    local window = self:GetFrameRef("window")
    local controller = self:GetFrameRef("controller")
    local keyringTab = controller:GetAttribute("keyringtab") or 0
    if window:IsShown() and (keyringTab == 0 or controller:GetAttribute("tab") == keyringTab) then
        window:Hide()
        return
    end
    if keyringTab > 0 then
        controller:SetAttribute("tab", keyringTab)
        controller:SetAttribute("offset", 0)
        controller:RunAttribute("render")
    end
    window:Show()
]]

---------------------------------------------------------------------------
-- Normal addon code that drives the controller
---------------------------------------------------------------------------
local writtenEntryCountByTab = {}   -- tab index -> number of entries written to the controller
local writtenTabCount = 0           -- number of tabs written last time

-- [ooc] Write the lists of all tabs to the controller. Entries left over
-- from a longer list are cleared.
local function WriteAttributes()
    if InCombatLockdown() or not UI.controller then return end
    local controller = UI.controller
    for tabIndex = 1, #state.tabs do
        local list = state.tabLists[tabIndex] or {}
        for entryIndex, entry in ipairs(list) do
            local entryValue = entry.isSubheading and SUBHEADING_ENTRY_VALUE or ns.FormatSecureSlot(entry.bag, entry.slot)
            controller:SetAttribute(UI.GetTabEntryAttribute(tabIndex, entryIndex), entryValue)
        end
        for entryIndex = #list + 1, (writtenEntryCountByTab[tabIndex] or 0) do
            controller:SetAttribute(UI.GetTabEntryAttribute(tabIndex, entryIndex), nil)
        end
        writtenEntryCountByTab[tabIndex] = #list
        controller:SetAttribute(UI.GetTabCountAttribute(tabIndex), #list)
    end
    for tabIndex = #state.tabs + 1, writtenTabCount do
        for entryIndex = 1, (writtenEntryCountByTab[tabIndex] or 0) do
            controller:SetAttribute(UI.GetTabEntryAttribute(tabIndex, entryIndex), nil)
        end
        writtenEntryCountByTab[tabIndex] = 0
        controller:SetAttribute(UI.GetTabCountAttribute(tabIndex), 0)
    end
    writtenTabCount = #state.tabs
    controller:SetAttribute(ATTRIBUTE.KEYRING_TAB, ns.GetKeyringTabIndex() or 0)
end

-- [ooc] Run the secure render with state.tabIndex and state.scrollOffset.
--
-- Rule for callers: set state.tabIndex BEFORE calling Render(). The render ends
-- in ns.OnRendered, which decides "the player clicked a tab" by comparing
-- the controller's tab with state.tabIndex. If they differ it plays the tab
-- sound and resets the selection, as for a secure tab click.
local function Render()
    if InCombatLockdown() or not UI.controller then return end
    UI.controller:SetAttribute(ATTRIBUTE.TAB, state.tabIndex)
    UI.controller:SetAttribute(ATTRIBUTE.OFFSET, state.scrollOffset)
    SecureHandlerExecute(UI.controller, [[ self:RunAttribute("render") ]])
end

-- [ooc] Make a frame scroll the tabs with the mouse wheel, in combat too.
local function WrapTabWheel(frame)
    frame:EnableMouseWheel(true)
    SecureHandlerSetFrameRef(frame, FRAME_REF.CONTROLLER, UI.controller)
    SecureHandlerWrapScript(frame, "OnMouseWheel", UI.controller, UI.SNIPPET_TAB_WHEEL)
end

-- [ooc] Create the controller (at login).
function UI.CreateController(window)
    local controller = CreateFrame("Frame", ns.FRAME_NAME.CONTROLLER, window, "SecureHandlerStateTemplate")
    UI.controller = controller
    controller:SetAttribute(ATTRIBUTE.RENDER_SNIPPET, UI.SNIPPET_RENDER)
    controller:SetAttribute(ATTRIBUTE.LAYOUT_TABS_SNIPPET, UI.SNIPPET_TAB_LAYOUT)
    controller:SetAttribute(ATTRIBUTE.TAB_SPACING, UI.TAB_SPACING)
    controller:SetAttribute(ATTRIBUTE.TAB_END_SPACE, UI.TAB_STRIP_END_SPACE)
    controller:SetAttribute(ATTRIBUTE.TAB_HEIGHT, UI.TAB_HEIGHT)
    controller:SetAttribute(ATTRIBUTE.TAB_PADDING, UI.TAB_STRIP_PADDING)
    controller:SetAttribute(ATTRIBUTE.WHEEL_ROWS, LIST_ROWS_PER_WHEEL_STEP)
    controller:SetAttribute(ATTRIBUTE.ROW_COUNT, 0)     -- set to the row count when the rows exist
    controller:SetAttribute(ATTRIBUTE.TAB, 1)
    controller:SetAttribute(ATTRIBUTE.OFFSET, 0)
    -- Signal attributes: run the normal code that updates the look.
    controller:HookScript("OnAttributeChanged", function(_, attributeName)
        if attributeName == ATTRIBUTE.RENDERED then
            ns.OnRendered()
        elseif attributeName == ATTRIBUTE.TAB_LAYOUT then
            UI.OnTabLayout()
        end
    end)
end

-- Shared with the other UI files.
UI.Render = Render
UI.WrapTabWheel = WrapTabWheel
UI.WriteAttributes = WriteAttributes
