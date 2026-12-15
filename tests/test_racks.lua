-- Checks the racks as TP Core's stations (Rack, RackWorld, RackUI's keep-in-place) with stand-in kinds, no mod's: the
-- registry, the room and the refusals in their order, hanging with ids, the update (stalled hours, the hour it
-- finished), take and output, the spots shared out by group across two kinds, the hangers by their sprites, the
-- Smokehouse's record and place, the rack kept in place while it holds anything, and what the World draws.
-- Run from TraditionalPreservationCore: luajit tests/test_racks.lua
local H = dofile("tests/harness.lua")
local check = H.check
H.useModPaths()
H.installClock(100)
H.installModData()
H.installEvents()
H.installGetText()
function isClient() return false end

local Rack = require "TraditionalPreservationCore/Rack"
local Tiles = require "TraditionalPreservationCore/Tiles"

local function item(fullType, weight)
    local made = { fullType = fullType, weight = weight }
    function made:getFullType() return self.fullType end
    function made:getActualWeight() return self.weight end
    return made
end

-- A stand-in kind: "herbs" dry by the hour, 10 hours each, a bunch refusing the basement; a second, "roots", one
-- group a piece's colour, so the spots share out by group across kinds.
local function kind(id, takesType, hours, refusal, group)
    return Rack.kind({
        id = id,
        takes = function(thing) return thing.fullType == takesType end,
        refusal = refusal or function() return nil end,
        piece = function(thing, place, now, extra) return { fullType = thing.fullType, weight = thing.weight, dried = 0,
            hour = now, place = place, extra = extra } end,
        update = function(piece, place, now, fire, wet)
            local before = piece.dried
            if not wet then piece.dried = piece.dried + (now - piece.lastLook) end
            piece.place, piece.fire = place, fire
            return piece.dried > before
        end,
        finished = function(piece) return piece.dried >= hours end,
        progress = function(piece) return math.min(piece.dried / hours, 1), false end,
        output = function(piece, now) return { from = piece, at = now } end,
        outputType = function() return "Mod.Dried" .. id end,
        group = group or function() return "all" end,
        spot = function(pieces) return id .. ":" .. #pieces end,
        sprite = function(hanger, look, slot, faceIndex) return hanger.name .. "/" .. look .. "/" .. slot .. "/" .. faceIndex end,
    })
end
local herbs = kind("herbs", "Mod.Herb", 10, function(_, _, place) return place == "Basement" and "TooDamp" or nil end)
kind("roots", "Mod.Root", 20, nil, function(piece) return piece.weight > 1 and "big" or "small" end)

check("a kind needs its fields, and an id only once", not pcall(Rack.kind, { id = "herbs" }) and not pcall(Rack.kind, { id = "half" }))
check("kinds by their order, the owner the id when not given", Rack.kinds()[1] == herbs and herbs.owner == "herbs")

