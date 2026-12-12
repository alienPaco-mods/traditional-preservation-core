-- Traditional Preservation core: the Base Ledger's notes (BaseLedger.kept) read as the window lists them, as of now.
-- Read-only, no drawing: the window (BaseLedgerUI) draws what these give, the tests check them.
--   stations(kept, now)  each station seen, its band and note said as of now (StationReport.aged), most urgent first
--   upcoming(stations)   the work their band times say, within 24 hours, within 7 days and later
--   larder(kept, now)    the food and fluids noted: going off within 48 hours, stale or rotten, keeping (soonest
--                        first), not ageing where they are, and the kcal totals by why they keep
--   coverage(kept, now)  how fresh the notes are: seen within a day, 1 to 3 days ago, older, and not looked in
--   plots(kept, now, desk) the crop plants noted, as plots: a kind's plants within PLOT_GAP tiles of each other
--   pens(kept, now)      the animals noted, by pen and kind
--   work(stations, plots, pens, now) every tab's upcoming work: now, within a day, a week, later, and to watch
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

-- Crops: a plot is a kind's plants within PLOT_GAP tiles of one another (any floor kept apart).
-- How far along a phase is, so a mixed plot lists its phases furthest along first.
local PHASE_RANKS = { seedling = 1, young = 2, soon = 3, ready = 4, bloom = 5, dead = 0, rotten = 0 }
BaseLedgerBook.PLOT_GAP = 2

-- Where a plot lies from the desk: { direction (one of DIRECTIONS, nil when at the desk), tiles }. North is -y.
BaseLedgerBook.DIRECTIONS = { "East", "SouthEast", "South", "SouthWest", "West", "NorthWest", "North", "NorthEast" }

function BaseLedgerBook.bearing(desk, x, y)
    local dx, dy = x - desk.x, y - desk.y
    local tiles = math.floor(math.sqrt(dx * dx + dy * dy) + 0.5)
    if tiles < 1 then return nil, 0 end
    local angle = math.atan2(dy, dx)
    -- The game's % keeps the sign of the number divided (session 96: west read "by the desk"): made positive by hand.
    local index = (math.floor(angle / (math.pi / 4) + 0.5) % 8 + 8) % 8
    return BaseLedgerBook.DIRECTIONS[index + 1], tiles
end

-- A time a plant's sighting gave, as of now (hours; nil for none).
local function left(hours, sighting, now)
    if not hours then return nil end
    return hours - (now - (sighting.seenAt or now))
end

