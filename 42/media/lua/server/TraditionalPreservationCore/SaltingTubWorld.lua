-- Traditional Preservation core: the Salting Tub in the world (SaltingTub.lua; Fish & Meat's World until 0.1.82). Brings
-- each loaded tub's batch up to now at its place (Weather.placeOf: the place it stands in now counts for the time since
-- the last look; never "by a fire") and shows what is in it: the board and stones while it cures or holds cured
-- pieces, the top layer of a tub being packed (its kind's art), nothing when empty.
if isClient() then return end

local SaltingTub = require "TraditionalPreservationCore/SaltingTub"
local Station = require "TraditionalPreservationCore/Station"
local Weather = require "TraditionalPreservationCore/Weather"
local Tiles = require "TraditionalPreservationCore/Tiles"

TraditionalPreservationCoreSaltingTub = TraditionalPreservationCoreSaltingTub or {}
local World = TraditionalPreservationCoreSaltingTub

-- Brings a tub's batch up to now. Returns the tub's record.
function World.updateTub(station)
    local tub = SaltingTub.of(station)
    tub.place = Weather.placeOf(station)
    SaltingTub.update(tub, getGameTime():getWorldAgeHours())
    return tub
end

-- The sprite over a tub facing face (0 S, 1 E): the board and stone from the start until Unseal, a packing batch's
-- top layer (its kind's look), or nil.
function World.tubSprite(tub, face)
    local stage = SaltingTub.stage(tub)
    if stage == SaltingTub.CURING or stage == SaltingTub.DONE then return Tiles.PREFIX .. (SaltingTub.WEIGHTED + face) end
    if stage == SaltingTub.PACKING then
        local kind = SaltingTub.batchKind(tub)
        return kind and kind.look and kind.look(tub, face) or nil
    end
    return nil
end

local function newSessionState(isoObject)
    local face = SaltingTub.faceOf(isoObject)
    return face and { face = face } or nil
end

local function refresh(station, sessionState)
    local sprite = World.tubSprite(World.updateTub(station), sessionState.face)
    Station.showSprites(station, sessionState, tostring(sprite), sprite and { sprite } or {})
end

local tracker = Station.tracker({ sprites = SaltingTub.SPRITES, newSessionState = newSessionState, refresh = refresh })

World.track = tracker.track

-- Redraws a tub now, without waiting for the next tick (after a put, a start or a take). One built this session is
-- tracked from here on: it hasn't been through the map loader.
function World.refresh(station)
    local sessionState = SaltingTub.isTub(station) and tracker.track(station) or tracker.sessionStateOf(station)
    if sessionState then refresh(station, sessionState) end
end

tracker.start()
