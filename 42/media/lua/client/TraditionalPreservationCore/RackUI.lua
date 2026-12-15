-- Traditional Preservation core: the right-click menu of a Drying Frame, a Hanging Beam, a Gantry or the Smokehouse (what
-- it holds, Info, a Hang submenu a group of what is carried, One / All, Take Done, Take Everything Off; TPRack does the
-- hand jobs) and Rack Info, its info window (InfoWindow, its pieces in the scrolling list): a band with its state (the
-- Smokehouse's joined Stone Hearth's fire), the Station rows, the load as cells (what is dragged onto them hangs) with
-- the lore beside them, a row a piece, Take Done and Take All, then notes (Fish & Meat's RackUI until 0.1.85). Opening
-- it brings the rack up to now, as the World's look does.
--
-- What it shows of the pieces is their kind's (RackUI.kind): the window's view (band, rows, cells, a row a piece,
-- notes), the Hang groups, the drop's judge. A rack of one kind shows that kind's view; a rack of several shows each
-- kind's on its own pieces (Rack.own), put together (mergedView), and a drag goes to each kind its pieces. Every text
-- is a key in WORDS, which a mod may replace (RackUI.words).
require "TimedActions/TPRack"
local Rack = require "TraditionalPreservationCore/Rack"
local Weather = require "TraditionalPreservationCore/Weather"
local InfoWindow = require "TraditionalPreservationCore/InfoWindow"
local StationReport = require "TraditionalPreservationCore/StationReport"
local PiecesUI = require "TraditionalPreservationCore/PiecesUI"
local UI = require "TraditionalPreservationCore/UI"
local Smokehouse = require "TraditionalPreservationCore/Smokehouse"
local SmokehouseUI = require "TraditionalPreservationCore/SmokehouseUI"

local RackUI = {}

local KEY = "IGUI_TraditionalPreservationCore_"
local MENU = "ContextMenu_TraditionalPreservationCore_"

-- The racks' words: Core's, until a mod gives its own (RackUI.words). name, info and title are key prefixes, the
-- hanger's name after them.
local WORDS = {
    name = KEY .. "RackName_", info = KEY .. "RackInfo_", title = KEY .. "RackTitle_", holds = KEY .. "RackMenuHolds",
    notForRack = KEY .. "RackNotForRack",
    takeDone = MENU .. "RackTakeDone", takeOne = MENU .. "RackTakeOne", takeAll = MENU .. "RackTakeAll", takeAllCount = MENU .. "RackTakeAllCount",
    takeAllHelp = KEY .. "RackTakeAllHelp", hanging = KEY .. "RackHanging", listCount = KEY .. "RackListCount",
    lore = KEY .. "RackLore", chamberLore = KEY .. "RackLore", widthPrefix = "TraditionalPreservationCore.Rack.",
}

-- Replaces the racks' words with a mod's (a table of the WORDS above it gives).
function RackUI.words(words)
    for name, word in pairs(words) do WORDS[name] = word end
end

-- What each kind gives the menu and the window, by its id: { view(station, rack, place) (the window's: band = { word
-- key, text, colours }, place, temperature, stationRows, holding (its cells), pieces (list rows), notes, waitText,
-- doneIcon, tooWarm), hangGroups(rack, hanger, place, playerObj) (the Hang submenus: { label, rows, refusal }),
-- dropJudge(rack, hanger, place, items) (a drag onto the cells, DropZone's judge), waitText(rack) (why Take Done is
-- greyed), placeText(station, place) (the status row's tooltip, optional), refuseItem(item) (optional: why an item no
-- kind takes but this one knows, a step short, doesn't hang: Pasta Dough before it is cut; nil for any other) }.
local KIND_UI, UI_ORDER = {}, {}
function RackUI.kind(id, ui)
    if not KIND_UI[id] then table.insert(UI_ORDER, id) end
    KIND_UI[id] = ui
end

-- The kind that draws an empty rack's window and judges what no kind takes: the first registered.
local function mainUI()
    return UI_ORDER[1] and KIND_UI[UI_ORDER[1]] or nil
end

-- The kinds with a window that hang on a rack, in the order each first hung.
local function kindsShown(rack)
    local ids = {}
    for _, id in ipairs(Rack.kindsOn(rack)) do
        if KIND_UI[id] then table.insert(ids, id) end
    end
    return ids
end

-- How bad a band is, so a rack of several kinds shows the worst: at risk, then waiting, working, nothing in it.
local BAND_RANK = { [InfoWindow.BAND_IDLE] = 0, [InfoWindow.BAND_WORKING] = 1, [InfoWindow.BAND_WAITING] = 2,
    [InfoWindow.BAND_AT_RISK] = 3 }

-- Each kind's view of its own pieces put together: the worst band (the first hung on a tie), the first's place and
-- Station rows with the others' rows it lacks, the first's load cells (it counts the whole rack) with every kind's
-- parts, every row a piece and every note once, the rack's own ids and Take Done icon.
local function mergedView(rack, views)
    local merged = views[1]
    for _, view in ipairs(views) do
        if (BAND_RANK[view.band[3]] or 0) > (BAND_RANK[merged.band[3]] or 0) then merged.band = view.band end
    end
    local rows, seenRows, pieces, notes, seenNotes, parts = {}, {}, {}, {}, {}, {}
    for _, view in ipairs(views) do
        for _, row in ipairs(view.stationRows or {}) do
            if not seenRows[row[1]] then
                seenRows[row[1]] = true
                table.insert(rows, row)
            end
        end
        for _, row in ipairs(view.pieces or {}) do table.insert(pieces, row) end
        for _, note in ipairs(view.notes or {}) do
            if not seenNotes[note] then
                seenNotes[note] = true
                table.insert(notes, note)
            end
        end
        for _, part in ipairs(view.holding and view.holding.parts or {}) do table.insert(parts, part) end
        merged.tooWarm = merged.tooWarm or view.tooWarm
        merged.waitText = merged.waitText or view.waitText
    end
    merged.stationRows, merged.pieces, merged.notes = rows, pieces, notes
    if #parts > 0 then merged.holding.parts = parts end
    merged.doneIds, merged.allIds = Rack.pieceIds(rack, true), Rack.pieceIds(rack)
    merged.doneIcon = RackUI.firstDoneIcon(rack)
    return merged
end
RackUI.mergedView = mergedView

-- Each rack's own icon, by its hanger's name: the menu's item icons, and Rack Info's outline (tools/station_icons.py).
local RACK_ICONS = { frame = "media/textures/Item_DryingFrame.png", medium = "media/textures/Item_DryingBeamMedium.png",
    large = "media/textures/Item_DryingBeamLarge.png", chamber = "media/textures/Item_SmokehouseChamber.png" }
local STATION_ICONS = { frame = "media/textures/TPStation_DryingFrame.png", medium = "media/textures/TPStation_HangingBeam.png",
    large = "media/textures/TPStation_Gantry.png", chamber = "media/textures/TPStation_Smokehouse.png" }
RackUI.RACK_ICONS = RACK_ICONS

local CRAFTED_ICON, RETURNED_ICON = "media/ui/Entity/Icon_Crafted_48x48.png", "media/ui/Entity/Icon_Returned_48x48.png"

-- The icon of what the first done piece comes off as, for Take Done in the window; else vanilla's crafted icon.
function RackUI.firstDoneIcon(rack)
    for _, piece in ipairs(rack.pieces or {}) do
        if Rack.done(piece) then
            local script = getScriptManager():FindItem(Rack.outputType(piece))
            if script then return script:getNormalTexture() end
        end
    end
    return CRAFTED_ICON
end

-- Moves the pieces into the inventory (from a loot window, a bag; not equipped), then walks to the rack and queues a
-- hang a piece: vanilla's order, so a crate left behind is no matter.
function RackUI.hang(playerObj, station, items)
    if #items == 0 then return end
    for _, item in ipairs(items) do ISInventoryPaneContextMenu.transferIfNeeded(playerObj, item) end
    if not UI.walkTo(playerObj, station) then return end
    for _, item in ipairs(items) do ISTimedActionQueue.add(TPRack:new(playerObj, station, "hang", item)) end
end
local onHang = RackUI.hang

-- Walks to the rack and queues a take a piece, by id.
function RackUI.take(playerObj, station, ids)
    if #ids == 0 or not UI.walkTo(playerObj, station) then return end
    for _, id in ipairs(ids) do ISTimedActionQueue.add(TPRack:new(playerObj, station, "take", nil, id)) end
end
local onTake = RackUI.take

-- What the window shows of a rack at place: its one kind's view, or each kind's on its own pieces put together.
-- A rack by a fire (Rack.now's rack.fireside, its fuel not out): the fire's warmth in the Place row, empty or not,
-- whatever kinds hang on it (their pieces dry by it).
function RackUI.fireView(view, rack)
    local fireside = rack.fireside
    if not (view and fireside and fireside.place) then return view end
    if fireside.untilHour and fireside.untilHour <= getGameTime():getWorldAgeHours() then return view end
    view.temperature = Weather.placeTemperature(Weather.weatherModData(), fireside.place)
    view.placeNote = getText(fireside.mode == "Banked" and "IGUI_TraditionalPreservationCore_PlaceEmbers"
        or "IGUI_TraditionalPreservationCore_PlaceFireside")
    return view
end

-- An empty rack: every registered kind's view merged (each one's notes and Station rows), as a rack holding several
-- kinds is, not the first registered's alone (user, 2026-12-27: an empty beam showed only the stomachs' notes).
function RackUI.viewOf(station, rack, place)
    local ids = kindsShown(rack)
    if #ids == 0 then
        local views = {}
        for _, id in ipairs(UI_ORDER) do table.insert(views, KIND_UI[id].view(station, rack, place)) end
        if #views == 0 then return nil end
        return RackUI.fireView(#views == 1 and views[1] or mergedView(rack, views), rack)
    end
    if #ids == 1 and #Rack.kindsOn(rack) == 1 then return RackUI.fireView(KIND_UI[ids[1]].view(station, rack, place), rack) end
    local views = {}
    for _, id in ipairs(ids) do table.insert(views, KIND_UI[id].view(station, Rack.own(rack, id), place)) end
    return RackUI.fireView(mergedView(rack, views), rack)
end

-- Why Take Done is greyed: the first hung kind's say on its own pieces, or the first registered's on an empty rack.
function RackUI.waitText(rack)
    local ids = kindsShown(rack)
    if #ids == 0 then return mainUI() and mainUI().waitText(rack) or nil end
    for _, id in ipairs(ids) do
        local text = KIND_UI[id].waitText(#ids == 1 and rack or Rack.own(rack, id))
        if text then return text end
    end
end

-- A drag onto the cells: each kind judges its own items on its own pieces, after what the kinds before it took (in
-- the order they registered); what no kind takes goes to the first registered, to say why. Their takes, lines and
-- cells together, the first's pattern and refusal.
-- Why an item no kind takes doesn't hang: a kind that knows it says (refuseItem), else that it doesn't hang on a rack.
local function notForRack(item)
    for _, id in ipairs(UI_ORDER) do
        local why = KIND_UI[id].refuseItem and KIND_UI[id].refuseItem(item)
        if why then return why end
    end
    return UI.say(WORDS.notForRack, item:getDisplayName())
end

function RackUI.dropJudge(rack, hanger, place, items)
    local byKind, strangers = {}, {}
    for _, item in ipairs(items) do
        local kind = Rack.kindFor(item)
        if kind and KIND_UI[kind.id] then
            byKind[kind.id] = byKind[kind.id] or {}
            table.insert(byKind[kind.id], item)
        else
            table.insert(strangers, item)
        end
    end
    local judged, extra = { take = {}, lines = {}, cells = 0 }, { count = 0, weight = 0 }
    -- What no kind takes is refused in its own words, never judged by another kind's rules.
    local said = {}
    for _, item in ipairs(strangers) do
        local why = notForRack(item)
        if not said[why] then
            said[why] = true
            table.insert(judged.lines, why)
            judged.refused = judged.refused or why
        end
    end
    for _, id in ipairs(UI_ORDER) do
        if byKind[id] then
            local one = KIND_UI[id].dropJudge(Rack.own(rack, id, extra), hanger, place, byKind[id])
            for _, item in ipairs(one.take) do
                table.insert(judged.take, item)
                extra.count, extra.weight = extra.count + 1, extra.weight + item:getActualWeight()
            end
            for _, line in ipairs(one.lines or {}) do table.insert(judged.lines, line) end
            judged.cells = judged.cells + (one.cells or 0)
            judged.refused = judged.refused or one.refused
            judged.pattern = judged.pattern or one.pattern
        end
    end
    return judged
end

-- The rack brought up to now at its place, and what the window shows.
local function viewOf(station)
    local rack, place = Rack.now(station)
    return RackUI.viewOf(station, rack, place)
end

local RackWindow = InfoWindow:derive("TraditionalPreservationCoreRackWindow")

function RackWindow:new(playerObj, station)
    local o = InfoWindow.new(self, playerObj, station)
    local hanger = Rack.hangerOf(station).name
    o.title = getText(WORDS.title .. hanger)
    o.widthKey = WORDS.widthPrefix .. hanger   -- each rack keeps its own width
    return o
end

-- What is dragged onto the load's cells hangs, by the menu's rules.
local function rackDrop(window)
    local function judge(items)
        local rack, place = Rack.now(window.station)
        return RackUI.dropJudge(rack, Rack.hangerOf(window.station), place, items)
    end
    local function drop(take) RackUI.hang(window.playerObj, window.station, take) end
    return { judge = judge, drop = drop }
end

function RackWindow:refresh()
    self.rackView = viewOf(self.station)
    self.drop = self.drop or rackDrop(self)
end

-- Rack Info and Smokehouse Info: a band (a rack's state; the Smokehouse's joined Stone Hearth's fire,
-- SmokehouseUI.band), the Station block, the load as cells with their lore beside them (what is dragged onto them
-- hangs), the pieces hanging, Take Done and Take All, then notes.
function RackWindow:render()
    ISCollapsableWindow.render(self)
    if self.isCollapsed or not self.rackView then return end
    local rackView = self.rackView
    local chamber = Smokehouse.isChamber(self.station)
    local y
    if chamber then
        y = SmokehouseUI.band(self, self.station, rackView.tooWarm)
    else
        local band = rackView.band
        y = self:band(getText(band[1]), band[2], band[3][1], band[3][2])
    end
    y = self:stationBlock(y, STATION_ICONS[Rack.hangerOf(self.station).name], rackView.place, rackView.temperature,
        rackView.stationRows, rackView.placeNote)
    y = self:section(y, "IGUI_TraditionalPreservationCore_SectionHolds")
    local holding = rackView.holding
    holding.drop = self.drop
    y = self:holds(y, { holding }, getText(chamber and WORDS.chamberLore or WORDS.lore))
    local station, playerObj = self.station, self.playerObj
    for _, row in ipairs(rackView.pieces) do
        local id = row.pieceId
        if id and not row.menu then
            -- One piece off by a right click on its row (Take Done and Take All take many: the buttons).
            row.menu = function(context)
                local option = context:addOption(UI.say(WORDS.takeOne, row.name), playerObj, RackUI.take, station, { id })
                option.iconTexture = row.icon
            end
        end
        if id and not row.item then
            -- Its hover: the item it would come off as, the loot window's tooltip (user, session 89: only that).
            row.itemKey, row.popup = id, nil
            row.item = function()
                for _, piece in ipairs(Rack.of(station).pieces or {}) do
                    if piece.id == id then return Rack.output(piece, getGameTime():getWorldAgeHours()) end
                end
            end
        end
    end
    if #rackView.pieces > 0 then
        y = self:pieceListBlock(y, WORDS.hanging, UI.say(WORDS.listCount, tostring(#rackView.pieces)), rackView.pieces)
    end
    local done, all = rackView.doneIds, rackView.allIds
    y = self:buttonRow(y, {
        { title = UI.say(WORDS.takeDone, tostring(#done)), icon = rackView.doneIcon,
          enabled = #done > 0, tooltip = #done == 0 and rackView.waitText or nil,
          onClick = function() RackUI.take(playerObj, station, done) end },
        { title = UI.say(WORDS.takeAllCount, tostring(#all)), icon = RETURNED_ICON,
          enabled = #all > 0, tooltip = #all > #done and getText(WORDS.takeAllHelp) or nil,
          onClick = function() RackUI.take(playerObj, station, all) end },
    })
    self:drawNotes(y, rackView.notes)
end

-- Opens Rack Info on a Drying Frame, Hanging Beam or Gantry, or Smokehouse Info on any tile of the Smokehouse.
function RackUI.open(playerObj, station)
    InfoWindow.open(RackWindow, playerObj, station)
end
-- The Smokehouse once, by its record tile.
StationReport.add(RackWindow, function(isoObject)
    if Smokehouse.isChamber(isoObject) then return Smokehouse.recordTile(isoObject) end
    return Rack.isRack(isoObject) and isoObject or nil
end)

RackUI.isRack = Rack.isRack
RackUI.isHanger = Rack.isHanger

-- The menu

-- A script item's icon by its full type.
local function iconOfType(fullType)
    local script = ScriptManager.instance:getItem(fullType)
    return script and script:getNormalTexture()
end

-- The piece first in hang order that is done (doneOnly) or any, or nil.
local function firstPiece(rack, doneOnly)
    for _, piece in ipairs(rack.pieces or {}) do
        if not doneOnly or Rack.done(piece) then return piece end
    end
end

-- Every kind's Hang groups, in the order the kinds registered.
local function hangGroups(rack, hanger, place, playerObj)
    local groups = {}
    for _, id in ipairs(UI_ORDER) do
        for _, group in ipairs(KIND_UI[id].hangGroups(rack, hanger, place, playerObj)) do table.insert(groups, group) end
    end
    return groups
end

local function addRackMenu(context, playerObj, station)
    local rack, place = Rack.now(station)
    local hanger = Rack.hangerOf(station)
    local limits = Rack.LIMITS[hanger.name]
    local ui = mainUI()
    local rackIcon = getTexture(RACK_ICONS[hanger.name])
    local option = context:addOption(getText(WORDS.name .. hanger.name))
    option.iconTexture = rackIcon
    local menu = context:getNew(context)
    context:addSubMenu(option, menu)

    local status = menu:addOption(UI.say(WORDS.holds, tostring(Rack.count(rack)),
        string.format("%.1f", Rack.weight(rack)), tostring(limits.total)))
    status.isDisabled = true
    status.iconTexture = rackIcon
    UI.tooltip(status, ui and ui.placeText and ui.placeText(station, place) or UI.placeName(place))
    local info = menu:addOption(getText(WORDS.info .. hanger.name), playerObj, RackUI.open, station)
    info.iconTexture = rackIcon
    UI.topInfo(context, getText(WORDS.info .. hanger.name), rackIcon, playerObj, RackUI.open, station)

    for _, group in ipairs(hangGroups(rack, hanger, place, playerObj)) do
        local groupOption = menu:addOption(group.label)
        groupOption.iconTexture = group.rows[1].icon
        local sub = menu:getNew(menu)
        menu:addSubMenu(groupOption, sub)
        if group.refusal then UI.refuse(groupOption, group.refusal) end
        for _, row in ipairs(group.rows) do
            -- A refused or full row stays clickable, to read why: clicking it does nothing.
            local hangOption = PiecesUI.row(sub, row, function(chosen)
                if row.room > 0 then onHang(playerObj, station, chosen) end
            end)
            hangOption.iconTexture = row.icon
        end
    end

    -- Take Done is always there: greyed until a piece is done, saying when the next will be.
    local done, all = Rack.pieceIds(rack, true), Rack.pieceIds(rack)
    local finished = menu:addOption(UI.say(WORDS.takeDone, tostring(#done)), playerObj, onTake, station, done)
    -- What the first finished piece comes off as; greyed, the rack's own.
    local firstDone = firstPiece(rack, true)
    finished.iconTexture = firstDone and iconOfType(Rack.outputType(firstDone)) or rackIcon
    if #done == 0 then UI.disable(finished, RackUI.waitText(rack)) end
    if #all > #done then
        local takeAll = menu:addOption(getText(WORDS.takeAll), playerObj, onTake, station, all)
        takeAll.iconTexture = iconOfType(firstPiece(rack).fullType)
        UI.tooltip(takeAll, getText(WORDS.takeAllHelp))
    end
end

-- One menu a rack, and one for the Smokehouse whichever of its tiles were clicked (counted by its record tile).
local function onFillContextMenu(playerNum, context, worldobjects, test)
    local seen = {}
    for _, isoObject in ipairs(worldobjects) do
        local key = Smokehouse.isChamber(isoObject) and Smokehouse.recordTile(isoObject) or isoObject
        if Rack.isHanger(isoObject) and not seen[key] then
            if test then return ISWorldObjectContextMenu.setTest() end
            seen[key] = true
            addRackMenu(context, getSpecificPlayer(playerNum), isoObject)
        end
    end
end

Events.OnFillWorldObjectContextMenu.Add(onFillContextMenu)

-- A rack or a Smokehouse with anything on it stays where it is (no station moves mid-process); the Smokehouse's
-- record is on one of its tiles.
UI.keepInPlace(function(isoObject)
    if not Rack.isHanger(isoObject) then return nil end
    if Smokehouse.isChamber(isoObject) then isoObject = Smokehouse.recordTile(isoObject) end
    if not isoObject:hasModData() then return nil end
    local modData = isoObject:getModData().movableData
    local rack = modData and modData[Rack.KEY]
    return (rack ~= nil and Rack.count(rack) > 0) or nil
end)
-- Nor in front of a door (Doors), at any fill.
UI.keepDoorsFree(Rack.SPRITES)

return RackUI