-- The plots as of now, soonest to harvest first: { kind, name, count, z, x, y (the plot's middle), direction,
-- tiles, seenAt (the last of its plants), phases { word = count } and phaseOrder, the plot's phase (its most
-- common), harvest / bloom / rot (hours left, the soonest of its plants; nil where none was given), readyNow
-- (plants with their harvest, a blooming grain's too, or whose harvest time ran out), thirsty, water (the driest word), pests { text = count }
-- (nil when no plant of it was seen with the skill for them), gone (dead or rotten plants), timed (any plant had
-- times), groups (by phase: { phase, count, readyNow, harvest, bloom, rot }), phaseOrder furthest along first }.
function BaseLedgerBook.plots(kept, now, desk)
    local plants = {}
    for _, plant in pairs(kept.plants or {}) do table.insert(plants, plant) end
    table.sort(plants, function(a, b)
        if a.x ~= b.x then return a.x < b.x end
        return a.y < b.y
    end)
    local plotOf, plots = {}, {}
    for index, plant in ipairs(plants) do
        if not plotOf[index] then
            local plot = { members = {} }
            table.insert(plots, plot)
            local queue = { index }
            plotOf[index] = plot
            while #queue > 0 do
                local at = table.remove(queue)
                local one = plants[at]
                table.insert(plot.members, one)
                for other, candidate in ipairs(plants) do
                    if not plotOf[other] and candidate.kind == one.kind and candidate.z == one.z
                        and math.abs(candidate.x - one.x) <= BaseLedgerBook.PLOT_GAP
                        and math.abs(candidate.y - one.y) <= BaseLedgerBook.PLOT_GAP then
                        plotOf[other] = plot
                        table.insert(queue, other)
                    end
                end
            end
        end
    end
    local result = {}
    for _, plot in ipairs(plots) do
        local first = plot.members[1]
        local out = { kind = first.kind, name = first.name, count = #plot.members, z = first.z, phases = {}, phaseOrder = {}, groups = {},
            readyNow = 0, thirsty = 0, gone = 0, seenAt = 0 }
        local sx, sy = 0, 0
        local driest
        for _, plant in ipairs(plot.members) do
            sx, sy = sx + plant.x, sy + plant.y
            out.seenAt = math.max(out.seenAt, plant.seenAt or 0)
            if not out.phases[plant.phase] then
                table.insert(out.phaseOrder, plant.phase)
                out.groups[plant.phase] = { phase = plant.phase, count = 0, readyNow = 0, rank = PHASE_RANKS[plant.gone or plant.stage] or 0 }
            end
            out.phases[plant.phase] = (out.phases[plant.phase] or 0) + 1
            local group = out.groups[plant.phase]
            group.count = group.count + 1
            if plant.gone then
                out.gone = out.gone + 1
            else
                if plant.thirsty then out.thirsty = out.thirsty + 1 end
                if plant.water and (not driest or (plant.waterRank or 0) < driest.rank) then
                    driest = { word = plant.water, rank = plant.waterRank or 0 }
                end
                if plant.pests then
                    out.pests = out.pests or {}
                    for _, pest in ipairs(plant.pests) do out.pests[pest] = (out.pests[pest] or 0) + 1 end
                end
                local times = plant.times
                if times then out.timed = true end
                local harvest = left(times and times.harvest, plant, now)
                if plant.stage == "ready" or plant.harvestable or harvest and harvest <= 0 then
                    out.readyNow = out.readyNow + 1
                    group.readyNow = group.readyNow + 1
                end
                for _, name in ipairs({ "harvest", "bloom", "rot" }) do
                    local hours = left(times and times[name], plant, now)
                    if hours and hours > 0 then
                        if not out[name] or hours < out[name] then out[name] = hours end
                        if not group[name] or hours < group[name] then group[name] = hours end
                    end
                end
            end
        end
        out.water = driest and driest.word or nil
        -- The phases furthest along first: a mixed plot's lines in the window (session 96).
        table.sort(out.phaseOrder, function(a, b) return out.groups[a].rank > out.groups[b].rank end)
        local most = 0
        for _, phase in ipairs(out.phaseOrder) do
            if out.phases[phase] > most then out.phase, most = phase, out.phases[phase] end
        end
        out.x, out.y = math.floor(sx / out.count + 0.5), math.floor(sy / out.count + 0.5)
        if desk then out.direction, out.tiles = BaseLedgerBook.bearing(desk, out.x, out.y) end
        table.insert(result, out)
    end
    table.sort(result, function(a, b)
        local aSoon = a.readyNow > 0 and 0 or a.harvest or math.huge
        local bSoon = b.readyNow > 0 and 0 or b.harvest or math.huge
        if aSoon ~= bSoon then return aSoon < bSoon end
        if a.name ~= b.name then return a.name < b.name end
        return a.x < b.x
    end)
    return result
end

-- The animals by pen, then by kind: { { key, name, seenAt, troughs, feed, water (nil for no pen seen), kinds = {
-- { kind, count, types { word = count } and typeOrder, young (animals young), nursing (mothers with young),
-- hungry, thirsty, sick, milkReady, udders (words of those in milk), pregnant { { name, word, dueMonth } } } } } },
-- pens by name, kinds by name.
function BaseLedgerBook.pens(kept)
    local byKey = {}
    local function penFor(key)
        if not byKey[key] then
            local pen = kept.pens and kept.pens[key]
            byKey[key] = { key = key, name = pen and pen.name or nil, seenAt = pen and pen.seenAt or 0, troughs = pen and pen.troughs,
                feed = pen and pen.feed, water = pen and pen.water, kinds = {}, byKind = {} }
        end
        return byKey[key]
    end
    for _, animal in pairs(kept.animals or {}) do
        local pen = penFor(animal.pen or "")
        pen.seenAt = math.max(pen.seenAt, animal.seenAt or 0)
        local kind = pen.byKind[animal.kind]
        if not kind then
            kind = { kind = animal.kind, count = 0, types = {}, typeOrder = {}, young = 0, nursing = 0, hungry = 0, thirsty = 0,
                sick = 0, milkReady = 0, udders = {}, pregnant = {} }
            pen.byKind[animal.kind] = kind
            table.insert(pen.kinds, kind)
        end
        kind.count = kind.count + 1
        if not kind.types[animal.type] then table.insert(kind.typeOrder, animal.type) end
        kind.types[animal.type] = (kind.types[animal.type] or 0) + 1
        if animal.young then kind.young = kind.young + 1 end
        if animal.young_count then kind.nursing = kind.nursing + 1 end
        if animal.hungry then kind.hungry = kind.hungry + 1 end
        if animal.thirsty then kind.thirsty = kind.thirsty + 1 end
        if animal.sick then kind.sick = kind.sick + 1 end
        if animal.milkReady then kind.milkReady = kind.milkReady + 1 end
        if animal.udder then kind.udders[animal.udder] = (kind.udders[animal.udder] or 0) + 1 end
        if animal.pregnant then
            table.insert(kind.pregnant, { name = animal.name, word = animal.pregnant, dueMonth = animal.dueMonth })
        end
    end
    for key, pen in pairs(kept.pens or {}) do penFor(key) end
    local list = {}
    for _, pen in pairs(byKey) do
        pen.byKind = nil
        table.sort(pen.kinds, function(a, b) return a.kind < b.kind end)
        table.insert(list, pen)
    end
    table.sort(list, function(a, b)
        if (a.name == nil) ~= (b.name == nil) then return a.name ~= nil end
        return (a.name or "") .. a.key < (b.name or "") .. b.key
    end)
    return list
end

-- Every tab's upcoming work: { now, day, week, later, watch }, each a list of { tab, what, hours (left; nil in now and
-- watch), and what it is about: station, plot or pen and kind }. now: what needs the player (a station's time run
-- out, a plot ready or thirsty or with pests, a pen's trough empty, an animal hungry, thirsty, sick or ready to
-- milk); watch: what has no time (a pregnancy, with its month). Timed work by its hours, soonest first.
-- what: "ranOut", "station", "ready", "thirsty", "pests", "harvest", "bloom", "rot", "feed", "water", "hungry",
-- "thirstyAnimals", "sick", "milk", "pregnant".
function BaseLedgerBook.work(stations, plots, pens)
    local work = { now = {}, day = {}, week = {}, later = {}, watch = {} }
    local function timed(entry)
        local span = entry.hours <= BaseLedgerBook.DAY and work.day or entry.hours <= BaseLedgerBook.WEEK and work.week or work.later
        table.insert(span, entry)
    end
    for _, station in ipairs(stations or {}) do
        if station.ranOut then
            table.insert(work.now, { tab = "stations", what = "ranOut", station = station })
        elseif station.left then
            timed({ tab = "stations", what = "station", station = station, hours = station.left })
        end
    end
    for _, plot in ipairs(plots or {}) do
        if plot.readyNow > 0 then table.insert(work.now, { tab = "crops", what = "ready", plot = plot, count = plot.readyNow }) end
        if plot.thirsty > 0 then table.insert(work.now, { tab = "crops", what = "thirsty", plot = plot, count = plot.thirsty }) end
        for _ in pairs(plot.pests or {}) do   -- any pest at all (the game's Lua has no next)
            table.insert(work.now, { tab = "crops", what = "pests", plot = plot })
            break
        end
        if plot.harvest then
            timed({ tab = "crops", what = "harvest", plot = plot, hours = plot.harvest })
        elseif plot.rot and not plot.bloom then
            timed({ tab = "crops", what = "rot", plot = plot, hours = plot.rot })
        end
    end
    for _, pen in ipairs(pens or {}) do
        if pen.troughs and pen.troughs > 0 and (pen.feed or 0) <= 0 then table.insert(work.now, { tab = "animals", what = "feed", pen = pen }) end
        if pen.troughs and pen.troughs > 0 and (pen.water or 0) <= 0 then table.insert(work.now, { tab = "animals", what = "water", pen = pen }) end
        for _, kind in ipairs(pen.kinds) do
            for _, what in ipairs({ "hungry", "sick", "milkReady" }) do
                if kind[what] > 0 then
                    table.insert(work.now, { tab = "animals", what = what == "milkReady" and "milk" or what, pen = pen, kind = kind, count = kind[what] })
                end
            end
            if kind.thirsty > 0 then
                table.insert(work.now, { tab = "animals", what = "thirstyAnimals", pen = pen, kind = kind, count = kind.thirsty })
            end
            for _, pregnant in ipairs(kind.pregnant) do
                table.insert(work.watch, { tab = "animals", what = "pregnant", pen = pen, kind = kind, pregnant = pregnant })
            end
        end
    end
    for _, span in ipairs({ work.day, work.week, work.later }) do
        table.sort(span, function(a, b) return a.hours < b.hours end)
    end
    return work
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
    local coverage = { day = 0, days = 0, older = 0, notLookedIn = 0, stations = 0, containers = 0, pens = 0 }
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
    for _ in pairs(kept.pens or {}) do coverage.pens = coverage.pens + 1 end
    return coverage
end

-- The desk the ledger is read at: its own reach. Notes outside it (another desk's) aren't listed.
function BaseLedgerBook.within(kept, desk)
    local reach = BaseLedger.REACH
    local function near(sighting)
        return math.abs((sighting.x or 0) - desk.x) <= reach and math.abs((sighting.y or 0) - desk.y) <= reach
    end
    local view = { stations = {}, stores = {}, plants = {}, animals = {}, pens = {} }
    for _, part in ipairs({ "stations", "stores", "plants", "animals", "pens" }) do
        for key, sighting in pairs(kept[part] or {}) do
            if near(sighting) then view[part][key] = sighting end
        end
    end
    -- A pen counts when any part of it is in reach (user, session 96: the Ranch's corner lay at 51 tiles), and so do
    -- all its animals, one standing beyond the reach too; a pen noted before its box was kept, by an animal in reach.
    for key, pen in pairs(kept.pens or {}) do
        if pen.x1 and pen.x1 <= desk.x + reach and pen.x2 >= desk.x - reach and pen.y1 <= desk.y + reach
            and pen.y2 >= desk.y - reach then
            view.pens[key] = pen
        end
    end
    for _, animal in pairs(view.animals) do
        local pen = animal.pen and kept.pens and kept.pens[animal.pen]
        if pen then view.pens[animal.pen] = pen end
    end
    for id, animal in pairs(kept.animals or {}) do
        if animal.pen and view.pens[animal.pen] then view.animals[id] = animal end
    end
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
