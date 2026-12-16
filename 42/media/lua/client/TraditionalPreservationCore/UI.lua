-- Traditional Preservation core: text and popups for the station windows, and what the right-click menus share.

local UI = {}

UI.TOOLTIP_PADDING = 5
UI.TOOLTIP_MIN_WIDTH = 150
UI.SLOW_RATE = 0.5
UI.SLOW_COLOUR = { 1, 0.7, 0.4 }
UI.WARNING_COLOUR = { 1, 0.35, 0.3 }
-- A popup's title and a line's label, vanilla's pale yellow.
UI.LABEL_COLOUR = { 1, 1, 0.8 }

-- An option's fields that move with it when a lone recipe option becomes a submenu.
local OPTION_FIELDS = { "target", "onSelect", "param1", "param2", "param3", "param4", "param5", "param6", "param7",
    "param8", "param9", "param10", "iconTexture", "color", "toolTip", "notAvailable" }

-- An inventory context menu's selected items (OnFillInventoryObjectContextMenu's items: an item, or a collapsed stack
-- whose items list its first item twice), each once, that pass wanted (all with no wanted).
function UI.selectedItems(items, wanted)
    local found = {}
    local function consider(item)
        if not wanted or wanted(item) then table.insert(found, item) end
    end
    for _, itemOrStack in ipairs(items) do
        if instanceof(itemOrStack, "InventoryItem") then
            consider(itemOrStack)
        else
            for i = 2, #itemOrStack.items do consider(itemOrStack.items[i]) end
        end
    end
    return found
end

-- The first selected itemOrStack's item that passes wanted, a stack by its first item, and what wanted gave for it.
function UI.firstSelected(items, wanted)
    for _, itemOrStack in ipairs(items) do
        local item = instanceof(itemOrStack, "InventoryItem") and itemOrStack or (itemOrStack.items and itemOrStack.items[1])
        local match = item and wanted(item)
        if match then return item, match end
    end
end

-- The submenu named after an item that holds its recipes (Gut Fish, Pack Fish in Salt; a bucket's Cure Blood), so a
-- mod's options sit with vanilla's. Vanilla makes one only for two recipes or more; a lone recipe option is turned
-- into it where it stands, and with no recipe it is added. (Was Fish & Meat's fishSubMenu.)
function UI.itemSubMenu(context, item)
    local name = item:getDisplayName()
    local lone
    for _, option in ipairs(context.options) do
        if option.name == name and option.subOption then return context:getSubMenu(option.subOption) end
        if not lone and option.onSelect and option.onSelect == ISInventoryPaneContextMenu.OnNewCraft then lone = option end
    end
    local subMenu = context:getNew(context)
    local parent = lone
    if lone then
        local recipe = subMenu:addOption(lone.name)
        for _, field in ipairs(OPTION_FIELDS) do
            recipe[field] = lone[field]
            lone[field] = nil
        end
        lone.name = name
    else
        parent = context:addOption(name)
    end
    parent.iconTexture = item:getTexture()
    context:addSubMenu(parent, subMenu)
    return subMenu
end

-- The game's translator reads a finished line again as a format pattern, so a percentage followed by a
-- word ("40% soured") makes it throw, and so does a line with %1 given no values. So it is given plain
-- tokens, and the values go in here.
function UI.say(key, ...)
    local values = { ... }
    local tokens = {}
    for index = 1, select("#", ...) do tokens[index] = "@" .. index .. "@" end
    return (string.gsub(getText(key, unpack(tokens)), "@(%d)@", function(index) return tostring(values[tonumber(index)]) end))
end

-- 0.4 -> "40%". Pass the result as a value through UI.say, never into getText's pattern.
function UI.percent(share)
    return string.format("%.0f%%", share * 100)
end

-- A place's word, one set for the series: Weather's places and the Stone Hearth's (Open air, Under an open roof, Indoors,
-- Aired room, Basement, In the Smokehouse, By a fire, By banked embers).
-- A placed holder's name (a container on the floor, a station, furniture): its entity's own name, unless that is
-- vanilla's placeholder for none (GameEntity's default, "Generic Entity Name", which a floor item and many objects
-- read); else an item on the floor by its item; else the object's name, else "Container".
function UI.holderName(isoObject)
    if isoObject.getEntityDisplayName then
        local ok, name = pcall(isoObject.getEntityDisplayName, isoObject)
        local default = GameEntity and GameEntity.getDefaultEntityDisplayName()
        if ok and name and name ~= "" and name ~= default and (not default or name ~= Translator.getEntityText(default)) then
            return name
        end
    end
    if instanceof(isoObject, "IsoWorldInventoryObject") and isoObject:getItem() then return isoObject:getItem():getDisplayName() end
    return isoObject:getObjectName() or "Container"
