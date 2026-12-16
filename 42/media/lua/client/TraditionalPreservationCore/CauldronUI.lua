-- Traditional Preservation core: a kettle's menu rows and its fire's Info rows (Stone Hearth Info), given to Fire.attach
-- as any mod's attachment would give its own: the cauldron's here, a mod's own kettle (Dairy's copper vat) through
-- CauldronUI.kettle with its words, icons and size. The status row says what it holds; Pour into takes a container of
-- one fluid (or a blend), Fill from and Empty only when it holds something; mods' rows (CauldronUI.addMenu, the
-- cauldron's only) go between, and its tank and rows under Holds take mods' too (CauldronUI.addTank, addRows). The fire's Info holds it as a tank with its heat bar (when it steams under), then its
-- notes and mods' (CauldronUI.addNotes).
require "TimedActions/TPCauldronWork"
local UI = require "TraditionalPreservationCore/UI"
local Fire = require "TraditionalPreservationCore/Fire"
local Cauldron = require "TraditionalPreservationCore/Cauldron"
local CauldronFluid = require "TraditionalPreservationCore/CauldronFluid"
local PiecesUI = require "TraditionalPreservationCore/PiecesUI"
require "TraditionalPreservationCore/Cauldron"

local CauldronUI = {}

local say = UI.say

local litresText, degrees, fluidName, hoursText = UI.litres, UI.degrees, UI.fluidName, UI.hoursText
local tooltipFor, disableWith, findItems = UI.tooltip, UI.disable, UI.findItems

local function mlOf(cauldron)
    return cauldron.ml or 0
end

local function onCauldronAction(playerObj, fire, item, mode)
    if item then ISInventoryPaneContextMenu.transferIfNeeded(playerObj, item) end
    if not luautils.walkAdj(playerObj, fire:getSquare(), true) then return end
    ISTimedActionQueue.add(TPCauldronWork:new(playerObj, fire, item, mode))
end

-- The cauldron's fluid by name; a blend names each, the largest share first.
local function holds(cauldron)
    local parts = CauldronFluid.partsOf(cauldron)
    local names = {}
    for name in pairs(parts) do table.insert(names, name) end
    if #names < 2 then return fluidName(cauldron.fluid) end
    table.sort(names, function(a, b) return parts[a] > parts[b] or (parts[a] == parts[b] and a < b) end)
    for index, name in ipairs(names) do names[index] = fluidName(name) end
    return table.concat(names, " + ")
end

local function cauldronStatus(kettleUI, cauldron)
    if mlOf(cauldron) <= 0 then return getText(kettleUI.words.empty) end
    return say(kettleUI.words.status, litresText(cauldron.ml), litresText(kettleUI.kettle.ml), holds(cauldron), degrees(cauldron.tempC))
end

-- The option's submenu: one option per item, labelled by label(item), drawn as the inventory draws it (a bucket shows
-- the colour of what is in it), queuing mode on the fire. Returns each option with its item.
local function itemSubMenu(menu, option, playerObj, fire, items, label, mode)
    local sub = menu:getNew(menu)
    menu:addSubMenu(option, sub)
    local rows = {}
    for _, item in ipairs(items) do
        local itemOption = sub:addOption(label(item), playerObj, onCauldronAction, fire, item, mode)
        itemOption.itemForTexture = item
        table.insert(rows, { option = itemOption, item = item })
    end
    return rows
end

