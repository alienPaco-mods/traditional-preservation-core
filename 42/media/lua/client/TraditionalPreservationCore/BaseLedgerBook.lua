-- Traditional Preservation core: the Base Ledger's notes (BaseLedger.kept) read as the window lists them, as of now.
-- Read-only, no drawing: the window (BaseLedgerUI) draws what these give, the tests check them.
--   stations(kept, now)  each station seen, its band and note said as of now (StationReport.aged), most urgent first
--   upcoming(stations)   the work their band times say, within 24 hours, within 7 days and later
--   larder(kept, now)    the food and fluids noted: going off within 48 hours, stale or rotten, keeping (soonest
--                        first), not ageing where they are, and the kcal totals by why they keep
--   coverage(kept, now)  how fresh the notes are: seen within a day, 1 to 3 days ago, older, and not looked in
local StationReport = require "TraditionalPreservationCore/StationReport"
local FluidAgeing = require "TraditionalPreservationCore/FluidAgeing"
local BaseLedger = require "TraditionalPreservationCore/BaseLedger"

local BaseLedgerBook = {}

BaseLedgerBook.DAY, BaseLedgerBook.WEEK = 24, 24 * 7   -- Upcoming work's spans, in hours
BaseLedgerBook.GOING_OFF = 48                           -- the Larder's "going off" reach, in hours
BaseLedgerBook.RECENT, BaseLedgerBook.OLD = 24, 72      -- coverage: within a day, 1 to 3 days, older

-- The bands by rank, most urgent first (InfoWindow.bandRank: at risk 3, waiting 2, working 1, idle 0).
BaseLedgerBook.RANKS = { 3, 2, 1, 0 }

local function hoursLeft(times, text, hoursAgo)
    local soonest
    for _, time in ipairs(times or {}) do
        if text:find(time.text, 1, true) then
            local left = time.hours - hoursAgo
            if not soonest or left < soonest then soonest = left end
        end
    end
    return soonest
end

-- The times a band says that are work coming: all but a keeping time (UI.keepTime: an opened barrel's "keeps about 71
-- days here" is no work; user, session 96), which counts only in an At risk band (how long before it spoils).
BaseLedgerBook.AT_RISK = 3

local function workTimes(times, rank)
    if rank == BaseLedgerBook.AT_RISK then return times end
    local work = {}
    for _, time in ipairs(times or {}) do
        if time.formatter ~= "keepTime" then table.insert(work, time) end
    end
    return work
end

-- A station's sighting as of now: { tile, x, y, z, title, room, icon, rank, word, text, note, lines, hoursAgo, left
-- (hours to the soonest work time its band says, nil for none; 0 or less once run out), ranOut }.
function BaseLedgerBook.station(tile, sighting, now)
    local hoursAgo = math.max(now - (sighting.seenAt or now), 0)
    local band = sighting.band or {}
    local times = sighting.times
    local text = band.text or ""
    local aged = StationReport.aged({ text, sighting.note or "" }, times, hoursAgo)
    local lines = StationReport.aged(sighting.lines or {}, times, hoursAgo)
    local left = hoursLeft(workTimes(times, band.rank or 1), text, hoursAgo)
    return { tile = tile, x = sighting.x, y = sighting.y, z = sighting.z, title = sighting.title or "?",
        room = BaseLedgerBook.roomName(sighting.room),
        icon = sighting.icon, rank = band.rank or 1, word = band.word or "", text = aged[1],
        note = aged[2] ~= "" and aged[2] or nil, lines = lines, hoursAgo = hoursAgo, left = left,
        ranOut = left ~= nil and left <= 0 }
end

-- Every station noted, most urgent first: by rank, then the soonest time, then the title, then west to east.
function BaseLedgerBook.stations(kept, now)
    local list = {}
    for tile, sighting in pairs(kept.stations or {}) do table.insert(list, BaseLedgerBook.station(tile, sighting, now)) end
    table.sort(list, function(a, b)
        if a.rank ~= b.rank then return a.rank > b.rank end
        local aLeft, bLeft = a.left or math.huge, b.left or math.huge
        if aLeft ~= bLeft then return aLeft < bLeft end
        if a.title ~= b.title then return a.title < b.title end
        if a.x ~= b.x then return (a.x or 0) < (b.x or 0) end
        return (a.y or 0) < (b.y or 0)
    end)
    return list
end

-- The stations by rank: { [rank] = { station, ... } }, each in the order given.
function BaseLedgerBook.byRank(stations)
    local groups = {}
    for _, rank in ipairs(BaseLedgerBook.RANKS) do groups[rank] = {} end
    for _, station in ipairs(stations) do table.insert(groups[station.rank] or groups[1], station) end
    return groups
end

