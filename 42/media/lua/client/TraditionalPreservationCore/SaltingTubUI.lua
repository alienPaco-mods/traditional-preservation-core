-- Traditional Preservation core: the Salting Tub's right-click menu (put pieces in, unpack, the kinds' start rows, take
-- the cured pieces out, unseal) and its Info window (InfoWindow), opened from the menu (Fish & Meat's until 0.1.82). The
-- rules are SaltingTub.lua's; the hand jobs TPSaltingTub's. Every text is a key in WORDS, which a mod may replace for
-- its kinds (SaltingTubUI.words: Fish & Meat's wording is the tub's as it always was): station words by name, a kind's
-- by name .. "_" .. its id, a start row's by name .. "_" .. its id (or, for either, a table of keys by id).
require "TimedActions/TPSaltingTub"
local SaltingTub = require "TraditionalPreservationCore/SaltingTub"
local UI = require "TraditionalPreservationCore/UI"
local InfoWindow = require "TraditionalPreservationCore/InfoWindow"
local StationReport = require "TraditionalPreservationCore/StationReport"
local Uses = require "TraditionalPreservationCore/Uses"
local Weather = require "TraditionalPreservationCore/Weather"

local SaltingTubUI = {}

local say = UI.say
local tooltipFor, refuse, findItems = UI.tooltip, UI.refuse, UI.findItems
local KEY = "IGUI_TraditionalPreservationCore_"
local MENU = "ContextMenu_TraditionalPreservationCore_"
local TUB_ICON = "media/textures/Item_SaltingTub.png"
local STATION_ICON = "media/textures/TPStation_SaltingTub.png"   -- Tub Info's Station block (tools/station_icons.py)
local TubWindow -- the info window, below the menu

-- The tub's words: Core's, until a mod gives its own (SaltingTubUI.words). Station words are keys; kind words
-- (holdsName, holdsCount, contents, lore) and start row words (start, button, startHelp, bar) are key prefixes, the
-- kind's or the row's id after "_"; refusal(refusal, tub) gives a refusal's finished text.
local WORDS = {
    title = "IGUI_CraftingWindow_SaltingTub", info = MENU .. "TubInfo", put = MENU .. "TubPut", putNothing = MENU .. "TubPutNothing",
    all = MENU .. "TubAll", one = MENU .. "TubOne", unpack = MENU .. "TubUnpack", take = MENU .. "TubTake",
    unseal = MENU .. "TubUnseal", noneCarried = KEY .. "TubNoneCarried", unpackHelp = KEY .. "TubUnpackHelp",
    unsealHelp = KEY .. "TubUnsealHelp", stage = KEY .. "TubStage", help = KEY .. "TubHelp", readyIn = KEY .. "TubReadyIn",
    paused = KEY .. "TubPaused", infoEmpty = KEY .. "TubInfoEmpty", bandEmptyText = KEY .. "TubBandEmptyText",
    bandPackingText = KEY .. "TubBandPackingText", bandDoneText = KEY .. "TubBandDoneText", bandSpoiling = KEY .. "TubBandSpoiling",
    bandSpoilingText = KEY .. "TubBandSpoilingText", bandPausedText = KEY .. "TubBandPausedText",
    bandCuringText = KEY .. "TubBandCuringText", barText = KEY .. "TubBarText", barTextLeft = KEY .. "TubBarTextLeft", holdsNone = KEY .. "TubHoldsNone",
    holdsWeight = KEY .. "TubHoldsWeight", dropPut = KEY .. "TubDropPut", noteDrag = KEY .. "TubNoteDrag", note = KEY .. "TubNote",
    buttonOne = KEY .. "TubButtonOne", buttonAll = KEY .. "TubButtonAll", buttonUnpack = KEY .. "TubButtonUnpack",
    spoilingWarmCure = KEY .. "TubSpoilingCure", spoilingLongCure = KEY .. "TubSpoilingLongCure", spoiled = KEY .. "TubSpoiled",
    holdsName = KEY .. "TubHoldsName", holdsCount = KEY .. "TubHoldsCount", contents = KEY .. "TubContents", lore = KEY .. "TubLore",
    start = MENU .. "TubStart", button = KEY .. "TubButtonStart", startHelp = KEY .. "TubStartHelp", bar = KEY .. "TubBar",
    refusal = function(refusal, tub) return say(KEY .. "Tub" .. refusal, SaltingTub.salt(tub)) end,
}

-- Replaces the tub's words with a mod's (a table of the WORDS above it gives).
function SaltingTubUI.words(words)
    for name, word in pairs(words) do WORDS[name] = word end
end

-- A kind's or a start row's own words, by its id ({ holdsName = key, ... }, { start = key, ... }): asked before
-- WORDS, so a second mod's kind on the tub keeps its words whoever gave WORDS (Dairy's stomach beside Fish & Meat's).
local OWN_WORDS = {}
function SaltingTubUI.kindWords(id, words)
    OWN_WORDS[id] = OWN_WORDS[id] or {}
    for name, word in pairs(words) do OWN_WORDS[id][name] = word end
end

-- Refusal words a kind gives the keys of (its own refusals: { word = key }), asked before WORDS.refusal.
local OWN_REFUSALS = {}
function SaltingTubUI.refusalWords(keys)
    for word, key in pairs(keys) do OWN_REFUSALS[word] = key end
end

-- A kind's or a start row's word: its own (SaltingTubUI.kindWords), else its prefix, "_", its id; or, given as a
-- table, the id's own key.
local function wordOf(name, id)
    local own = OWN_WORDS[id]
    if own and own[name] then return own[name] end
    local word = WORDS[name]
    if type(word) == "table" then return word[id] end
    return word .. "_" .. id
end

-- An item type's icon.
local function iconOf(fullType)
    local script = ScriptManager.instance:getItem(fullType)
    return script and script:getNormalTexture()
end

local function refusalText(refusal, tub)
    if OWN_REFUSALS[refusal] then return UI.say(OWN_REFUSALS[refusal], SaltingTub.salt(tub)) end
    return WORDS.refusal(refusal, tub)
end

local function tubNow(station)
    if TraditionalPreservationCoreSaltingTub then return TraditionalPreservationCoreSaltingTub.updateTub(station) end
    return SaltingTub.of(station)
end

-- The capacity a tub's figures are given against: its batch's kind's, or the first kind's while it is empty.
local function capacityOf(tub, kindId)
    local kinds = SaltingTub.kinds()
    return SaltingTub.capacity(tub, kindId) or (kinds[1] and kinds[1].capacity) or { weight = 0, pieces = 0 }
end

-- One action a piece (false: an action with none). Everything is moved into the inventory first (carry: the
-- board and stone), then the walk, then the actions: vanilla's order.
local function queue(playerObj, station, mode, items, carry, method)
    for _, item in ipairs(carry or {}) do ISInventoryPaneContextMenu.transferIfNeeded(playerObj, item) end
    for _, item in ipairs(items or {}) do
        if item then ISInventoryPaneContextMenu.transferIfNeeded(playerObj, item) end
    end
    if not UI.walkTo(playerObj, station) then return end
    for _, item in ipairs(items or { false }) do
        ISTimedActionQueue.add(TPSaltingTub:new(playerObj, station, mode, item or nil, method))
    end
end

-- Whether a kind lists an item in the menu at all (a kind may keep some it refuses out of the list: Fish & Meat's
-- spoilt pieces).
local function listed(item)
    local kind, join = SaltingTub.kindFor(item)
    if not kind then return false end
    local rule = (join or kind).listed
    return not rule or rule(item)
end

-- What is in reach that the tub could take, by type, oldest first, with the first reason a type is refused anywhere.
local function piecesByType(playerObj)
    local byType, order = {}, {}
    local found = findItems(playerObj, listed)
    for _, item in ipairs(found) do
        local fullType = item:getFullType()
        local row = byType[fullType]
        if not row then
            row = { fullType = fullType, pieces = {}, refused = {} }
            byType[fullType] = row
            table.insert(order, row)
        end
        local refusal = SaltingTub.itemRefusal(item)
        table.insert(refusal and row.refused or row.pieces, refusal or item)
    end
    for _, row in ipairs(order) do table.sort(row.pieces, function(a, b) return a:getAge() > b:getAge() end) end
    return order
end

-- An item's kind id and the weight it takes in a tub (whose batch is kindId, or nil).
local function kindAndWeight(item, kindId)
    local kind, join = SaltingTub.kindFor(item, kindId)
    return kind.id, (join or kind).packedWeight(item)
end

-- As many of these as the tub takes now, in order: by count and weight.
local function fitting(tub, pieces)
    local count, weight, fit = SaltingTub.count(tub), SaltingTub.weight(tub), {}
    local capacity = capacityOf(tub, (kindAndWeight(pieces[1], tub.kind)))
    for _, item in ipairs(pieces) do
        local _, itemWeight = kindAndWeight(item, tub.kind)
        if count >= capacity.pieces then break end
        if SaltingTub.hasRoom(capacity.weight, weight, itemWeight) then
            table.insert(fit, item)
            count, weight = count + 1, weight + itemWeight
        end
    end
    return fit
end

-- One row a type held: All (as many as fit) and One, or in red with the reason.
local function addPutRow(menu, playerObj, station, tub, row)
    local label = say(WORDS.put, getItemNameFromFullType(row.fullType))
    local option = menu:addOption(label)
    option.iconTexture = iconOf(row.fullType)
    if #row.pieces == 0 then return refuse(option, refusalText(row.refused[1], tub)) end
    local refusal = SaltingTub.refusal(tub, kindAndWeight(row.pieces[1], tub.kind))
        or SaltingTub.cureRefusal(tub, { SaltingTub.piece(row.pieces[1], SaltingTub.now(), tub.kind) })
    if refusal then return refuse(option, refusalText(refusal, tub)) end
    local fit = fitting(tub, row.pieces)
    local sub = menu:getNew(menu)
    menu:addSubMenu(option, sub)
    if #fit > 1 then
        sub:addOption(say(WORDS.all, #fit), playerObj, queue, station, "put", fit)
    end
    sub:addOption(getText(WORDS.one), playerObj, queue, station, "put", { fit[1] })
    if #row.refused > 0 then tooltipFor(option, refusalText(row.refused[1], tub)) end
end

-- The board and stone in reach, and the salt's uses.
local function startKit(playerObj)
    local function first(fullType)
        return findItems(playerObj, function(item) return item:getFullType() == fullType end)[1]
    end
    return { board = first(SaltingTub.BOARD), stone = first(SaltingTub.STONE), salt = Uses.count(playerObj, ItemTag.SALT) }
end

local function onStart(playerObj, station, method, kit)
    queue(playerObj, station, "start", nil, { kit.board, kit.stone }, method)
end

-- The start rows a tub's menu lists: every kind's on an empty tub, else those of the mod whose batch it is (another
-- mod's rows would only stand there in red).
local function shownMethod(tub, method)
    if not tub.kind then return true end
    local batch, kind = SaltingTub.kindOf(tub.kind), SaltingTub.kindOf(method.kind)
    return batch == nil or kind == nil or batch.owner == kind.owner
end
SaltingTubUI.shownMethod = shownMethod

local function addStartRows(menu, playerObj, station, tub)
    local kit = startKit(playerObj)
    for _, method in ipairs(SaltingTub.methods()) do
        if shownMethod(tub, method) then
            local option = menu:addOption(say(wordOf("start", method.id), SaltingTub.salt(tub)), playerObj, onStart, station, method.id, kit)
            option.iconTexture = iconOf(method.cured)
            local refusal = SaltingTub.startRefusal(tub, method.id, kit)
            if refusal then
                refuse(option, refusalText(refusal, tub))
            else
                tooltipFor(option, say(wordOf("startHelp", method.id), UI.hoursText(SaltingTub.hours(tub, method.id))))
            end
        end
    end
end

local function addTakeRow(menu, playerObj, station, tub)
    local left = SaltingTub.count(tub)
    local option = menu:addOption(say(WORDS.take, left))
    option.iconTexture = iconOf(SaltingTub.method(tub.method).cured)
    if SaltingTub.pressed(tub) then return refuse(option, refusalText("Pressed", tub)) end
    local sub = menu:getNew(menu)
    menu:addSubMenu(option, sub)
    if left > 1 then
        local all = {}
        for i = 1, left do all[i] = false end
        sub:addOption(say(WORDS.all, left), playerObj, queue, station, "take", all)
    end
    sub:addOption(getText(WORDS.one), playerObj, queue, station, "take", { false })
end

local function stageText(tub)
    return getText(WORDS.stage .. SaltingTub.stage(tub))
end

local function contentsText(tub)
    if SaltingTub.stage(tub) == SaltingTub.EMPTY then return getText(WORDS.infoEmpty) end
    return say(wordOf("contents", tub.kind), SaltingTub.count(tub), string.format("%.1f", SaltingTub.weight(tub)),
        capacityOf(tub).weight)
end

-- The tub's reading: its batch's kind's (Fish & Meat's: its ledger), or the first kind's while it is empty; with no
-- kind registered, the place and its temperature.
local function statusOf(tub)
    local kind = SaltingTub.batchKind(tub) or SaltingTub.kinds()[1]
    if kind and kind.status then
        local status = kind.status(tub)
        status.stage = SaltingTub.stage(tub)
        return status
    end
    local place = tub.place or Weather.NEW_RUN_PLACE
    return { place = place, temperature = Weather.placeTemperature(Weather.weatherModData(), place), stage = SaltingTub.stage(tub) }
end

-- What happens next and when, for the menu's hover and the window.
local function nextText(tub, status)
    if status.stage == SaltingTub.CURING then
        if not status.hoursLeft then return getText(WORDS.paused) end
        return say(WORDS.readyIn, UI.durationText(status.hoursLeft))
    end
    return say(WORDS.help .. status.stage, SaltingTub.salt(tub))
end

local function addTubMenu(context, playerObj, station)
    local tub = tubNow(station)
    local stage = SaltingTub.stage(tub)
    local option = context:addOption(getText(WORDS.title))
    option.iconTexture = getTexture(TUB_ICON)
    local menu = context:getNew(context)
    context:addSubMenu(option, menu)

    local status = statusOf(tub)
    local statusOption = menu:addOption(stageText(tub) .. ": " .. contentsText(tub))
    statusOption.isDisabled = true
    tooltipFor(statusOption, UI.placeText(status.place, status.temperature) .. " <LINE> " .. nextText(tub, status))
    local info = menu:addOption(getText(WORDS.info), playerObj, TubWindow.open, station)
    info.iconTexture = getTexture(TUB_ICON)
    UI.topInfo(context, getText(WORDS.info), getTexture(TUB_ICON), playerObj, TubWindow.open, station)

    if stage == SaltingTub.EMPTY or stage == SaltingTub.PACKING then
        local rows = piecesByType(playerObj)
        for _, row in ipairs(rows) do addPutRow(menu, playerObj, station, tub, row) end
        if #rows == 0 then refuse(menu:addOption(getText(WORDS.putNothing)), getText(WORDS.noneCarried)) end
        if stage == SaltingTub.PACKING then
            addStartRows(menu, playerObj, station, tub)
            local unpack = menu:addOption(getText(WORDS.unpack), playerObj, queue, station, "unpack", nil)
            tooltipFor(unpack, getText(WORDS.unpackHelp))
        end
    elseif stage == SaltingTub.DONE then
        addTakeRow(menu, playerObj, station, tub)
    end
    -- Unseal: the board and stone off once it is done; greyed while it cures.
    if SaltingTub.pressed(tub) then
        local unseal = menu:addOption(getText(WORDS.unseal), playerObj, queue, station, "unseal", nil)
        unseal.iconTexture = getTexture("Item_FlatRock")
        local refusal = SaltingTub.unsealRefusal(tub)
        if refusal then refuse(unseal, refusalText(refusal, tub)) else tooltipFor(unseal, getText(WORDS.unsealHelp)) end
    end
end

-- Salting Tub Info: a band with the tub's state, the place, what it holds as cells with a line of history beside them
-- (what is dragged onto them goes in while it is packing), the cure's bar while it runs, then notes. Kept up to date
-- while open.
local CURE_COLOUR, SLOW_COLOUR = { 0.35, 0.6, 0.3 }, { 0.75, 0.55, 0.2 }
local LOAD_COLOUR = { 0.59, 0.51, 0.39 }

TubWindow = InfoWindow:derive("TraditionalPreservationCoreTubWindow")

function TubWindow:new(playerObj, station)
    local o = InfoWindow.new(self, playerObj, station)
    o.title = getText(WORDS.title)
    return o
end

function TubWindow.open(playerObj, station)
    InfoWindow.open(TubWindow, playerObj, station)
end
StationReport.add(TubWindow, function(isoObject) return SaltingTub.isTub(isoObject) and isoObject or nil end)

-- The band: empty, packing, spoiling, paused, curing or cured; the worst first. Returns the word's key, the finished
-- text and the colours.
function SaltingTubUI.band(tub, status)
    local stage = status.stage
    if stage == SaltingTub.EMPTY then
        return WORDS.stage .. "Empty", getText(WORDS.bandEmptyText), InfoWindow.BAND_IDLE
    elseif stage == SaltingTub.PACKING then
        return WORDS.stage .. "Packing", say(WORDS.bandPackingText, SaltingTub.salt(tub)), InfoWindow.BAND_WAITING
    elseif stage == SaltingTub.DONE then
        return WORDS.stage .. "Done", say(WORDS.bandDoneText, SaltingTub.count(tub)), InfoWindow.BAND_WORKING
    end
    if status.spoiling then
        return WORDS.bandSpoiling, say(WORDS.bandSpoilingText, UI.percent(status.spoiled)), InfoWindow.BAND_AT_RISK
    end
    if not status.hoursLeft then
        return WORDS.paused, getText(WORDS.bandPausedText), InfoWindow.BAND_WAITING
    end
    return WORDS.stage .. "Curing", say(WORDS.bandCuringText, UI.durationText(status.hoursLeft)), InfoWindow.BAND_WORKING
end

-- The Working bar's text: progress and speed, and the time left while it cures (user, session 93: a spoiling cure
-- showed it nowhere, its band saying the spoiling); none while paused.
function SaltingTubUI.barText(status)
    if not status.hoursLeft then return say(WORDS.barText, UI.percent(status.progress), UI.percent(status.rate)) end
    return say(WORDS.barTextLeft, UI.percent(status.progress), UI.percent(status.rate), UI.durationText(status.hoursLeft))
end

-- The share of the tub taken: by weight or by count, whichever is fuller.
local function fullShare(capacity, count, weight)
    if capacity.pieces <= 0 or capacity.weight <= 0 then return 0 end   -- no kind registered: an empty tub
    return math.max(count / capacity.pieces, weight / capacity.weight)
end

-- What is dragged onto the tub's cells: the pieces it takes now, in order, as Put in the Tub would (one kind, room by
-- count and weight), with the first reason a piece is left out. Returns DropZone's { take, lines, refused } and
-- cells, the cells the pieces would fill.
function SaltingTubUI.judgeDrop(tub, items)
    local judged = { take = {}, lines = {} }
    local stage = SaltingTub.stage(tub)
    local kind, count, weight = tub.kind, SaltingTub.count(tub), SaltingTub.weight(tub)
    local refusal
    local added, now = {}, SaltingTub.now()
    for _, item in ipairs(items) do
        local why = (stage ~= SaltingTub.EMPTY and stage ~= SaltingTub.PACKING) and "Busy"
            or SaltingTub.pressed(tub) and "Pressed" or SaltingTub.itemRefusal(item, kind)
        local itemKind, itemWeight = nil, 0
        if not why then
            itemKind, itemWeight = kindAndWeight(item, kind)
            local capacity = capacityOf(tub, itemKind)
            if SaltingTub.mixed(kind, itemKind) then why = "Mixed"
            elseif count >= capacity.pieces or not SaltingTub.hasRoom(capacity.weight, weight, itemWeight) then why = "Full" end
        end
        local piece = not why and SaltingTub.piece(item, now, kind)
        if piece then
            table.insert(added, piece)
            why = SaltingTub.cureRefusal(tub, added)
            if why then table.remove(added) end
        end
        if why then
            refusal = refusal or why
        else
            table.insert(judged.take, item)
            kind, count, weight = itemKind, count + 1, weight + itemWeight
        end
    end
    local Holds = require "TraditionalPreservationCore/Holds"
    local capacity = capacityOf(tub, kind)
    judged.cells = Holds.filledCells({ share = fullShare(capacity, count, weight) })
        - Holds.filledCells({ share = fullShare(capacity, SaltingTub.count(tub), SaltingTub.weight(tub)) })
    if #judged.take > 0 then
        table.insert(judged.lines, say(WORDS.dropPut, #judged.take))
        local batchKind = SaltingTub.kindOf(kind)
        judged.pattern = batchKind and batchKind.pattern
    end
    if refusal then
        judged.refused = refusalText(refusal, tub)
        if #judged.take == 0 then judged.lines = { judged.refused } end
    end
    return judged
end

local function tubDrop(window)
    local function judge(items) return SaltingTubUI.judgeDrop(tubNow(window.station), items) end
    local function drop(take) queue(window.playerObj, window.station, "put", take) end
    return { judge = judge, drop = drop }
end

-- The cells: what the tub holds, by count and weight, the drop while it is packing.
function SaltingTubUI.holding(tub, drop)
    local count, weight, stage = SaltingTub.count(tub), SaltingTub.weight(tub), SaltingTub.stage(tub)
    local capacity = capacityOf(tub)
    local batchKind = SaltingTub.batchKind(tub)
    return { kind = "cells", name = getText(wordOf("holdsName", tub.kind or "empty")),
        amount = stage == SaltingTub.EMPTY and getText(WORDS.holdsNone) or say(wordOf("holdsCount", tub.kind), count),
        state = say(WORDS.holdsWeight, string.format("%.1f", weight), capacity.weight),
        share = fullShare(capacity, count, weight), colour = LOAD_COLOUR, pattern = batchKind and batchKind.pattern,
        drop = (stage == SaltingTub.EMPTY or stage == SaltingTub.PACKING) and drop or nil }
end

-- The window's buttons: while packing, the start rows for what is in the tub (greyed with the reason, as the menu's)
-- and Unpack (n); once cured, Take One and Take All (n). act(mode, pieces, method) does it.
local RETURNED_ICON = "media/ui/Entity/Icon_Returned_48x48.png"

function SaltingTubUI.buttons(tub, kit, act)
    local stage, left = SaltingTub.stage(tub), SaltingTub.count(tub)
    local buttons = {}
    if stage == SaltingTub.PACKING then
        for _, method in ipairs(SaltingTub.methods()) do
            if method.kind == tub.kind then
                local refusal = SaltingTub.startRefusal(tub, method.id, kit)
                table.insert(buttons, { title = getText(wordOf("button", method.id)), icon = iconOf(method.cured),
                    enabled = refusal == nil, tooltip = refusal and refusalText(refusal, tub)
                        or say(wordOf("startHelp", method.id), UI.hoursText(SaltingTub.hours(tub, method.id))),
                    onClick = function() act("start", nil, method.id) end })
            end
        end
        table.insert(buttons, { title = say(WORDS.buttonUnpack, left), icon = RETURNED_ICON, enabled = true,
            tooltip = getText(WORDS.unpackHelp), onClick = function() act("unpack") end })
    elseif stage == SaltingTub.DONE then
        local icon, all = iconOf(SaltingTub.method(tub.method).cured), {}
        for i = 1, left do all[i] = false end
        local shut = SaltingTub.pressed(tub)
        local why = shut and refusalText("Pressed", tub) or nil
        table.insert(buttons, { title = getText(WORDS.buttonOne), icon = icon, enabled = left > 0 and not shut, tooltip = why,
            onClick = function() act("take", { false }) end })
        table.insert(buttons, { title = say(WORDS.buttonAll, left), icon = icon, enabled = left > 0 and not shut, tooltip = why,
            onClick = function() act("take", all) end })
    end
    if SaltingTub.pressed(tub) and stage ~= SaltingTub.CURING then
        table.insert(buttons, { title = getText(WORDS.unseal), icon = "Item_FlatRock", enabled = true,
            tooltip = getText(WORDS.unsealHelp), onClick = function() act("unseal") end })
    end
    return buttons
end

function TubWindow:tubButtons(y)
    local playerObj, station = self.playerObj, self.station
    local buttons = SaltingTubUI.buttons(self.tubView.tub, self.tubView.kit, function(mode, pieces, method)
        if mode == "start" then return onStart(playerObj, station, method, startKit(playerObj)) end
        queue(playerObj, station, mode, pieces)
    end)
    return self:buttonRow(y, buttons)
end

function TubWindow:refresh()
    local tub = tubNow(self.station)
    self.tubView = { tub = tub, status = statusOf(tub), kit = SaltingTub.stage(tub) == SaltingTub.PACKING and startKit(self.playerObj) or {} }
    self.drop = self.drop or tubDrop(self)
end

function TubWindow:render()
    ISCollapsableWindow.render(self)
    if self.isCollapsed or not self.tubView then return end
    local tub, status = self.tubView.tub, self.tubView.status
    local word, text, look = SaltingTubUI.band(tub, status)
    local y = self:band(getText(word), text, look[1], look[2])
    y = self:stationBlock(y, STATION_ICON, status.place, status.temperature)
    y = self:section(y, "IGUI_TraditionalPreservationCore_SectionHolds")
    local loreKind = tub.kind or (SaltingTub.kinds()[1] and SaltingTub.kinds()[1].id)
    y = self:holds(y, { SaltingTubUI.holding(tub, self.drop) }, loreKind and getText(wordOf("lore", loreKind)) or nil)
    y = self:tubButtons(y)
    local notes = {}
    if status.stage == SaltingTub.CURING then
        local slow = status.spoiling or not status.hoursLeft
        y = self:section(y, "IGUI_TraditionalPreservationCore_SectionWorking")
        y = self:bar(y, wordOf("bar", tub.method), status.progress, slow and SLOW_COLOUR or CURE_COLOUR,
            SaltingTubUI.barText(status))
        if status.spoiling or status.spoiled > 0 then
            -- status.spoiling may say why: "long" (a long cure too warm) reads apart from a warm cure.
            local spoilingWord = status.spoiling == "long" and WORDS.spoilingLongCure or WORDS.spoilingWarmCure
            table.insert(notes, say(status.spoiling and spoilingWord or WORDS.spoiled, UI.percent(status.spoiled)))
        end
    elseif status.stage == SaltingTub.DONE and (tub.spoiled or 0) > 0 then
        table.insert(notes, say(WORDS.spoiled, UI.percent(tub.spoiled)))
    end
    if status.stage == SaltingTub.EMPTY or status.stage == SaltingTub.PACKING then table.insert(notes, getText(WORDS.noteDrag)) end
    table.insert(notes, getText(WORDS.note .. status.stage))
    self:drawNotes(y, notes)
end

-- A tub with anything in it stays where it is: pieces waiting, curing or cured, its time goes by its place (no
-- station is moved mid-process), and so does one with its board and stone on (Unseal first). Empty, it picks up as
-- any moveable.
UI.keepInPlace(function(isoObject)
    if not SaltingTub.isTub(isoObject) or not isoObject:hasModData() then return nil end
    local movableData = isoObject:getModData().movableData
    local tub = movableData and movableData[SaltingTub.KEY]
    return (tub ~= nil and (SaltingTub.stage(tub) ~= SaltingTub.EMPTY or SaltingTub.count(tub) > 0 or SaltingTub.pressed(tub))) or nil
end)
-- Nor in front of a door, at any fill.
UI.keepDoorsFree(SaltingTub.SPRITES)

-- Its menu.
local function onFillContextMenu(playerNum, context, worldobjects, test)
    local seen = {}
    for _, isoObject in ipairs(worldobjects) do
        if SaltingTub.isTub(isoObject) and not seen[isoObject] then
            -- Vanilla's probe for a controller's prompt: say there is a menu, do no work.
            if test then return ISWorldObjectContextMenu.setTest() end
            seen[isoObject] = true
            -- A tub built or placed this session isn't tracked until its area reloads, so its menu starts it.
            if TraditionalPreservationCoreSaltingTub then TraditionalPreservationCoreSaltingTub.track(isoObject) end
            addTubMenu(context, getSpecificPlayer(playerNum), isoObject)
        end
    end
end

Events.OnFillWorldObjectContextMenu.Add(onFillContextMenu)

return SaltingTubUI