end

function UI.placeName(place)
    return getText("IGUI_TraditionalPreservationCore_Place" .. tostring(place))
end

-- A place's icon (tools/place_icons.py): a fire's place shows the fire (its warmth is what the place reads), the rest
-- their own. Returns the texture, or nil for a place with none.
local PLACE_ICONS = { Open = true, Covered = true, Sheltered = true, AiredRoom = true, Basement = true, Smokehouse = true }
function UI.placeIcon(place)
    place = tostring(place)
    local icon = place:find("^Fireside") and "Fireside" or place:find("^Embers") and "Embers" or PLACE_ICONS[place] and place
    return icon and getTexture("media/textures/TPPlace_" .. icon .. ".png") or nil
end

-- A storage's loot-window button icon (vanilla's ContainerButtonIcons, by container type): without one it shows the
-- shelves. texturePath: a 32 px icon (tools/pzart.py write_container_icon), as vanilla's.
function UI.containerIcon(containerType, texturePath)
    ContainerButtonIcons = ContainerButtonIcons or {}
    ContainerButtonIcons[containerType] = getTexture(texturePath)
end

-- A place's temperature with its word: "12°C (Indoors)".
-- note: a word after the place's, in its bracket ("In the Smokehouse, banked fire"), or nil.
function UI.placeText(place, celsius, note)
    if note then return UI.say("IGUI_TraditionalPreservationCore_PlaceAtNote", UI.degrees(celsius), UI.placeName(place), note) end
    return UI.say("IGUI_TraditionalPreservationCore_PlaceAt", UI.degrees(celsius), UI.placeName(place))
end

-- Hours rounded up to the hour, as whole days and the hours left over, both as text: 30.2 -> "1", "7".
function UI.daysHours(hours)
    local whole = math.ceil(hours)
    return string.format("%.0f", math.floor(whole / 24)), string.format("%.0f", whole % 24)
end

-- Days and hours, rounded up to the hour, through a text with %1 days and %2 hours.
function UI.timeText(hours, key)
    if not hours then return getText("IGUI_TraditionalPreservationCore_Paused") end
    return UI.say(key, UI.daysHours(hours))
end

-- An item's name in a menu: vanilla's, unless a mod has a say (UI.nameHook): Dairy names a wrapped pot "Wrapped
-- Cooking Pot", which vanilla's display name never shows.
local NAME_HOOKS = {}

function UI.nameHook(fn)
    table.insert(NAME_HOOKS, fn)
end

function UI.itemName(item)
    for _, fn in ipairs(NAME_HOOKS) do
        local name = fn(item)
        if name then return name end
    end
    return item:getDisplayName()
end

-- Millilitres as litres to one decimal: 2500 -> "2.5".
function UI.litres(ml)
    return string.format("%.1f", ml / 1000)
end

-- Whole degrees.
function UI.degrees(celsius)
    return string.format("%.0f", celsius)
end

-- Whole hours, or "under an hour".
function UI.hoursText(hours)
    if hours <= 1 then return getText("IGUI_TraditionalPreservationCore_UnderHour") end
    return UI.say("IGUI_TraditionalPreservationCore_Hours", tostring(math.ceil(hours)))
end

-- A long wait: whole hours up to two days, then "about N days" to the nearest day (504 -> "about 21 days").
UI.DAYS_FROM_HOURS = 48
function UI.durationText(hours)
    if hours <= UI.DAYS_FROM_HOURS then return UI.hoursText(hours) end
    return UI.say("IGUI_TraditionalPreservationCore_AboutDays", string.format("%.0f", math.floor(hours / 24 + 0.5)))
end