-- The work the stations' bands say is coming, soonest first: { day, week, later }, each a list of the stations, a
-- time run out in day (its text "probably ready now", the window's). A band with no time isn't listed.
function BaseLedgerBook.upcoming(stations)
    local spans = { day = {}, week = {}, later = {} }
    local timed = {}
    for _, station in ipairs(stations) do
        if station.left then table.insert(timed, station) end
    end
    table.sort(timed, function(a, b) return a.left < b.left end)
    for _, station in ipairs(timed) do
        local span = station.left <= BaseLedgerBook.DAY and spans.day or station.left <= BaseLedgerBook.WEEK and spans.week
            or spans.later
        table.insert(span, station)
    end
    return spans
end

-- A map room's name as a player says it: the map's names run words together ("diningroom", "ww_kitchen"). A
-- translation of its own when there is one (IGUI_TraditionalPreservationCore_Room_<name>: the house's rooms), else
-- the name with its last word split off ("Kids Bedroom", "Garage Storage") and underscores as spaces, each word's
-- first letter a capital (user, session 96).
BaseLedgerBook.ROOM_WORDS = { "bedroom", "bathroom", "room", "kitchen", "storage", "store", "office", "dining", "hall",
    "hallway", "garage", "cabinet", "shed", "laundry", "locker", "workshop" }

-- Each word whole, not as captures: the game's gsub gives an empty capture as nil, not "" (ENGINE_NOTES).
local function capitals(name)
    return (name:gsub("%a[%w']*", function(word) return word:sub(1, 1):upper() .. word:sub(2) end))
end

function BaseLedgerBook.roomName(room)
    if not room or room == "" then return nil end
    local own = getTextOrNull("IGUI_TraditionalPreservationCore_Room_" .. room)
    if own then return own end
    return capitals(BaseLedgerBook.splitRoom(room))
end

-- A map room's name split into words, lower case.
function BaseLedgerBook.splitRoom(room)
    local name = room:gsub("^ww_", ""):gsub("_", " ")
    for _, word in ipairs(BaseLedgerBook.ROOM_WORDS) do
        if name == word then return name end
    end
    for _, word in ipairs(BaseLedgerBook.ROOM_WORDS) do
        local before = name:match("^(.-%a)" .. word .. "$")
        if before and not before:find(" $") then return before .. " " .. word end
    end
    return name
end

-- Where a store is, as the Larder's column says it: the name a player gave the container, else its room ("storage";
-- user, session 96: the container's own name is the hover's), else its name (a floor outside: "Floor"). holderOf:
-- the room and the name ("kitchen, Crate"), for the hover.
local function whereOf(store)
    if store.named then return store.name end
    return BaseLedgerBook.roomName(store.room) or store.name or ""
end

local function holderOf(store)
    local room = BaseLedgerBook.roomName(store.room)
    if room then return room .. ", " .. (store.name or "") end
    return store.name or ""
end

-- Why a food row keeps, for the totals: "forever" (fats), "powered" (a powered fridge or freezer), "frozen" (not
-- ageing elsewhere: frozen where it is) or "other".
function BaseLedgerBook.keepsBy(row)
    if row.keepsForever then return "forever" end
    if row.place == FluidAgeing.FREEZER or row.place == FluidAgeing.FRIDGE then return "powered" end
    if row.notAgeing then return "frozen" end
    return "other"
end

-- The Larder as of now. Each row a food row of a store (BaseLedgerLook.foodsIn) with { where, holder, store, tile, seenAt,
-- staleDays, rottenDays (days from now, nil when none), spoiled (stale or rotten by now) }:
--   goingOff     rows going stale or rotten within GOING_OFF hours, soonest first
--   spoiled      rows stale or rotten
--   keeping      rows ageing where they are and not spoiled, soonest to rot first
--   notAgeing    rows frozen or in a freezer, and fats that never spoil
--   notLookedIn  stores passed but not looked in
--   totals       { frozen, powered, forever, other, total } kcal of all but rotten rows
function BaseLedgerBook.larder(kept, now)
    local larder = { goingOff = {}, spoiled = {}, keeping = {}, notAgeing = {}, notLookedIn = 0,
        totals = { frozen = 0, powered = 0, forever = 0, other = 0, total = 0 } }
    local tiles = {}
    for tile in pairs(kept.stores or {}) do table.insert(tiles, tile) end
    table.sort(tiles)
    for _, tile in ipairs(tiles) do
        local store = kept.stores[tile]
        if not store.lookedIn then
            larder.notLookedIn = larder.notLookedIn + 1
        else
            for _, food in ipairs(store.foods or {}) do
                local row = {}
                for key, value in pairs(food) do row[key] = value end
                row.where, row.holder, row.store, row.tile, row.seenAt = whereOf(store), holderOf(store), store, tile, store.seenAt
                row.staleDays = row.staleAt and (row.staleAt - now) / 24 or nil
                row.rottenDays = row.rottenAt and (row.rottenAt - now) / 24 or nil
                row.spoiled = row.rotten or row.staleNow or (row.staleDays and row.staleDays <= 0)
                    or (row.rottenDays and row.rottenDays <= 0) or false
                if not row.rotten and not (row.rottenDays and row.rottenDays <= 0) then
                    local by = BaseLedgerBook.keepsBy(row)
                    larder.totals[by] = larder.totals[by] + (row.kcal or 0)
                    larder.totals.total = larder.totals.total + (row.kcal or 0)
                end
                if row.spoiled then
                    table.insert(larder.spoiled, row)
                elseif row.notAgeing or row.keepsForever then
                    table.insert(larder.notAgeing, row)
                else
                    if row.staleDays or row.rottenDays then table.insert(larder.keeping, row) end
                    local soonest = math.min(row.staleDays or math.huge, row.rottenDays or math.huge)
                    if soonest * 24 <= BaseLedgerBook.GOING_OFF then
                        row.goingOffHours = soonest * 24
                        table.insert(larder.goingOff, row)
                    end
                end
            end
        end
    end
    local function soonest(row) return row.rottenDays or row.staleDays or math.huge end
    table.sort(larder.keeping, function(a, b)
        if soonest(a) ~= soonest(b) then return soonest(a) < soonest(b) end
        return a.name < b.name
    end)
    table.sort(larder.goingOff, function(a, b) return a.goingOffHours < b.goingOffHours end)
    table.sort(larder.notAgeing, function(a, b) return (a.kcal or 0) > (b.kcal or 0) end)
    return larder
end

-- How fresh the notes are: { day, days, older } stations and stores looked in by when they were seen, and
-- notLookedIn, the stores passed but not looked in; stations and containers, the counts of each.
function BaseLedgerBook.coverage(kept, now)
    local coverage = { day = 0, days = 0, older = 0, notLookedIn = 0, stations = 0, containers = 0 }
    local function count(sighting)
        local ago = now - (sighting.seenAt or now)
        if ago <= BaseLedgerBook.RECENT then
            coverage.day = coverage.day + 1
        elseif ago <= BaseLedgerBook.OLD then
            coverage.days = coverage.days + 1
        else
            coverage.older = coverage.older + 1
        end
    end
    for _, sighting in pairs(kept.stations or {}) do
        coverage.stations = coverage.stations + 1
        count(sighting)
    end
    for tile, store in pairs(kept.stores or {}) do
        if not tile:find("," .. BaseLedger.STORE_PLACED .. "$") then coverage.containers = coverage.containers + 1 end
        if store.lookedIn then count(store) else coverage.notLookedIn = coverage.notLookedIn + 1 end
    end
    return coverage
end

-- The desk the ledger is read at: its own reach. Notes outside it (another desk's) aren't listed.
function BaseLedgerBook.within(kept, desk)
    local reach = BaseLedger.REACH
    local function near(sighting)
        return math.abs((sighting.x or 0) - desk.x) <= reach and math.abs((sighting.y or 0) - desk.y) <= reach
    end
    local view = { stations = {}, stores = {} }
    for tile, sighting in pairs(kept.stations or {}) do if near(sighting) then view.stations[tile] = sighting end end
    for tile, store in pairs(kept.stores or {}) do if near(store) then view.stores[tile] = store end end
    return view
end

-- A Larder time, with its units (user, session 96): whole hours under two days ("31h"), then years, months and days,
-- a part that is nothing left out ("13d", "4m 2d", "1y 3m 3d"; a year of 365 days, a month of 30, as UI.keepTime);
-- "-" for none.
BaseLedgerBook.HOURS_UP_TO = 48

local function unit(name, count)
    return getText("IGUI_TraditionalPreservationCore_LedgerUnit" .. name, tostring(count))
end

function BaseLedgerBook.daysText(days)
    if not days then return "-" end
    days = math.max(days, 0)
    if days * 24 < BaseLedgerBook.HOURS_UP_TO then return unit("Hours", math.ceil(days * 24)) end
    local whole = math.floor(days + 0.5)
    local years = math.floor(whole / 365)
    local months = math.floor((whole - years * 365) / 30)
    local rest = whole - years * 365 - months * 30
    local parts = {}
    if years > 0 then table.insert(parts, unit("Years", years)) end
    if months > 0 then table.insert(parts, unit("Months", months)) end
    if rest > 0 then table.insert(parts, unit("Days", rest)) end
    return table.concat(parts, " ")
end

-- kcal with thousands set apart: 471559 -> "471,559".
function BaseLedgerBook.kcalText(kcal)
    local text = string.format("%.0f", kcal or 0)
    local done
    repeat text, done = text:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until done == 0
    return text
end

return BaseLedgerBook
