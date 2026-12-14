-- Traditional Preservation core: the scrolling list of an info window, one row a piece (what hangs on a rack, sits
-- on a shelf or lies on a malting floor). A header row names it and holds the sort switch (furthest along first, or
-- least along first); under it a row of tabs, All and one for each process on the station with its count ("Salt Fish
-- (4)"), on as many lines as they need, shown only when there are two processes or more; under them up to ROWS_SHOWN
-- rows of the tab open, then a
-- scroll bar. Each row is a 32 px icon, the name in bold with a warning (if given) right-aligned in amber, the bar
-- the row's width under them with its text, and, if given, a line under the bar (the Smokehouse's smoke count). A
-- name is cut with "..." only when the warning needs the room; the hover shows it all. Hovering a row shows its popup, drawn like a crafting window's slot popup (ISToolTipItemSlot): the
-- row's popup(tooltip) fills it, as UI.drawTooltip does.
-- A window doesn't make one itself: InfoWindow:pieceList(y, label, rows) draws it in the window's flow.
-- rows is a list of { icon (Texture or nil), name, warning (finished text, or nil), share (0 to 1), colour { r, g, b },
-- text (in the bar), note (text under the bar, or nil), order (sort key, share if nil), tab (its process's tab name, or nil: All only),
-- tabOrder (the tabs' order, lowest first; the first row's order among equals), popup (function(tooltip), or nil),
-- menu (function(context), or nil: a right click on the row opens it, as the window's drop targets do), item
-- (function() -> InventoryItem, or nil: the piece as it would come off; its hover is then the inventory's own item
-- tooltip, ISToolTipInv, as in the loot window, made again at most once a second), itemKey (what the made item is
-- kept by while hovered: the piece's id), keepLines (function(item) -> lines, or nil: the piece's state on the
-- station in place of the made item's keeping lines, KeepingTooltip.override; nil from it keeps the item's own) }.
-- A window builds a new rows table in refresh; the list lays it out again only when the table or the tab changes.
require "ISUI/ISScrollingListBox"
require "ISUI/ISComboBox"
require "ISUI/ISButton"
require "Entity/ISUI/Components/Crafting/ISToolTipItemSlot"
require "ISUI/ISToolTipInv"
local KeepingTooltip = require "TraditionalPreservationCore/KeepingTooltip"

local PieceList = ISScrollingListBox:derive("TraditionalPreservationCorePieceList")

PieceList.ROWS_SHOWN = 3   -- user, session 66: three is plenty
PieceList.ICON = 32
PieceList.ICON_X = 6        -- the icon from the row's left
PieceList.NAME_X = 48       -- the name and the bar from the row's left
PieceList.ROW_PAD = 4       -- above and below a row
PieceList.GAP = 4           -- the name to the bar, the bar to the note
PieceList.WARNING_GAP = 12  -- the name to the warning
PieceList.RIGHT = 20        -- the bars' right end from the list's edge, the scroll bar's room kept shown or not
PieceList.WARNING = { 0.75, 0.55, 0.2 }  -- a row's warning (amber)
PieceList.RULE = { 0.14, 0.14, 0.14 }    -- the line between rows
PieceList.SORT_WIDTH = 120
PieceList.TAB_PAD = 6       -- either side of a tab's title
PieceList.TAB_GAP = 2       -- between tabs
PieceList.TAB_OPEN = { r = 0.25, g = 0.4, b = 0.25, a = 1 }  -- the open tab's background
PieceList.TAB_SHUT = { r = 0, g = 0, b = 0, a = 1 }
PieceList.FIT_CACHE = 128   -- texts kept cut to width before the cache starts over
PieceList.BACKGROUND = { r = 0, g = 0, b = 0, a = 0.4 }
PieceList.BORDER = { r = 0.4, g = 0.4, b = 0.4, a = 0.8 }
PieceList.FILL = { 0.35, 0.7, 0.35 } -- a bar with no colour of its own
PieceList.ITEM_MS = 1000            -- a hovered row's stand-in item is made again this often

-- The switch's sorts, in its order. One choice for every list, kept while the game runs.
PieceList.SORTS = { "furthest", "least" }
local SORT_TEXTS = { furthest = "IGUI_TraditionalPreservationCore_ListFurthest",
    least = "IGUI_TraditionalPreservationCore_ListLeast" }
local sortBy = "furthest"

-- rows sorted by sort (one of SORTS): furthest along first, or least along first; ties in the order given. Returns
-- a new list; rows is left as it is.
function PieceList.sorted(rows, sort)
    local keyed = {}
    for index, row in ipairs(rows) do
        keyed[index] = { row = row, key = row.order or row.share or 0, index = index }
    end
    table.sort(keyed, function(a, b)
        if a.key ~= b.key then
            if sort == "least" then return a.key < b.key end
            return a.key > b.key
        end
        return a.index < b.index
    end)
    local sorted = {}
    for index, entry in ipairs(keyed) do sorted[index] = entry.row end
    return sorted
end

-- The tabs for rows: { { name, count } }, All first (name nil, every row), then each tab the rows name, by tabOrder
-- (lowest first), equals in the order their first row comes. Only All when fewer than two tabs are named.
function PieceList.tabs(rows)
    local found, counts = {}, {}
    for index, row in ipairs(rows) do
        if row.tab then
            if not counts[row.tab] then
                counts[row.tab] = 0
                table.insert(found, { name = row.tab, order = row.tabOrder or 0, first = index })
            end
            counts[row.tab] = counts[row.tab] + 1
        end
    end
    table.sort(found, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.first < b.first
    end)
    local tabs = { { name = nil, count = #rows } }
    if #found < 2 then return tabs end
    for _, tab in ipairs(found) do table.insert(tabs, { name = tab.name, count = counts[tab.name] }) end
    return tabs
end

-- The rows on a tab (nil: All, every row), in the order given.
function PieceList.onTab(rows, tab)
    if tab == nil then return rows end
    local shown = {}
    for _, row in ipairs(rows) do
        if row.tab == tab then table.insert(shown, row) end
    end
    return shown
end

-- A tab's title: its name (All for nil) and its count.
function PieceList.tabTitle(tab)
    return (tab.name or getText("IGUI_TraditionalPreservationCore_ListAll")) .. " (" .. tostring(tab.count) .. ")"
end

-- The tabs laid out in width: each as wide as its title and padding, left to right, onto a new line when the next
-- doesn't fit (a title wider than the whole line is cut with "..."). Returns { { x, line (0 first), width, title } }
-- and the count of lines.
function PieceList.tabLayout(owner, tabs, width)
    local measure, placed, x, line = getTextManager(), {}, 0, 0
    for index, tab in ipairs(tabs) do
        local title = PieceList.tabTitle(tab)
        local tabWidth = measure:MeasureStringX(UIFont.Small, title) + PieceList.TAB_PAD * 2
        if tabWidth > width then
            title = PieceList.fit(owner, title, width - PieceList.TAB_PAD * 2)
            tabWidth = width
        end
        if x > 0 and x + tabWidth > width then x, line = 0, line + 1 end
        placed[index] = { x = x, line = line, width = tabWidth, title = title }
        x = x + tabWidth + PieceList.TAB_GAP
    end
    return placed, line + 1
end

-- text cut to width with "...", kept in owner (by width and text) until the cache fills.
function PieceList.fit(owner, text, width)
    if not owner.fitCache or owner.fitCount > PieceList.FIT_CACHE then
        owner.fitCache, owner.fitCount = {}, 0
    end
    local key = tostring(width) .. "|" .. text
    local fitted = owner.fitCache[key]
    if fitted then return fitted end
    local measure = getTextManager()
    fitted = text
    if measure:MeasureStringX(UIFont.Small, text) > width then
        local cut = #text
        repeat
            cut = cut - 1
            fitted = string.sub(text, 1, cut) .. "..."
        until cut <= 1 or measure:MeasureStringX(UIFont.Small, fitted) <= width
    end
    owner.fitCache[key], owner.fitCount = fitted, owner.fitCount + 1
    return fitted
end

local function lineHeight()
    return getTextManager():getFontHeight(UIFont.Small)
end

-- A row's height: the name's line, the bar under it (or the icon, if taller), and the note's line under the bar.
-- barHeight is InfoWindow's, passed in colours; the default for a list not yet made.
local function plainHeight(barHeight)
    return math.max(lineHeight() + PieceList.GAP + (barHeight or 18), PieceList.ICON) + PieceList.ROW_PAD * 2
end

function PieceList.rowHeight(row, barHeight)
    local height = plainHeight(barHeight)
    if row.note then height = height + lineHeight() end
    return height
end

-- The list's height for these rows: as tall as its first ROWS_SHOWN rows (a row with a note is taller), at least one
-- plain row.
function PieceList.heightFor(rows, barHeight)
    local height = 0
    for index, row in ipairs(rows) do
        if index > PieceList.ROWS_SHOWN then break end
        height = height + PieceList.rowHeight(row, barHeight)
    end
    return math.max(plainHeight(barHeight), height) + 2
end

-- The colours and sizes of InfoWindow, passed in so the two files don't require each other.
function PieceList:new(x, y, width, colours)
    local o = ISScrollingListBox.new(self, x, y, width, PieceList.heightFor({}, colours.barHeight))
    o.font, o.fontHgt = UIFont.Small, lineHeight()
    o.itemheight = PieceList.rowHeight({}, colours.barHeight)
    o.backgroundColor, o.borderColor = PieceList.BACKGROUND, PieceList.BORDER
    o.drawBorder = true
    o.colours = colours
    o.hoverSlot = {}
    o.fitCount = 0
    return o
end

-- Lays out the open tab's rows, sorted, as the list's items; called when the window's rows, the tab or the switch
-- change. A tab whose last piece went shows All.
function PieceList:setRows(rows)
    local tabs, open = PieceList.tabs(rows), nil
    for _, tab in ipairs(tabs) do
        if tab.name ~= nil and tab.name == self.tab then open = tab.name end
    end
    -- The same tab and order refreshed keeps its scroll; another tab or order starts at the top.
    local scroll = (open == self.tabShown and sortBy == self.sortBy) and self:getYScroll() or 0
    self.tab = open
    self.rows, self.sortBy, self.tabShown, self.tabList = rows, sortBy, open, tabs
    local shown = PieceList.onTab(rows, open)
    -- clear() keeps the scroll height and addItem adds to it: left as it is, the list counts the old rows too until
    -- its next draw, and that draw sees a scroll bar and narrows every bar (the jitter twice a second).
    -- setScrollHeight(0) also puts the scroll back to the top (vanilla's updateScrollbars), so it is set again after.
    self:clear()
    self:setScrollHeight(0)
    for _, row in ipairs(PieceList.sorted(shown, sortBy)) do
        local item = self:addItem(row.name, row)
        item.height = PieceList.rowHeight(row, self.colours.barHeight)
    end
    self:setHeight(PieceList.heightFor(shown, self.colours.barHeight))
    self:setYScroll(scroll)
    self:updateScrollbars()
end

-- Rows aren't picked: a click does nothing.
function PieceList:onMouseDown(x, y)
end

-- A right click on a row opens its menu (row.menu), if it has one.
function PieceList:onRightMouseUp(x, y)
    if self:isMouseOverScrollBar() or not self.window or not self.window.playerObj then return end
    local item = self.items[self:rowAt(x, y)]
    local row = item and item.item
    if not row or not row.menu then return end
    local context = ISContextMenu.get(self.window.playerObj:getPlayerNum(), getMouseX(), getMouseY())
    row.menu(context)
    if #context.options == 0 then context:setVisible(false) end
end

function PieceList:onMouseDoubleClick(x, y)
end

-- Bold text: Small drawn twice, a pixel apart (as InfoWindow's).
local function drawBold(list, text, x, y, colour)
    list:drawText(text, x, y, colour[1], colour[2], colour[3], 1, UIFont.Small)
    list:drawText(text, x + 1, y, colour[1], colour[2], colour[3], 1, UIFont.Small)
end

function PieceList:doDrawItem(y, item, alt)
    local row = item.item
    local height = item.height
    if y + self:getYScroll() + height < 0 or y + self:getYScroll() >= self.height then return y + height end
    if self.mouseoverselected == item.index and self:isMouseOver() and not self:isMouseOverScrollBar() then
        self:drawMouseOverHighlight(0, y, self.width, height - 1)
    end
    local colours = self.colours
    local line = lineHeight()
    local rule = PieceList.RULE
    if item.index > 1 then self:drawRect(PieceList.ICON_X, y, self.width - PieceList.ICON_X - PieceList.RIGHT + 2, 1, 1, rule[1], rule[2], rule[3]) end
    local top = y + PieceList.ROW_PAD
    local x, right = PieceList.NAME_X, self.width - PieceList.RIGHT
    local barTop = top + line + PieceList.GAP
    if row.icon then
        local iconTop = math.min(top, barTop + colours.barHeight - PieceList.ICON)
        self:drawTextureScaledAspect(row.icon, PieceList.ICON_X, iconTop, PieceList.ICON, PieceList.ICON, 1, 1, 1, 1)
    end
    local nameRoom = right - x
    if row.warning then
        local warningWidth = getTextManager():MeasureStringX(UIFont.Small, row.warning)
        local warning = PieceList.WARNING
        self:drawText(row.warning, right - warningWidth, top, warning[1], warning[2], warning[3], 1, UIFont.Small)
        nameRoom = nameRoom - warningWidth - PieceList.WARNING_GAP
    end
    drawBold(self, PieceList.fit(self, row.name or "", nameRoom - 1), x, top, colours.value)
    local barWidth = right - x
    local back, border, fill = colours.barBack, colours.barBorder, row.colour or PieceList.FILL
    self:drawRect(x, barTop, barWidth, colours.barHeight, 0.6, back[1], back[2], back[3])
    self:drawRect(x, barTop, barWidth * math.max(0, math.min(row.share or 0, 1)), colours.barHeight, 0.9, fill[1], fill[2], fill[3])
    self:drawRectBorder(x, barTop, barWidth, colours.barHeight, 0.8, border[1], border[2], border[3])
    if row.text then
        self:drawTextCentre(PieceList.fit(self, row.text, barWidth - colours.barTextPad * 2), x + barWidth / 2,
            barTop + (colours.barHeight - line) / 2, 1, 1, 1, 1, UIFont.Small)
    end
    if row.note then
        local note = colours.note
        self:drawText(PieceList.fit(self, row.note, right - x), x, barTop + colours.barHeight, note[1], note[2], note[3], 1, UIFont.Small)
    end
    return y + height
end

-- The hover: the row under the mouse's popup, in a crafting slot's popup panel; none while the switch is open.
-- The panel calls drawTooltip on a stand-in slot holding the hovered row's popup.
local function drawHover(slot, tooltip)
    if slot.popup then slot.popup(tooltip) end
end

-- A new panel counts as visible before it is added, so whether it shows is kept in popupShown.
local function hidePopup(list)
    local panel = list.popupPanel
    if panel and list.popupShown then
        list.popupShown = false
        panel:setVisible(false)
        panel:removeFromUIManager()
    end
end

-- The inventory's item tooltip for a row with an item (row.item), as the loot window draws it.
local function hideItemTooltip(list)
    if list.itemTooltip and list.itemTooltipShown then
        list.itemTooltipShown = false
        list.itemTooltip:setVisible(false)
        list.itemTooltip:removeFromUIManager()
    end
end

local function showItemTooltip(list, item)
    local tooltip = list.itemTooltip
    if not tooltip then
        tooltip = ISToolTipInv:new(item)
        tooltip:initialise()
        tooltip:setOwner(list)
        if list.window and list.window.playerObj then tooltip:setCharacter(list.window.playerObj) end
        tooltip.followMouse = true
        list.itemTooltip = tooltip
    elseif tooltip.item ~= item then
        tooltip:setItem(item)
    end
    if not list.itemTooltipShown then
        list.itemTooltipShown = true
        tooltip:setVisible(true)
        tooltip:addToUIManager()
    end
    tooltip:bringToTop()
end

-- The hovered row's stand-in item: made when the row changes, and again once a second while it stays; nil if it
-- can't be made (the row's popup shows instead).
local function hoveredItem(list, row)
    local key = row.itemKey or row.name
    local now = getTimestampMs()
    if list.itemKey ~= key or not list.itemAt or now - list.itemAt > PieceList.ITEM_MS then
        local ok, made = pcall(row.item)
        list.itemKey, list.itemAt, list.itemMade = key, now, ok and made or nil
        -- The piece's state on the station in place of the stand-in's keeping lines, when the row gives it.
        if list.itemMade and row.keepLines then
            local okLines, lines = pcall(row.keepLines, list.itemMade)
            if okLines and lines ~= nil then KeepingTooltip.override(list.itemMade, lines) end
        end
    end
    return list.itemMade
end

function PieceList:updateTooltip()
    local item = self:isMouseOver() and not self:isMouseOverScrollBar() and not (self.sort and self.sort.expanded)
        and self.items[self.mouseoverselected]
    local contextMenu = self.window and self.window.playerObj and getPlayerContextMenu(self.window.playerObj:getPlayerNum())
    if contextMenu and contextMenu:isAnyVisible() then item = nil end
    local made = item and item.item.item and hoveredItem(self, item.item)
    if made then
        hidePopup(self)
        return showItemTooltip(self, made)
    end
    hideItemTooltip(self)
    local popup = item and item.item.popup
    if not popup then return hidePopup(self) end
    self.hoverSlot.popup = popup
    if not self.popupPanel then
        self.hoverSlot.drawTooltip = drawHover
        self.popupPanel = ISToolTipItemSlot:new(self.hoverSlot)
        self.popupPanel:initialise()
        self.popupPanel:setOwner(self)
    end
    if not self.popupShown then
        self.popupShown = true
        self.popupPanel:setVisible(true)
        self.popupPanel:addToUIManager()
        self.popupPanel:bringToTop()
    end
end

function PieceList:setVisible(visible)
    if not visible then
        hidePopup(self)
        hideItemTooltip(self)
    end
    ISScrollingListBox.setVisible(self, visible)
end

function PieceList:removeFromUIManager()
    hidePopup(self)
    hideItemTooltip(self)
    ISScrollingListBox.removeFromUIManager(self)
end

-- The sort switch's choice, for every list.
local function onSort(list, combo)
    sortBy = PieceList.SORTS[combo.selected] or "furthest"
    if list.rows then list:setRows(list.rows) end
end

-- A tab clicked: this list shows it (the window's own choice; a new window opens on All).
local function onTab(button)
    local list = button.pieceList
    list.tab = button.tabName
    if list.rows then list:setRows(list.rows) end
end

-- Lays out the tab buttons at y on window, one a tab (made as needed, hidden when not needed); returns the y under
-- them, or y with fewer than two tabs.
local function drawTabs(window, colours, list, y)
    local tabs = list.tabList or {}
    local buttons = list.tabButtons
    local shown = #tabs > 1 and #tabs or 0
    local placed, lines = PieceList.tabLayout(list, tabs, list.width)
    local height = lineHeight() + 4
    for index = 1, math.max(shown, #buttons) do
        local button = buttons[index]
        if index <= shown then
            local at = placed[index]
            if not button then
                button = ISButton:new(0, 0, at.width, height, "", nil, onTab)
                button:initialise()
                button:instantiate()
                button.pieceList = list
                button.target = button
                window:addChild(button)
                buttons[index] = button
            end
            button.tabName = tabs[index].name
            local x, top = colours.padding + at.x, y + at.line * (height + PieceList.TAB_GAP)
            if button.x ~= x then button:setX(x) end
            if button.y ~= top then button:setY(top) end
            if button.width ~= at.width then button:setWidth(at.width) end
            if button.title ~= at.title then button:setTitle(at.title) end
            button.backgroundColor = tabs[index].name == list.tab and PieceList.TAB_OPEN or PieceList.TAB_SHUT
            if not button:getIsVisible() and list:getIsVisible() then button:setVisible(true) end
        elseif button and button:getIsVisible() then
            button:setVisible(false)
        end
    end
    if shown == 0 then return y end
    return y + lines * height + (lines - 1) * PieceList.TAB_GAP + colours.gap
end

-- The list and its switch on window, made on the first call. Returns the list.
function PieceList.of(window, colours)
    local list = window.pieceListUI
    if list then return list end
    local padding = colours.padding
    list = PieceList:new(padding, 0, window.width - padding * 2, colours)
    list:initialise()
    list:instantiate()
    window:addChild(list)
    list.window = window
    local sort = ISComboBox:new(window.width - padding - PieceList.SORT_WIDTH, 0, PieceList.SORT_WIDTH, lineHeight() + 4, list, onSort)
    sort:initialise()
    for _, name in ipairs(PieceList.SORTS) do sort:addOption(getText(SORT_TEXTS[name])) end
    window:addChild(sort)
    list.sort = sort
    list.tabButtons = {}
    window.pieceListUI = list
    return list
end

-- Draws the header (label, the switch) at y on window and places the list under it, the window's width; returns the
-- y under the list.
function PieceList.draw(window, colours, y, label, rows)
    local list = PieceList.of(window, colours)
    local sort = list.sort
    -- The window's width may change (a resize): the list fills it, the switch keeps to its right.
    local width = window.width - colours.padding * 2
    if list.width ~= width then
        list:setWidth(width)
        sort:setX(window.width - colours.padding - PieceList.SORT_WIDTH)
        if list.rows then list:setRows(list.rows) end
    end
    local header = math.max(lineHeight(), sort.height)
    local labelColour = colours.label
    window:drawText(label, colours.padding, y + (header - lineHeight()) / 2, labelColour[1], labelColour[2], labelColour[3], 1, UIFont.Small)
    if sort.y ~= y then sort:setY(y) end
    for index, name in ipairs(PieceList.SORTS) do
        if name == sortBy then sort.selected = index end
    end
    y = y + header + colours.gap
    if list.rows ~= rows or list.sortBy ~= sortBy or list.tabShown ~= list.tab then list:setRows(rows) end
    y = drawTabs(window, colours, list, y)
    if list.y ~= y then list:setY(y) end
    return y + list.height + colours.gap
end

-- Hides or shows the list, its switch and its tabs (a collapsed window); the next draw shows the tabs it needs.
function PieceList.show(window, visible)
    local list = window.pieceListUI
    if not list or list:getIsVisible() == visible then return end
    list:setVisible(visible)
    list.sort:setVisible(visible)
    for _, button in ipairs(list.tabButtons) do
        if not visible then button:setVisible(false) end
    end
end

return PieceList
