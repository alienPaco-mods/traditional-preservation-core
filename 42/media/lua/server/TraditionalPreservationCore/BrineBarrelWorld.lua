-- Traditional Preservation core: the Brine Barrel in the world (BrineBarrel.lua; Fruits and Vegetables' World until
-- 0.1.83). Brings each loaded barrel's batch up to now at the place it was seen in last (by a fire too: Fire's
-- places), by its kind's clock, and shows what is in it: the cloth, board and stone (or lid) while the press is on, the top
-- of an open barrel's batch (its kind's art), nothing when it is empty or holds only brine. The batch sits in the
-- barrel's movableData, so it goes with a barrel picked up.
if isClient() then return end

local BrineBarrel = require "TraditionalPreservationCore/BrineBarrel"
local Station = require "TraditionalPreservationCore/Station"
local Fire = require "TraditionalPreservationCore/Fire"
local Tiles = require "TraditionalPreservationCore/Tiles"
local log = require "TraditionalPreservationCore/Log"

TraditionalPreservationCoreBrineBarrel = TraditionalPreservationCoreBrineBarrel or {}
local World = TraditionalPreservationCoreBrineBarrel

local function squareKey(station)
    local square = station:getSquare()
    return square and (square:getX() .. "," .. square:getY() .. "," .. square:getZ())
end

-- Brings a barrel's batch up to now: the time since the last look counts at the place it was seen in then (by a
-- fire while the fuel it had then lasts; a barrel moved since, where it stands now). Then notes where it is and its
-- fire. Returns the barrel's record.
function World.updateBarrel(station)
    local barrel = BrineBarrel.of(station)
    local now = getGameTime():getWorldAgeHours()
    local place, fire = Fire.placeOf(station)
    local here = squareKey(station)
    local before = BrineBarrel.stage(barrel)
    local kind = BrineBarrel.batchKind(barrel)
    if kind then BrineBarrel.update(barrel, kind.getLedger(), barrel.at == here and barrel.place or place) end
    barrel.place, barrel.at = place, here
    Fire.noteFire(barrel, station, fire, now)
    local after = BrineBarrel.stage(barrel)
    if after ~= before then log("TP", "barrel %s -> %s, %s", before, after, place) end
    return barrel
end

-- The sprite over a barrel facing face (0 S, 1 E): the cloth, board and stone while the press is on (from Salt and
-- Compress until Unseal; the cloth and board alone for a lid-only seal), else its kind's look of what is in it, or nil.
function World.barrelSprite(barrel, face)
    if BrineBarrel.pressed(barrel) then
        return Tiles.PREFIX .. ((barrel.lid and Tiles.BARREL_LIDDED or BrineBarrel.WEIGHTED) + face)
    end
    -- Covered with a plank: the round board on the rim.
    if barrel.cover then return Tiles.PREFIX .. (Tiles.BARREL_COVERED + face) end
    local kind = BrineBarrel.batchKind(barrel)
    return kind and kind.look and kind.look(barrel, face) or nil
end

local function refresh(station, sessionState)
    local sprite = World.barrelSprite(World.updateBarrel(station), sessionState.face)
    Station.showSprites(station, sessionState, tostring(sprite), sprite and { sprite } or {})
end

local function newSessionState(isoObject)
    local face = BrineBarrel.faceOf(isoObject)
    return face and { face = face } or nil
end

-- A barrel just built or put down isn't known to the map loader, so the tracker looks for new ones round each player.
local tracker = Station.tracker({ sprites = BrineBarrel.SPRITES, newSessionState = newSessionState, refresh = refresh, scan = true })

World.track = tracker.track

-- Redraws a tracked barrel now, without waiting for the next tick, e.g. after packing.
function World.refresh(station)
    local sessionState = tracker.track(station)
    if sessionState then refresh(station, sessionState) end
end

-- Every tracked barrel that is loaded, for a mod's console.
function World.barrels()
    local barrels = {}
    for station in pairs(tracker.tracked) do
        if Station.isLoaded(station) then table.insert(barrels, station) end
    end
    return barrels
end

tracker.start()
