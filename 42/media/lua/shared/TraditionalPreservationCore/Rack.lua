-- Traditional Preservation core: the racks (Fish & Meat's until Core 0.1.85; ROADMAP section 9), the Drying Frame, the
-- Hanging Beam and the Gantry, and the Smokehouse's chamber as a fourth hanger (closed, on its record tile). Each
-- piece hangs on its own, with its own clock: a rack takes up to its total weight and its count of pieces, none heavier
-- than its heaviest. A finished piece waits on the rack until taken. The record sits in the rack's movableData
-- (Rack.KEY); a rack holding anything stays where it is.
--
-- What hangs is registered by the mods: Rack.kind{...}. Core keeps the record, the room, the ids, the hours a piece
-- stood still and the hour it finished, the place it hangs in and the spots it shows in; a kind keeps what it takes,
-- its pieces' state, their drying on its own ledger, what comes off and its art. Its menu and window are RackUI's,
-- the hand jobs TPRack's, the tracking and looks RackWorld's.
local Station = require "TraditionalPreservationCore/Station"
local Weather = require "TraditionalPreservationCore/Weather"
local Smokehouse = require "TraditionalPreservationCore/Smokehouse"
local Tiles = require "TraditionalPreservationCore/Tiles"

local Rack = {}

Rack.KEY = "tpRack"   -- a rack's record in its movableData (the chamber's on its record tile)
-- A game weight is a float: a limit is passed only by more than this.
Rack.WEIGHT_SLACK = 1e-4

-- Each rack's room: its total weight, its heaviest piece and its most pieces, all kg.
Rack.LIMITS = {
    frame = { total = 20, heaviest = 2.5, pieces = 200 },
    medium = { total = 60, heaviest = 5, pieces = 48 },
    large = { total = 100, heaviest = 15, pieces = 12 },
    chamber = { total = 90, heaviest = 15, pieces = 150 },
}

-- Every rack by its first tile (face S; face E is the next): its name and its spots (stacks: the drawing's shares,
-- Rack.spots), from Tiles.lua. The Smokehouse's chamber is closed: nothing hangs in sight.
Rack.HANGERS = {}
Rack.SPRITES = {}
for name, tileRack in pairs(Tiles.RACKS or {}) do
    Rack.HANGERS[tileRack.base] = { name = name, base = tileRack.base, stacks = tileRack.stacks }
end
for _, name in ipairs(Tiles.RACK_SPRITES or {}) do table.insert(Rack.SPRITES, name) end
Rack.CHAMBER = { name = "chamber", closed = true }

-- The kinds, in the order registered, and by id.
local KINDS, KIND_BY_ID = {}, {}