-- The racks by their tiles
local FRAME, BEAM, GANTRY = Rack.HANGERS[Tiles.RACKS.frame.base], Rack.HANGERS[Tiles.RACKS.medium.base], Rack.HANGERS[Tiles.RACKS.large.base]
check("three racks, each with its spots", FRAME.name == "frame" and FRAME.stacks == 8 and BEAM.stacks == 4 and GANTRY.stacks == 2)
check("either facing finds its rack", Rack.hangerFor(Tiles.RACKS.medium.base + 1) == BEAM and #Rack.SPRITES == 6)
check("the limits are the racks' and the Smokehouse's", Rack.LIMITS.frame.total == 20 and Rack.LIMITS.medium.heaviest == 5
    and Rack.LIMITS.large.pieces == 12 and Rack.LIMITS.chamber.total == 90)

-- The refusals: no kind, the kind's own, then the room
local rack = {}
check("what no kind takes", Rack.refusal(rack, FRAME, "Open", item("Mod.Stone", 1)) == "NotForRack")
check("the kind's own word before the room", Rack.refusal(rack, FRAME, "Basement", item("Mod.Herb", 9)) == "TooDamp")
check("too heavy for the rack", Rack.refusal(rack, FRAME, "Open", item("Mod.Herb", 2.6)) == "TooHeavy"
    and Rack.refusal(rack, GANTRY, "Open", item("Mod.Herb", 12)) == nil)
for _ = 1, 8 do Rack.hang(rack, item("Mod.Herb", 2.5), "Open", 100) end
check("a frame holds 20 kg", Rack.count(rack) == 8 and Rack.weight(rack) == 20
    and Rack.refusal(rack, FRAME, "Open", item("Mod.Herb", 0.1)) == "Full")

-- Hanging and the update
local drying = {}
local first = Rack.hang(drying, item("Mod.Herb", 1), "Open", 100, "a test's extra")
local second = Rack.hang(drying, item("Mod.Root", 1), "Open", 100)
check("each piece its kind, an id of its own, its look, what the caller passed", first.kind == "herbs" and first.id == 1
    and second.id == 2 and first.lastLook == 100 and first.extra == "a test's extra")
Rack.update(drying, "Covered", 104, "the fire")
check("an update brings each piece up to now at the place, with the fire", first.dried == 4 and first.place == "Covered"
    and first.fire == "the fire" and first.lastLook == 104 and not first.stalled)
Rack.update(drying, "Covered", 110, nil, true)
check("hours that dried nothing are stalled", first.stalled == 6 and first.dried == 4)
Rack.update(drying, "Covered", 116)
check("done once its kind says so, at that hour; the other still drying", first.doneHour == 116 and not Rack.done(second)
    and #Rack.pieceIds(drying, true) == 1 and #Rack.pieceIds(drying) == 2)
Rack.update(drying, "Covered", 130)
check("a done piece stops", first.dried == 10 and first.lastLook == 116)
local old = { pieces = { { kind = "herbs", weight = 1, dried = 0, lastLook = 100 } } }
Rack.update(old, "Open", 101)
check("a piece hung before ids gets one", old.pieces[1].id == 1 and old.nextId == 1)
check("its output and its type by its kind", Rack.output(first, 140).at == 140 and Rack.outputType(second) == "Mod.Driedroots")
check("taken by id, once", Rack.take(drying, 1) == first and Rack.take(drying, 1) == nil and Rack.count(drying) == 1)

-- The spots: shared by group (each kind's own), in the order first hung
local mixed = { pieces = {
    { kind = "herbs", weight = 7.5, dried = 0 },
    { kind = "roots", weight = 0.5, dried = 0 },
    { kind = "roots", weight = 2, dried = 0 },
} }
local looks, kinds = Rack.spots(mixed, FRAME)
check("10 kg on a frame: 4 spots, every group one, the rest to the heaviest a spot",
    looks[1] == "herbs:1" and looks[2] == "herbs:1" and looks[3] == "roots:1" and looks[4] == "roots:1" and looks[5] == nil
    and kinds[1] == herbs and kinds[3].id == "roots")
looks = Rack.spots(mixed, GANTRY)
check("a Gantry with three groups shows its two heaviest", looks[1] == "herbs:1" and looks[2] == "roots:1" and looks[3] == nil)
check("an empty rack shows nothing", next((Rack.spots({}, FRAME))) == nil)

-- The stations: a rack by its sprite, the Smokehouse by its tiles
-- Standing alone on a square with no neighbours (a Smokehouse's other tiles aren't there: it keeps its record itself).
function getCell() return { getGridSquare = function() return nil end } end
local alone = { getX = function() return 1 end, getY = function() return 1 end, getZ = function() return 0 end }
local function object(spriteName)
    local modData = {}
    return { getSprite = function() return { getName = function() return spriteName end } end,
        hasModData = function() return true end, getModData = function() return modData end,
        getSquare = function() return alone end }
end
local frameObject = object(Tiles.RACK_SPRITES[2])
check("a rack is known by its sprite, either facing", Rack.isRack(frameObject) and Rack.hangerOf(frameObject) == FRAME
    and Rack.isHanger(frameObject) and not Rack.isRack(object("carpentry_02_122")))
Rack.of(frameObject).pieces = { { kind = "herbs", weight = 1, dried = 0, lastLook = 100 } }
check("its record in its movableData", frameObject:getModData().movableData[Rack.KEY].pieces[1].weight == 1)
local Smokehouse = require "TraditionalPreservationCore/Smokehouse"
local shed = object(Tiles.CHAMBERS[1])
check("the Smokehouse is the closed hanger, its place its own", Rack.hangerOf(shed) == Rack.CHAMBER and Rack.CHAMBER.closed
    and not Rack.isRack(shed) and Rack.isHanger(shed))
Rack.of(shed).pieces = { { id = 1, weight = 1, doneHour = 1 }, { id = 2, weight = 1 } }
check("its door counts the finished pieces", Smokehouse.finishedPieces(shed) == 1)

-- The world: a sprite a spot, each its kind's
local loaders = {}
MapObjects = { OnLoadWithSprite = function(name, handler) loaders[name] = handler end }
require "TraditionalPreservationCore/RackWorld"
local trackedAll = true
for _, name in ipairs(Rack.SPRITES) do trackedAll = trackedAll and loaders[name] ~= nil end
for _, name in ipairs(Tiles.CHAMBERS) do trackedAll = trackedAll and loaders[name] ~= nil end
check("the map loader knows every rack tile and the Smokehouse's", trackedAll)

-- Kept in place while it holds anything
ISMoveableSpriteProps = {}
function ISMoveableSpriteProps:canPlaceMoveable() return true end
function ISMoveableSpriteProps:canPickUpMoveable() return true end
function ISMoveableSpriteProps:getInfoPanelFlagsPerTile() end
H.installMenus()
local realRequire = require
require = function(name)
    if name:find("^TraditionalPreservation") or name:find("^TimedActions/TP") then return realRequire(name) end
end
ISBaseTimedAction = H.class("ISBaseTimedAction")
local RackUI = require "TraditionalPreservationCore/RackUI"
local InfoWindow = require "TraditionalPreservationCore/InfoWindow"
local pickUp = function(isoObject) return ISMoveableSpriteProps.canPickUpMoveable({}, nil, nil, isoObject) end
local empty = object(Tiles.RACK_SPRITES[1])
check("an empty rack picks up", pickUp(empty) == true)
check("not with anything on it", pickUp(frameObject) == false)
check("the hand jobs keep their times", TPRack ~= nil)

-- Two kinds on one rack: each kind's view on its own pieces (the rest counted in), put together.
local seen = {}
local function standInUI(id, band, row)
    return {
        view = function(_, rack)
            seen[id] = { count = Rack.count(rack), own = #rack.pieces }
            local pieces = {}
            for _, piece in ipairs(rack.pieces) do table.insert(pieces, { name = id .. piece.id }) end
            return { band = { id, id, band }, stationRows = { { "Wind", "breeze" }, { row, id } }, pieces = pieces,
                notes = { "shared note", id .. " note" }, holding = { kind = "cells", share = Rack.count(rack) / 10,
                parts = { { pattern = id } } }, waitText = id .. " waits" }
        end,
        hangGroups = function() return {} end,
        dropJudge = function(rack, _, _, items)
            local take = {}
            for _, thing in ipairs(items) do
                if Rack.count(rack) + #take < 4 then table.insert(take, thing) end
            end
            return { take = take, lines = { id .. " " .. #take }, cells = #take, pattern = id }
        end,
        waitText = function(rack) return id .. " waits on " .. #rack.pieces end,
    }
end
RackUI.kind("herbs", standInUI("herbs", InfoWindow.BAND_WORKING, "HerbRow"))
RackUI.kind("roots", standInUI("roots", InfoWindow.BAND_AT_RISK, "RootRow"))
local mixed = {}
Rack.hang(mixed, item("Mod.Herb", 1), "Open", 100)
local alone = RackUI.viewOf(nil, mixed, "Open")
check("one kind on a rack: its own view, as it was", alone.band[1] == "herbs" and #alone.pieces == 1 and seen.herbs.count == 1)
Rack.hang(mixed, item("Mod.Root", 2), "Open", 100)
Rack.hang(mixed, item("Mod.Herb", 1), "Open", 100)
local both = RackUI.viewOf(nil, mixed, "Open")
check("each kind sees its own pieces and counts the whole rack", seen.herbs.own == 2 and seen.herbs.count == 3
    and seen.roots.own == 1 and seen.roots.count == 3)
check("together: the worst band, every piece, rows and notes once, every kind's cell parts",
    both.band[1] == "roots" and #both.pieces == 3 and #both.stationRows == 3 and #both.notes == 3
    and #both.holding.parts == 2 and #both.allIds == 3)
check("Take Done's wait: the first hung kind's, on its own pieces", RackUI.waitText(mixed) == "herbs waits on 2")
local dropped = RackUI.dropJudge(mixed, FRAME, "Open", { item("Mod.Root", 1), item("Mod.Herb", 1), item("Mod.Herb", 1) })
check("a drag: each kind its own items, after what the kinds before it took", #dropped.take == 1
    and dropped.lines[1] == "herbs 1" and dropped.lines[2] == "roots 0" and dropped.pattern == "herbs")

-- An item no kind takes (Pasta Dough before it is cut, a stomach not yet salted): refused in its own words, never
-- judged by the first kind's rules (user, 2026-12-15: dough on the frame read Dairy's "salt it first").
local function stranger(fullType, name)
    local made = item(fullType, 1)
    function made:getDisplayName() return name end
    return made
end
local alien = RackUI.dropJudge(mixed, FRAME, "Open", { stranger("Mod.Rock", "Rock"), stranger("Mod.Rock", "Rock") })
check("an item no kind takes: no kind judges it; it doesn't hang on a rack, said once", #alien.take == 0
    and #alien.lines == 1 and alien.lines[1] == "Rock doesn't hang on a rack" and alien.refused == alien.lines[1])
local herbsUI = standInUI("herbs", InfoWindow.BAND_WORKING, "HerbRow")
herbsUI.refuseItem = function(thing) return thing:getFullType() == "Mod.Seedling" and "grow it first" or nil end
RackUI.kind("herbs", herbsUI)
local young = RackUI.dropJudge(mixed, FRAME, "Open", { stranger("Mod.Seedling", "Seedling"), item("Mod.Herb", 1) })
check("a kind that knows the item says why (refuseItem); what a kind takes still hangs", young.lines[1] == "grow it first"
    and #young.take == 1)

H.done()