-- Every container with a fluid in it. A mix, or a fluid that doesn't go with the cauldron's, shows in red with the
-- reason. One that taints the cauldron's, or is tainted by it, says the lot will be tainted (unless the sandbox keeps
-- the taint from the player), and that it boils clean again when it does.
local function addPourInMenu(kettleUI, menu, playerObj, fire, cauldron)
    local words = kettleUI.words
    local option = menu:addOption(getText(words.pourInto))
    option.iconTexture = getTexture(kettleUI.icon)
    local locked = CauldronFluid.lockedBy(cauldron)
    if locked then return disableWith(option, getText(locked)) end
    if mlOf(cauldron) >= kettleUI.kettle.ml then return disableWith(option, getText(words.full)) end
    local items = findItems(playerObj, function(item)
        local container = item:getFluidContainer()
        return container ~= nil and not container:isEmpty()
    end)
    if #items == 0 then return disableWith(option, getText("IGUI_TraditionalPreservationCore_NoFluidItem")) end
    local rows = itemSubMenu(menu, option, playerObj, fire, items, function(item)
        return say("ContextMenu_TraditionalPreservationCore_FluidItem", UI.itemName(item),
            litresText(item:getFluidContainer():getAmount() * 1000))
    end, "pourIn")
    for _, row in ipairs(rows) do
        local option = row.option
        local parts = CauldronFluid.partsIn(row.item:getFluidContainer())
        local refusal
        if not parts then
            refusal = getText(words.notOneFluid)
        elseif select(2, CauldronFluid.cauldronRoom(cauldron, parts, 1, kettleUI.kettle)) == "Mixed" then
            refusal = say(words.mixed, holds(cauldron))
        end
        local tainted = not refusal and CauldronFluid.taintedBy(cauldron, parts)
        if refusal then
            option.notAvailable = true
            tooltipFor(option, refusal)
        elseif tainted and not UI.hidesTaint(tainted) then
            local lines = { say(words.taints, fluidName(tainted)) }
            if CauldronFluid.BOILED[tainted] then table.insert(lines, getText("IGUI_TraditionalPreservationCore_CauldronBoilAgain")) end
            tooltipFor(option, table.concat(lines, " <LINE> "))
        end
    end
end

-- Empty containers, and those holding the cauldron's fluid (or one that blends with it) with room left.
local function addFillMenu(kettleUI, menu, playerObj, fire, cauldron)
    local option = menu:addOption(getText(kettleUI.words.fillFrom))
    option.iconTexture = getTexture(kettleUI.fullIcon)
    local locked = CauldronFluid.lockedBy(cauldron)
    if locked then return disableWith(option, getText(locked)) end
    if not CauldronFluid.poursOut(cauldron) then return disableWith(option, say("IGUI_TraditionalPreservationCore_CauldronStaysIn", holds(cauldron))) end
    local items = findItems(playerObj, function(item)
        local container = item:getFluidContainer()
        return container ~= nil and TPCauldronWork.canFillFrom(container, cauldron)
    end)
    if #items == 0 then return disableWith(option, getText("IGUI_TraditionalPreservationCore_NoRoomItem")) end
    itemSubMenu(menu, option, playerObj, fire, items, function(item)
        return say("ContextMenu_TraditionalPreservationCore_Holds", UI.itemName(item),
            litresText(item:getFluidContainer():getCapacity() * 1000))
    end, "fillFrom")
end

-- Pours the cauldron away, whatever it holds: rotten milk would otherwise go out a container at a time.
local function addEmptyOption(kettleUI, menu, playerObj, fire, cauldron)
    local option = menu:addOption(getText(kettleUI.words.emptyIt), playerObj, onCauldronAction, fire, false, "empty")
    option.iconTexture = getTexture(kettleUI.icon)
    tooltipFor(option, say("IGUI_TraditionalPreservationCore_EmptyCauldronHelp", litresText(cauldron.ml), holds(cauldron)))
end

-- Steaming already, or when it will be while the fire burns on.
-- Under the heat: steaming, or in how long while a lit fire burns on; nothing banked or out of reach.
local function steamText(kettleUI, fireView)
    local cauldron = fireView.part
    if CauldronFluid.isHot(cauldron) then return getText("IGUI_TraditionalPreservationCore_HeatSteaming") end
    if fireView.banked then return nil end
    local hotIn = fireView.lit and CauldronFluid.hoursToHot(cauldron, false, kettleUI.kettle)
    if hotIn and hotIn <= fireView.burnHours then return say("IGUI_TraditionalPreservationCore_HeatSteamsIn", hoursText(hotIn)) end
    return nil
end

-- Containers dragged onto the cauldron: each tried, in turn, on a copy of the cauldron by the pour itself
-- (CauldronFluid.pourInto), so the drag takes and refuses just what pouring would: one fluid that goes with what is
-- in, up to full. Returns DropZone's judgement and adds, the share of the cauldron the pour would fill.
local function copyOf(record)
    local copy = {}
    for key, value in pairs(record) do copy[key] = type(value) == "table" and copyOf(value) or value end
    return copy
end