-- Registers what hangs. kind: { id, owner (the mod's name), takes(item) (true for an item of this kind), refusal(item,
-- hanger, place) (why it can't hang there, a word, or nil; asked before the room), piece(item, place, now, ...) (its
-- record: weight, fullType and anything the kind reads; Core adds kind, id, lastLook), update(piece, place, now, fire,
-- ...) (brings it up to now; returns true if it dried at all since the last look), finished(piece) (true once done:
-- asked after the look), progress(piece) (share done and whether it rotted), output(piece, now) (the item it comes
-- off as, done or not), outputType(piece) (its full type, for an icon), group(piece) (what it shows with: one kind of
-- look a spot), spot(pieces, hanger) (the look of a spot holding these pieces of one group), sprite(hanger, look,
-- slot, faceIndex) (that look's sprite name) }. Anything after now in update comes from the caller (a test's ledger).
function Rack.kind(kind)
    assert(type(kind) == "table" and kind.id, "Rack.kind: needs an id")
    assert(not KIND_BY_ID[kind.id], "Rack.kind: kind " .. tostring(kind.id) .. " is already registered")
    for _, field in ipairs({ "takes", "refusal", "piece", "update", "finished", "progress", "output", "outputType", "group", "spot", "sprite" }) do
        assert(kind[field], "Rack.kind " .. kind.id .. ": needs " .. field)
    end
    kind.owner = kind.owner or kind.id
    table.insert(KINDS, kind)
    KIND_BY_ID[kind.id] = kind
    return kind
end

function Rack.kinds()
    return KINDS
end

-- The kind that takes an item, or nil.
function Rack.kindFor(item)
    for _, kind in ipairs(KINDS) do
        if kind.takes(item) then return kind end
    end
end

-- A piece's kind: its own, or the first registered (a record from before kinds were saved on it).
function Rack.kindOf(piece)
    return piece and KIND_BY_ID[piece.kind] or KINDS[1]
end

-- A rack's count and weight: its pieces, and on a kind's own rack (Rack.own) everything else on it too.
function Rack.count(rack)
    return #(rack.pieces or {}) + (rack.others and rack.others.count or 0)
end

function Rack.weight(rack)
    local weight = rack.others and rack.others.weight or 0
    for _, piece in ipairs(rack.pieces or {}) do weight = weight + piece.weight end
    return weight
end

-- The ids of the kinds hanging on a rack, in the order each first hung.
function Rack.kindsOn(rack)
    local ids, seen = {}, {}
    for _, piece in ipairs(rack.pieces or {}) do
        local id = Rack.kindOf(piece).id
        if not seen[id] then
            seen[id] = true
            table.insert(ids, id)
        end
    end
    return ids
end

-- A kind's own rack: its pieces only (the same records), the rest counted in others { count, weight } so the room
-- reads the whole rack; extra { count, weight } adds more (what a drag hands another kind first). For a kind's view
-- and judge, which read their own pieces' state.
function Rack.own(rack, kindId, extra)
    local own = { pieces = {}, nextId = rack.nextId,
        others = { count = extra and extra.count or 0, weight = extra and extra.weight or 0 } }
    for _, piece in ipairs(rack.pieces or {}) do
        if Rack.kindOf(piece).id == kindId then
            table.insert(own.pieces, piece)
        else
            own.others.count, own.others.weight = own.others.count + 1, own.others.weight + piece.weight
        end
    end
    return own
end

-- Whether one more piece of weight fits under total, given what is on it already.
function Rack.hasRoom(total, onRack, weight)
    return onRack + weight <= total
end

-- Why this item can't hang on this rack now, or nil: "NotForRack" (no kind takes it), the kind's own word (the item,
-- then the place), then the room: "TooHeavy" or "Full".
function Rack.refusal(rack, hanger, place, item)
    local kind = Rack.kindFor(item)
    if not kind then return "NotForRack" end
    local refusal = kind.refusal(item, hanger, place)
    if refusal then return refusal end
    local limits = Rack.LIMITS[hanger.name]
    local weight = item:getActualWeight()
    if weight > limits.heaviest then return "TooHeavy" end
    if Rack.count(rack) >= limits.pieces or not Rack.hasRoom(limits.total, Rack.weight(rack), weight) then return "Full" end
    return nil
end

-- Hangs an item at place: its kind's record, with an id of its own on this rack (pieces are taken by id: a queue of
-- takes doesn't shift). Anything after now goes to the kind's piece. Returns the piece.
function Rack.hang(rack, item, place, now, ...)
    local kind = Rack.kindFor(item)
    local piece = kind.piece(item, place, now, ...)
    piece.kind = kind.id
    rack.nextId = (rack.nextId or 0) + 1
    piece.id = rack.nextId
    piece.lastLook = now
    rack.pieces = rack.pieces or {}
    table.insert(rack.pieces, piece)
    return piece
end

function Rack.done(piece)
    return piece.doneHour ~= nil
end

-- A piece's share done (0 to 1) and whether it rotted, by its kind.
function Rack.progress(piece)
    return Rack.kindOf(piece).progress(piece)
end

-- Brings every hanging piece up to now at place, the rack's place at this look (in the Smokehouse, fire is the joined
-- Stone Hearth's: its fireModData, or nil; by a fire elsewhere, Rack.firesideOf's after the kinds' first argument). A piece done stops there, its hour kept: from then it ages as food does. A
-- piece that didn't dry at all since the last look counts those hours as stalled (its kind reads them when it comes
-- off early). A piece hung before pieces had ids gets one here. Anything after fire goes to the kinds' update.
function Rack.update(rack, place, now, fire, ...)
    for _, piece in ipairs(rack.pieces or {}) do
        if not piece.id then
            rack.nextId = (rack.nextId or 0) + 1
            piece.id = rack.nextId
        end
        if not Rack.done(piece) then
            local kind = Rack.kindOf(piece)
            local moved = kind.update(piece, place, now, fire, ...)
            local elapsed = now - (piece.lastLook or piece.hour or now)
            if elapsed > 0 and not moved then piece.stalled = (piece.stalled or 0) + elapsed end
            piece.lastLook = now
            if kind.finished(piece) then piece.doneHour = now end
        end
    end
