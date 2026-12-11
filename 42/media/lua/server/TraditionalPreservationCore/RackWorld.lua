-- Traditional Preservation core: the racks in the world (Rack.lua; Fish & Meat's World until 0.1.85). Brings the
-- pieces on each loaded rack (Drying Frame, Hanging Beam, Gantry) and in each Smokehouse up to now, and shows what hangs
-- on each rack: a sprite a spot, each its kind's art. SpriteOverlayConfig can't show one sprite per piece, so this
-- reads each station and layers sprites itself.
if isClient() then return end

local Rack = require "TraditionalPreservationCore/Rack"
local Station = require "TraditionalPreservationCore/Station"
local Smokehouse = require "TraditionalPreservationCore/Smokehouse"
local Tiles = require "TraditionalPreservationCore/Tiles"

TraditionalPreservationCoreRack = TraditionalPreservationCoreRack or {}
local World = TraditionalPreservationCoreRack

local FACE_COUNT = Tiles.FACE_COUNT

-- A rack: its pieces brought up to now at its place, each spot drawn by its kind (Rack.spots; empty spots draw
-- nothing).
local function refreshRack(station, sessionState)
    local hanger = sessionState.hanger
    local looks, kinds = Rack.spots(Rack.now(station), hanger)
    local names, signature = {}, {}
    for slot = 1, hanger.stacks do
        local look = looks[slot]
        signature[slot] = tostring(look)
        if look then table.insert(names, kinds[slot].sprite(hanger, look, slot, sessionState.faceIndex)) end
    end
    Station.showSprites(station, sessionState, table.concat(signature, ","), names)
end

-- The Smokehouse: its pieces brought up to now (Rack.now: its place and the joined Stone Hearth's fire) on the back
-- left tile, the one that keeps the record (Smokehouse.recordTile), so the shed steps once. It is closed: its own
-- look is the Smokehouse's, the door's finished pieces from Rack's count (Smokehouse.countsFinished).
local function refreshChamber(station)
    local _, part, col = Smokehouse.tileOf(station)
    if part == 0 and col == 0 then Rack.now(station) end
end

local function refresh(station, sessionState)
    if sessionState.chamber then return refreshChamber(station) end
    return refreshRack(station, sessionState)
end

local function newSessionState(station)
    if Smokehouse.isChamber(station) then return { chamber = true } end
    local index = Rack.spriteIndex(station)
    if not index then return nil end
    return { rack = true, hanger = Rack.hangerFor(index), faceIndex = index % FACE_COUNT }
end

local sprites = {}
for _, name in ipairs(Rack.SPRITES) do table.insert(sprites, name) end
for _, name in ipairs(Tiles.CHAMBERS) do table.insert(sprites, name) end

-- scan: a rack built this session is found as soon as a player is near, not only once something hangs on it (user,
-- 2026-12-26: new empty Hanging Beams in the basement missed the station report). newSessionState turns down
-- anything else by its sprite.
local tracker = Station.tracker({ sprites = sprites, newSessionState = newSessionState, refresh = refresh, scan = true })

World.track = tracker.track

-- Redraws a tracked station now, without waiting for the next tick, e.g. after a player hangs a piece. One built this
-- session is tracked from here on: it hasn't been through the map loader.
function World.refresh(station)
    local sessionState = Rack.isHanger(station) and tracker.track(station) or tracker.sessionStateOf(station)
    if sessionState then refresh(station, sessionState) end
end

tracker.start()
