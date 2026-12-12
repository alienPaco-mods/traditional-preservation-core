-- Traditional Preservation core: the Base Ledger's sightings (ROADMAP section 12). The ledger lists what the player
-- last saw round a desk, not what is there now: each station, each container looked in and the food and fluids placed
-- on a floor are written down when seen, stamped with the hour, and kept in the save's global ModData by their tile.
-- Only within REACH tiles of a Base Ledger desk, on any floor, so the save keeps no notes of the wider map. Old
-- sightings never expire; a station gone, or a container emptied away, is struck out when the player is near its
-- tile again. The looking is the client's (BaseLedgerLook); the window reads these.
--   kept.desks[tile]     { x, y, z }
--   kept.stations[tile]  a station's sighting: { x, y, z, seenAt, title, room, icon, band = { word, text, rank }, lines,
--                        times, note }: times are the window's own (StationReport), so its lines can be said as of
--                        now; note its first holding's line, icon its Station block's
--   kept.stores[tile]    a container's: { x, y, z, seenAt, name, named (the player named it), room, lookedIn, foods }; a floor's food and the fluid
--                        in placed containers are the tile's "placed" store (STORE_PLACED)
-- A food row (BaseLedgerLook.foodsIn): { name, count, kcal, place, staleAt, rottenAt, staleNow, rotten, notAgeing,
-- keepsForever, baseStaleDays, baseRottenDays, basementStaleDays, basementRottenDays }, times in world hours.
local BaseLedger = {}

BaseLedger.MOD_DATA = "TraditionalPreservationCoreBaseLedger"
BaseLedger.REACH = 50            -- tiles round a desk, any floor (user, session 96: 30 left out an outdoor hearth)
BaseLedger.SIGHT = 3             -- a station, or food on a floor, is seen within this many tiles on the player's floor
BaseLedger.RESIGHT_HOURS = 1 / 6 -- one in sight is written down again at most every 10 game minutes
BaseLedger.STORE_PLACED = "placed"

function BaseLedger.kept()
    local kept = ModData.getOrCreate(BaseLedger.MOD_DATA)
    kept.desks = kept.desks or {}
    kept.stations = kept.stations or {}
    kept.stores = kept.stores or {}
    return kept
end

function BaseLedger.tile(x, y, z, part)
    local tile = string.format("%d,%d,%d", x, y, z)
    return part and tile .. "," .. part or tile
end

function BaseLedger.addDesk(x, y, z)
    BaseLedger.kept().desks[BaseLedger.tile(x, y, z)] = { x = x, y = y, z = z }
end

function BaseLedger.removeDesk(x, y, z)
    BaseLedger.kept().desks[BaseLedger.tile(x, y, z)] = nil
end

-- The desk whose reach holds x, y (any floor), or nil.
function BaseLedger.deskReaching(x, y)
    for _, desk in pairs(BaseLedger.kept().desks) do
        if math.abs(desk.x - x) <= BaseLedger.REACH and math.abs(desk.y - y) <= BaseLedger.REACH then return desk end
    end
end

local function now()
    return getGameTime():getWorldAgeHours()
end

-- Whether a station at x, y, z is due to be written down again (never seen, or seen RESIGHT_HOURS ago).
function BaseLedger.stationDue(x, y, z)
    local sighting = BaseLedger.kept().stations[BaseLedger.tile(x, y, z)]
    return not sighting or now() - (sighting.seenAt or 0) >= BaseLedger.RESIGHT_HOURS
end

function BaseLedger.seeStation(x, y, z, sighting)
    sighting.x, sighting.y, sighting.z, sighting.seenAt = x, y, z, now()
    BaseLedger.kept().stations[BaseLedger.tile(x, y, z)] = sighting
end

-- part: nil for the containers on the tile, STORE_PLACED for what stands on its floor.
function BaseLedger.storeDue(x, y, z, part)
    local sighting = BaseLedger.kept().stores[BaseLedger.tile(x, y, z, part)]
    return not sighting or not sighting.lookedIn or now() - (sighting.seenAt or 0) >= BaseLedger.RESIGHT_HOURS
end

function BaseLedger.seeStore(x, y, z, part, sighting)
    sighting.x, sighting.y, sighting.z, sighting.seenAt, sighting.lookedIn = x, y, z, now(), true
    BaseLedger.kept().stores[BaseLedger.tile(x, y, z, part)] = sighting
end

-- A container passed but not looked in: listed as one to look in, unless it has been already.
function BaseLedger.findStore(x, y, z, name, room, named)
    local stores, tile = BaseLedger.kept().stores, BaseLedger.tile(x, y, z)
    if stores[tile] then return end
    stores[tile] = { x = x, y = y, z = z, name = name, named = named or nil, room = room, lookedIn = false, foods = {} }
end

-- After a look round x, y on floor z within radius: strikes out the stations and stores on those tiles that weren't
-- there (stationTiles, storeTiles: sets of the tiles found, as BaseLedger.tile gives them).
function BaseLedger.strikeOut(x, y, z, radius, stationTiles, storeTiles)
    local kept = BaseLedger.kept()
    local function inSight(sighting)
        return sighting.z == z and math.abs(sighting.x - x) <= radius and math.abs(sighting.y - y) <= radius
    end
    for tile, sighting in pairs(kept.stations) do
        if inSight(sighting) and not stationTiles[tile] then kept.stations[tile] = nil end
    end
    for tile, sighting in pairs(kept.stores) do
        if inSight(sighting) and not storeTiles[tile] then kept.stores[tile] = nil end
    end
end

return BaseLedger