end

-- The ids of the pieces done (doneOnly) or of every piece, in hang order.
function Rack.pieceIds(rack, doneOnly)
    local ids = {}
    for _, piece in ipairs(rack.pieces or {}) do
        if not doneOnly or Rack.done(piece) then table.insert(ids, piece.id) end
    end
    return ids
end

-- Takes the piece with this id off the rack; returns it, or nil if it is gone.
function Rack.take(rack, id)
    for index, piece in ipairs(rack.pieces or {}) do
        if piece.id == id then return table.remove(rack.pieces, index) end
    end
end

-- What a piece taken off gives: its kind's item, done or not.
function Rack.output(piece, now)
    return Rack.kindOf(piece).output(piece, now)
end

function Rack.outputType(piece)
    return Rack.kindOf(piece).outputType(piece)
end

-- What shows on the rack: a spot each total / spots kg, as many in use as the weight hung fills. The spots in use are
-- shared out by group (a kind's own: Fish & Meat's salt fish, gutted fish, meat), so a mixed rack shows each: every
-- group gets one spot, the rest go one by one to the group with the most weight a spot; a rack with more groups than
-- spots (a Gantry's 2) shows its heaviest. Groups stand in the order they were first hung; within a group its pieces
-- fill its spots by weight in hang order, a piece in every spot its weight reaches into. Returns each spot's look (its
-- kind's spot, nil for an empty spot) and each spot's kind.
local function rackGroups(rack)
    local groups, byKey, total = {}, {}, 0
    for _, piece in ipairs(rack.pieces or {}) do
        local kind = Rack.kindOf(piece)
        local key = kind.id .. ":" .. tostring(kind.group(piece))
        local group = byKey[key]
        if not group then
            group = { kind = kind, pieces = {}, weight = 0, order = #groups + 1 }
            byKey[key] = group
            table.insert(groups, group)
        end
        table.insert(group.pieces, piece)
        group.weight, total = group.weight + piece.weight, total + piece.weight
    end
    return groups, total
end

-- Shares used spots among groups: the heaviest groups when there are more groups than spots, one each, then the rest
-- one at a time to the group with the most weight a spot (ties to the first hung). Kept in first-hung order.
local function shareSpots(groups, used)
    if #groups > used then
        table.sort(groups, function(a, b)
            if a.weight ~= b.weight then return a.weight > b.weight end
            return a.order < b.order
        end)
        for i = #groups, used + 1, -1 do table.remove(groups, i) end
        table.sort(groups, function(a, b) return a.order < b.order end)
    end
    for _, group in ipairs(groups) do group.spots = 1 end
    for _ = #groups + 1, used do
        local best
        for _, group in ipairs(groups) do
            if not best or group.weight / group.spots > best.weight / best.spots then best = group end
        end
        best.spots = best.spots + 1
    end
    return groups
end

function Rack.spots(rack, hanger)
    local groups, total = rackGroups(rack)
    if #groups == 0 then return {}, {} end
    local spotWeight = Rack.LIMITS[hanger.name].total / hanger.stacks
    local used = math.min(hanger.stacks, math.max(math.ceil(total / spotWeight - Rack.WEIGHT_SLACK), #groups, 1))
    local bySpot, kindBySpot, offset = {}, {}, 0
    for _, group in ipairs(shareSpots(groups, used)) do
        local from = 0
        for _, piece in ipairs(group.pieces) do
            local to = from + piece.weight
            local first = math.min(math.floor(from / group.weight * group.spots) + 1, group.spots)
            local last = math.min(math.max(math.ceil(to / group.weight * group.spots - Rack.WEIGHT_SLACK), first), group.spots)
            for spot = offset + first, offset + last do
                bySpot[spot] = bySpot[spot] or {}
                kindBySpot[spot] = group.kind
                table.insert(bySpot[spot], piece)
            end
            from = to
        end
        offset = offset + group.spots
    end
    local looks = {}
    for spot = 1, hanger.stacks do
        if bySpot[spot] then looks[spot] = kindBySpot[spot].spot(bySpot[spot], hanger) end
    end
    return looks, kindBySpot
end

-- Engine side

-- The rack a sprite index (of TP Core's tileset) belongs to, whichever way it faces, or nil.
function Rack.hangerFor(spriteIndex)
    return Rack.HANGERS[spriteIndex - spriteIndex % 2]
end

-- A rack's own sprite index (of TP Core's tileset), or nil for anything else.
local SPRITE_INDEX = {}
for _, name in ipairs(Rack.SPRITES) do SPRITE_INDEX[name] = tonumber(string.sub(name, #Tiles.PREFIX + 1)) end
function Rack.spriteIndex(isoObject)
    local sprite = isoObject and isoObject:getSprite()
    local name = sprite and sprite:getName()
    return name and SPRITE_INDEX[name]
end

-- The hanger of a station: one of the three racks, or either tile of the Smokehouse; nil for anything else.
function Rack.hangerOf(isoObject)
    local index = Rack.spriteIndex(isoObject)
    if index then return Rack.hangerFor(index) end
    if Smokehouse.isChamber(isoObject) then return Rack.CHAMBER end
end

-- Whether an object is one of the three racks (not the Smokehouse: its pieces share the racks' record and menu, but it
-- is closed, on four tiles, and draws its own look).
function Rack.isRack(isoObject)
    return Rack.spriteIndex(isoObject) ~= nil
end

-- Whether an object takes hanging pieces: a rack or the Smokehouse.
function Rack.isHanger(isoObject)
    return Rack.isRack(isoObject) or Smokehouse.isChamber(isoObject)
end

-- A rack's record; the Smokehouse's on its record tile (Smokehouse.recordTile), whichever tile is asked.
function Rack.of(station)
    if Smokehouse.isChamber(station) then station = Smokehouse.recordTile(station) end
    local modData = Station.movableData(station)
    modData[Rack.KEY] = modData[Rack.KEY] or {}
    return modData[Rack.KEY]
end

-- The Smokehouse's door look counts the finished pieces in it.
Smokehouse.countsFinished(function(recordTile)
    local modData = recordTile:getModData().movableData
    local rack = modData and modData[Rack.KEY]
    return rack and #Rack.pieceIds(rack, true) or 0
end)

-- Where a rack's pieces hang: the Smokehouse's place is always Smokehouse.PLACE, a rack's where it stands.
function Rack.place(station)
    local hanger = Rack.hangerOf(station)
    if hanger and hanger.closed then return Smokehouse.PLACE end
    return Weather.placeOf(station)
end

-- A rack's record brought up to now at the place it stands, and that place; the Smokehouse's pieces count the joined
-- Stone Hearth's fire.
function Rack.now(station)
    local rack, place = Rack.of(station), Rack.place(station)
    local now = getGameTime():getWorldAgeHours()
    local shed = place == Smokehouse.PLACE
    local fireside = not shed and Rack.firesideOf(station, now) or nil
    -- Kept on the rack too, so its window shows the fire even with nothing hanging (rack.fireside, or nil).
    rack.fireside = fireside
    Rack.update(rack, place, now, shed and Smokehouse.fireOf(station) or nil, nil, fireside)
    return rack, place
end

-- A rack by a fire (Fireside: a lit or banked fire within its radius on the same floor): { mode = "Banked" or
-- "Stoked", untilHour (when its fuel runs out, nil for no count) }, or nil. A kind's update gets it after the ledger
-- argument; the pieces count the fire's warmth for the hours it lasts (Fish & Meat's F.placeGain).
function Rack.firesideOf(station, now)
    local Fireside = require "TraditionalPreservationCore/Fireside"
    local Fire = require "TraditionalPreservationCore/Fire"
    local firePlace, fire = Fireside.placeOf(station)
    if not fire then return nil end
    local hours = Fire.fuelHours(fire)
    return { mode = Fire.isBanked(fire) and "Banked" or "Stoked", untilHour = hours and now + hours or nil, place = firePlace }
end

return Rack