local function pourJudge(kettleUI, cauldron, items)
    local words, kettle = kettleUI.words, kettleUI.kettle
    local trial, take, refused = copyOf(cauldron), {}, nil
    local before = mlOf(cauldron)
    local now = getGameTime():getWorldAgeHours()
    for _, item in ipairs(items) do
        local container = item.getFluidContainer and item:getFluidContainer()
        local parts = container and CauldronFluid.partsIn(container)
        local why
        if not container or container:isEmpty() then
            why = getText(words.dropTakes)
        elseif not parts then
            why = getText(words.notOneFluid)
        else
            local taken, reason = CauldronFluid.pourInto(trial, parts, container:getAmount() * CauldronFluid.ML_PER_L, CauldronFluid.ROOM_C,
                now, kettle)
            if taken <= 0 then
                why = reason == "Mixed" and say(words.mixed, holds(trial))
                    or reason == "Locked" and getText(CauldronFluid.lockedBy(trial)) or getText(words.full)
            end
        end
        if why then refused = refused or why else table.insert(take, item) end
    end
    local added = mlOf(trial) - before
    local lines = { #take > 0 and say("IGUI_TraditionalPreservationCore_CauldronDropPour", litresText(added), tostring(#take))
        or refused or getText(words.dropTakes) }
    return { take = take, lines = lines, refused = #take < #items and refused or nil, adds = added / kettle.ml }
end

-- One pour a container, a walk to the fire first.
local function pourDropped(playerObj, fire, take)
    for _, item in ipairs(take) do ISInventoryPaneContextMenu.transferIfNeeded(playerObj, item) end
    if not luautils.walkAdj(playerObj, fire:getSquare(), true) then return end
    for _, item in ipairs(take) do ISTimedActionQueue.add(TPCauldronWork:new(playerObj, fire, item, "pourIn")) end
end

-- The kettle as a tank (its fluid's colour, the metal's when empty) with its heat bar; when it steams under.
-- Containers dragged onto it pour in. A kettle's own slot (kettleUI.slot: a starter, Dairy's rennet) stands left of it
-- with an arrow in, and kettleUI.tank may change the tank's words (what the starter has made of it).
local function cauldronHolds(kettleUI, fireView, holdings)
    local cauldron, ml, size = fireView.part, mlOf(fireView.part), kettleUI.kettle.ml
    local slot = kettleUI.slot and kettleUI.slot(fireView)
    if slot then
        slot.arrow = slot.arrow or ""
        table.insert(holdings, slot)
    end
    local tank = { kind = "tank", name = getText(kettleUI.words.tank),
        amount = say("IGUI_TraditionalPreservationCore_InfoLitres", litresText(ml), litresText(size)),
        state = ml > 0 and holds(cauldron) or getText("IGUI_TraditionalPreservationCore_InfoNothing"),
        share = ml / size, colour = CauldronFluid.liquidColour(cauldron) or kettleUI.colour,
        under = ml > 0 and steamText(kettleUI, fireView) or nil,
        -- FireUI is required here, not at the top: it adds its menu handler when loaded, after this file's.
        heat = require("TraditionalPreservationCore/FireUI").heatOf(ml > 0 and cauldron.tempC or nil, true),
        drop = { judge = function(items) return pourJudge(kettleUI, cauldron, items) end,
            drop = function(take) pourDropped(fireView.playerObj, fireView.fire, take) end },
        -- A right click: Fill from the Cauldron into the container you choose (user, 2026-11-22).
        menu = function(context)
            if mlOf(cauldron) > 0 then addFillMenu(kettleUI, context, fireView.playerObj, fireView.fire, cauldron) end
        end }
    if kettleUI.tank then kettleUI.tank(fireView, tank) end
    table.insert(holdings, tank)
end

local MENUS = {}

-- Each kettle's Info notes from mods, by attachment id (CauldronUI.addNotes); made the first time either side asks, so
-- the order the files load in doesn't matter.
local NOTES = {}
local function notesOf(id)
    NOTES[id] = NOTES[id] or {}
    return NOTES[id]
end

-- fn(menu, playerObj, fire, cauldron) adds a mod's own rows to the cauldron's menu, after Pour into Cauldron.
function CauldronUI.addMenu(fn)
    table.insert(MENUS, fn)
end

-- The cauldron's tank and rows from mods (Dairy's acid curd): fn(fireView, tank) changes its tank's holding before it is
-- drawn; fn(window, y, fireView) -> y draws rows under Holds, in the order added.
local TANKS, ROWS = {}, {}

function CauldronUI.addTank(fn)
    table.insert(TANKS, fn)
end