-- A keeping time, in days, as tooltips and station bands say it (user, 2026-12-29): whole hours up to 48 hours, about N days up to 90 days, then about
-- N months, N days, and past 12 months about N years, N months, N days (a year of YEAR_DAYS, the rest in months of
-- MONTH_DAYS, so a cheese's 1095 days reads 3 years; a part that is nothing left out), every TP mod's keeping lines alike.
UI.MONTH_DAYS = 30
UI.YEAR_DAYS = 365
UI.DAYS_UP_TO = 90
local YEAR_MONTHS = 12

local function part(count, one, many)
    if count == 1 then return getText(one) end
    return UI.say(many, tostring(count))
end

function UI.keepTime(days)
    if days * 24 <= UI.DAYS_FROM_HOURS then return UI.hoursText(days * 24) end
    local whole = math.floor(days + 0.5)
    if whole <= UI.DAYS_UP_TO then return UI.say("IGUI_TraditionalPreservationCore_AboutDays", tostring(whole)) end
    local years = whole > YEAR_MONTHS * UI.MONTH_DAYS and math.floor(whole / UI.YEAR_DAYS) or 0
    local left = whole - years * UI.YEAR_DAYS
    local months = math.floor(left / UI.MONTH_DAYS)
    local rest = left - months * UI.MONTH_DAYS
    local parts = {}
    if years > 0 then table.insert(parts, part(years, "IGUI_TraditionalPreservationCore_TimeYear", "IGUI_TraditionalPreservationCore_TimeYears")) end
    if months > 0 then table.insert(parts, part(months, "IGUI_TraditionalPreservationCore_TimeMonth", "IGUI_TraditionalPreservationCore_TimeMonths")) end
    if rest > 0 then table.insert(parts, part(rest, "IGUI_TraditionalPreservationCore_TimeDay", "IGUI_TraditionalPreservationCore_TimeDays")) end
    return UI.say("IGUI_TraditionalPreservationCore_AboutTime", table.concat(parts, ", "))
end

-- A wait in few letters, for a holding's state line under a tank: "<1h", whole hours up to two days ("30h"), then
-- whole days to the nearest ("3d").
function UI.shortDuration(hours)
    if hours < 1 then return getText("IGUI_TraditionalPreservationCore_ShortUnderHour") end
    if hours <= UI.DAYS_FROM_HOURS then return UI.say("IGUI_TraditionalPreservationCore_ShortHours", tostring(math.ceil(hours))) end
    return UI.say("IGUI_TraditionalPreservationCore_ShortDays", string.format("%.0f", math.floor(hours / 24 + 0.5)))
end

-- Vanilla names tainted water "Water" and adds its "(Tainted)" only when the sandbox's tainted water text is on
-- (ENGINE_NOTES: getUiName; sinks and rain barrels ask the same option).
local TAINTED = "TaintedWater"

local function showsTainted()
    local option = getSandboxOptions():getOptionByName("EnableTaintedWaterText")
    return option ~= nil and option:getValue() == true
end

-- Whether a fluid's taint is kept from the player: tainted water while the sandbox's tainted water text is off.
function UI.hidesTaint(name)
    return name == TAINTED and not showsTainted()
end

-- The game's fluids by type, looked up once each.
local fluids = {}

local function fluidOf(name)
    local fluid = fluids[name]
    if not fluid then
        fluid = Fluid.Get(name)
        fluids[name] = fluid
    end
    return fluid
end

-- A fluid's name as the game shows it, from its type ("CowMilk"): tainted water as vanilla names it.
function UI.fluidName(name)
    local fluid = name and fluidOf(name)
    if not fluid then return tostring(name) end
    local text = fluid:getTranslatedName()
    if name == TAINTED and showsTainted() then text = text .. " " .. getText("Fluid_Tainted") end
    return text
end

-- Right-click menus

-- Every item on the player or in containers in reach that passes test. Favourites are left alone, unless
-- withFavourites: a tool that is kept, as vanilla's crafting allows a favourite for a kept input (InputScript.allowFavorites).
function UI.findItems(playerObj, test, withFavourites)
    local found = {}
    local containers = ISInventoryPaneContextMenu.getContainers(playerObj)
    for i = 0, containers:size() - 1 do
        local items = containers:get(i):getItems()
        for j = 0, items:size() - 1 do
            local item = items:get(j)
            if (withFavourites or not item:isFavorite()) and test(item) then table.insert(found, item) end
        end
    end
    return found
end

-- A station's Info as a row of the main menu too (at its bottom), as well as the Info row in the station's submenu:
-- every station's info is one click from the right-click menu. open(playerObj, station) opens it.
function UI.topInfo(context, label, icon, playerObj, open, station)
    local option = context:addOption(label, playerObj, open, station)
    option.iconTexture = icon
    return option
end

-- Walks next to a station keeping what is already queued (luautils.walkAdj with keepActions): vanilla's walk
-- helpers clear the queue first unless told not to (ISEntityUI.WalkToEntity always does), which would drop the
-- moves into the inventory queued before it. False if there is no way there.
function UI.walkTo(playerObj, station)
    local square = station:getSquare()
    return square ~= nil and luautils.walkAdj(playerObj, square, true)
end

-- Asks yes or no before something that can't be undone, as vanilla asks before killing an animal (ISModalDialog,
-- with a controller's focus moved to it). text is finished text; onYes() runs on Yes only.
local function onConfirm(_, button)
    if button.internal == "YES" and button.parent.onYes then button.parent.onYes() end
end

function UI.confirm(playerObj, text, onYes)
    local modal = ISModalDialog:new(0, 0, 350, 150, text, true, nil, onConfirm)
    modal:initialise()
    modal:addToUIManager()
    modal.onYes = onYes
    local player = playerObj:getPlayerNum()
    if JoypadState.players[player + 1] then
        modal.prevFocus = JoypadState.players[player + 1].focus
        setJoypadFocus(player, modal)
    end
    return modal
end

-- A menu option's hover. text is finished text, not a key.
function UI.tooltip(option, text)
    local tooltip = ISWorldObjectContextMenu.addToolTip()
    tooltip.description = text
    option.toolTip = tooltip
end

-- Greys the option out, with the reason as its hover.
function UI.disable(option, text)
    option.isDisabled = true
    UI.tooltip(option, text)
end

-- Shows a submenu entry in red, still clickable to read, with the reason it can't be done as its hover.
function UI.refuse(option, text)
    option.notAvailable = true
    UI.tooltip(option, text)
end

-- colour is { r, g, b }, white if left out.
function UI.addLine(layout, label, text, colour)
    local item = layout:addItem()
    local lr, lg, lb = unpack(UI.LABEL_COLOUR)
    item:setLabel(getText(label) .. ":", lr, lg, lb, 1)
    local r, g, b = 1, 1, 1
    if colour then r, g, b = colour[1], colour[2], colour[3] end
    item:setValue(text, r, g, b, 1)
end

-- A rate line, in the slow colour below SLOW_RATE.
function UI.addRateLine(layout, label, rate)
    UI.addLine(layout, label, UI.percent(rate), rate < UI.SLOW_RATE and UI.SLOW_COLOUR or nil)
end

-- A popup's title line; returns where the first line below it goes.
local function drawTitle(tooltip, title)
    local r, g, b = unpack(UI.LABEL_COLOUR)
    tooltip:DrawText(tooltip:getFont(), title, UI.TOOLTIP_PADDING, UI.TOOLTIP_PADDING, r, g, b, 1)
    tooltip:adjustWidth(UI.TOOLTIP_PADDING, title)
    return UI.TOOLTIP_PADDING + tooltip:getLineSpacing()
end

-- A popup's size, its last line ending at bottom.
local function closeTooltip(tooltip, bottom)
    tooltip:setHeight(bottom + UI.TOOLTIP_PADDING)
    tooltip:setWidth(math.max(tooltip:getWidth(), UI.TOOLTIP_MIN_WIDTH))
end

-- A popup titled like vanilla's, with fill(layout) adding the lines. It runs twice, once to measure and once to draw.
function UI.drawTooltip(tooltip, fill)
    local top = drawTitle(tooltip, getText("EC_CraftLogic_Progress"))
    local layout = tooltip:beginLayout()
    fill(layout)
    local bottom = layout:render(UI.TOOLTIP_PADDING, top, tooltip)
    tooltip:endLayout(layout)
    closeTooltip(tooltip, bottom)
end

-- Functions moved to their own files, still reached here so no caller changes (DEVGUIDE refactoring rule 5). Each
-- file is required the first time one of its functions is called.
local function passOn(file, names)
    local module
    for _, name in ipairs(names) do
        UI[name] = function(...)
            module = module or require("TraditionalPreservationCore/" .. file)
            return module[name](...)
        end
    end
end

passOn("Placement", { "keepInPlace", "outdoorOnly", "notInRooms", "keepDoorsFree", "offAppliances", "wallHung" })

-- Core's own files (the reports, the window widths). From 42.23 a mod's files live in its ModStorage folder
-- (~/Zomboid/mod_storage/traditionalpreservationcore/; getFileWriter goes there too, with a debug notice), and reading
-- a name it has none of yet gives the old ~/Zomboid/Lua file (the engine's fallback); before, ~/Zomboid/Lua.
function UI.fileWriter(name)
    if getModStorage then return getModStorage():writer(name) end
    return getFileWriter(name, true, false)
end

function UI.fileReader(name)
    if getModStorage then return getModStorage():reader(name) end
    return getFileReader(name, false)
end

return UI