function CauldronUI.addRows(fn)
    table.insert(ROWS, fn)
end

-- fn(fireView, notes) adds lines to the fire's Info notes, after the kettle's own: the cauldron's, or the kettle of
-- attachment id's (CauldronUI.kettle); fireView.part is its modData (FireUI.notes has the rest of fireView).
function CauldronUI.addNotes(fn, id)
    table.insert(notesOf(id or Cauldron.ID), fn)
end

-- A menu row putting pieces in the cauldron as a fluid (PiecesUI, TPPutPieces), with a sub-row for each fluid carried,
-- the pieces counted and rotten ones left out, One or All; only someone carrying some sees it. piecesMenu: { title,
-- icon (a texture name), pieceMl, hoursLeft = function(item), share = optional function(item) (a part piece's share of
-- pieceMl), fluidRows = { { fluid, items = { [fullType] = true }, label = function(count) } },
-- help, noRoom (finished text), refusal = optional function(playerObj) giving finished text when the player can't,
-- most, after = optional TPPutPieces asFluid hooks }.
function CauldronUI.addPieces(piecesMenu)
    CauldronUI.addMenu(function(menu, playerObj, fire, cauldron)
        local carried = {}
        for _, fluidRow in ipairs(piecesMenu.fluidRows) do
            local pieces = findItems(playerObj, function(item) return fluidRow.items[item:getFullType()] and not item:isRotten() end)
            if #pieces > 0 then table.insert(carried, { fluidRow = fluidRow, pieces = pieces }) end
        end
        if #carried == 0 then return end
        local option = menu:addOption(piecesMenu.title)
        option.iconTexture = getTexture(piecesMenu.icon)
        local sub = menu:getNew(menu)
        menu:addSubMenu(option, sub)
        local refusal = piecesMenu.refusal and piecesMenu.refusal(playerObj)
        for _, carriedRow in ipairs(carried) do
            local asFluid = { fluid = carriedRow.fluidRow.fluid, pieceMl = piecesMenu.pieceMl, hoursLeft = piecesMenu.hoursLeft,
                share = piecesMenu.share, most = piecesMenu.most, after = piecesMenu.after }
            local row = PiecesUI.row(sub, { label = carriedRow.fluidRow.label(#carriedRow.pieces),
                room = CauldronFluid.pieceRoom(cauldron, carriedRow.fluidRow.fluid, piecesMenu.pieceMl),
                pieces = PiecesUI.oldestFirst(carriedRow.pieces, piecesMenu.hoursLeft),
                refusal = refusal, help = piecesMenu.help, noRoom = piecesMenu.noRoom }, function(chosen)
                PiecesUI.queue(playerObj, Cauldron.piecesInto(fire), asFluid, chosen,
                    function() return luautils.walkAdj(playerObj, fire:getSquare(), true) end)
            end)
            row.itemForTexture = carriedRow.pieces[1]
        end
    end)
end

local function cauldronNotes(kettleUI, fireView, notes)
    local words = kettleUI.words
    if mlOf(fireView.part) <= 0 then
        table.insert(notes, getText(words.helpEmpty))
    elseif not fireView.lit then
        table.insert(notes, getText(words.helpOut))
    end
    if fireView.banked then table.insert(notes, getText(words.helpBanked)) end
    if mlOf(fireView.part) < kettleUI.kettle.ml then table.insert(notes, getText(words.dragHint)) end
    for _, fn in ipairs(notesOf(kettleUI.id)) do fn(fireView, notes) end
end

local KETTLE_WORDS = { "status", "empty", "pourInto", "fillFrom", "emptyIt", "full", "mixed", "notOneFluid", "taints",
    "dropTakes", "dragHint", "tank", "helpEmpty", "helpOut", "helpBanked" }

-- Registers a kettle's rows on its attachment (Fire.attach). kettleUI: { id, kettle (CauldronFluid.CAULDRON's shape),
-- icon and fullIcon (texture paths: the menu rows, empty and holding), colour (the tank's when empty, { r, g, b }),
-- fitIcon, display (Fire.attach's), words = { a text key for each of KETTLE_WORDS: status (%1 / %2 L %3, %4 C),
-- empty, pourInto, fillFrom, emptyIt (the menu rows), full, mixed (%1 what it holds), notOneFluid, taints (%1 the
-- fluid), dropTakes, dragHint, tank (its name in Holds), helpEmpty, helpOut, helpBanked (Info notes) },
-- menus = optional { fn(menu, playerObj, fire, part) }, slot = optional fn(fireView) giving a Holds slot (or nil) drawn
-- left of the tank, tank = optional fn(fireView, tank) changing the tank's holding before it is drawn, rows = optional
-- fn(window, y, fireView) -> y drawing its own rows under Holds (Fire.attach's rows: Dairy's vat buttons) }. Mods add its Info notes with CauldronUI.addNotes(fn, id).
function CauldronUI.kettle(kettleUI)
    assert(kettleUI.id and kettleUI.kettle and kettleUI.words, "CauldronUI.kettle: needs id, kettle and words")
    for _, word in ipairs(KETTLE_WORDS) do
        assert(kettleUI.words[word], "CauldronUI.kettle " .. tostring(kettleUI.id) .. ": no words." .. word)
    end
    return Fire.attach({
        id = kettleUI.id,
        fitIcon = kettleUI.fitIcon,
        display = kettleUI.display,
        status = function(cauldron)
            return cauldronStatus(kettleUI, cauldron), mlOf(cauldron) > 0 and kettleUI.fullIcon or kettleUI.icon
        end,
        menu = function(menu, playerObj, fire, cauldron)
            addPourInMenu(kettleUI, menu, playerObj, fire, cauldron)
            for _, fn in ipairs(kettleUI.menus or {}) do fn(menu, playerObj, fire, cauldron) end
            if mlOf(cauldron) > 0 then
                addFillMenu(kettleUI, menu, playerObj, fire, cauldron)
                addEmptyOption(kettleUI, menu, playerObj, fire, cauldron)
            end
        end,
        holds = function(fireView, holdings) cauldronHolds(kettleUI, fireView, holdings) end,
        rows = kettleUI.rows,
        notes = function(fireView, notes) cauldronNotes(kettleUI, fireView, notes) end,
    })
end

CauldronUI.kettle({
    id = Cauldron.ID,
    kettle = CauldronFluid.CAULDRON,
    icon = "media/textures/Item_TPCauldron.png",
    fullIcon = "media/textures/Item_TPCauldronFull.png",
    colour = { 0.42, 0.42, 0.44 },   -- the bar with nothing to colour it: the cauldron's iron
    fitIcon = "media/textures/Item_TPCauldronFit.png",
    display = { icon = "media/textures/Item_TPStoneHearthCauldron.png", title = "IGUI_CraftingWindow_TPStoneHearthCauldron",
        infoText = "ContextMenu_TraditionalPreservationCore_StoneHearthCauldronInfo",
        fire = { bank = "media/textures/Item_TPStoneHearthCauldronBanked.png", stoke = "media/textures/Item_TPStoneHearthCauldronLit.png" } },
    words = { status = "IGUI_TraditionalPreservationCore_CauldronStatus", empty = "IGUI_TraditionalPreservationCore_CauldronEmpty",
        pourInto = "ContextMenu_TraditionalPreservationCore_PourIntoCauldron",
        fillFrom = "ContextMenu_TraditionalPreservationCore_FillFromCauldron",
        emptyIt = "ContextMenu_TraditionalPreservationCore_EmptyCauldron", full = "IGUI_TraditionalPreservationCore_CauldronFull",
        mixed = "IGUI_TraditionalPreservationCore_CauldronMixed", notOneFluid = "IGUI_TraditionalPreservationCore_NotOneFluid",
        taints = "IGUI_TraditionalPreservationCore_CauldronTaints", dropTakes = "IGUI_TraditionalPreservationCore_CauldronDropTakes",
        dragHint = "IGUI_TraditionalPreservationCore_CauldronDragHint", tank = "IGUI_TraditionalPreservationCore_InfoCauldron",
        helpEmpty = "IGUI_TraditionalPreservationCore_CauldronHelpEmpty", helpOut = "IGUI_TraditionalPreservationCore_CauldronHelpOut",
        helpBanked = "IGUI_TraditionalPreservationCore_CauldronHelpBanked" },
    menus = MENUS,
    tank = function(fireView, tank)
        for _, fn in ipairs(TANKS) do fn(fireView, tank) end
    end,
    rows = function(window, y, fireView)
        for _, fn in ipairs(ROWS) do y = fn(window, y, fireView) end
        return y
    end,
})

return CauldronUI
