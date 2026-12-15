-- Checks the ledgers' hourly history (Weather.keepHistory, noteHistory, ledgerAt, replay) and a Drying Cloth kind
-- replayed by it: a long stretch away comes out as hour by hour looks do. Run from TraditionalPreservationCore:
-- luajit tests/test_weather_history.lua
local H = dofile("tests/harness.lua")
local check, near = H.check, H.near
package.path = "42/media/lua/shared/?.lua;" .. package.path
H.installClock(0)
H.installModData()

local Weather = require "TraditionalPreservationCore/Weather"
local DryingCloth = require "TraditionalPreservationCore/DryingCloth"
local Tiles = require "TraditionalPreservationCore/Tiles"

-- The history itself
local KEY = "TestHistory"
local held = ModData.getOrCreate(KEY)
held.ledger = { lastHour = 0, workOpen = 0 }
Weather.keepHistory(KEY, { "work" })
Weather.keepHistory(KEY, { "work" })
for h = 1, 5 do
    held.ledger.workOpen = held.ledger.workOpen + h
    held.ledger.lastHour = h
    Weather.noteHistory(h)
    Weather.noteHistory(h + 0.5)
end
check("once an hour, the first reading's totals", #Weather.historyHours(KEY, 0, 10) == 5
    and Weather.ledgerAt(KEY, 3).workOpen == 6 and Weather.ledgerAt(KEY, 3).lastHour == 3)
check("a view is read-only; a field not noted reads as now", (function()
    local view = Weather.ledgerAt(KEY, 2)
    view.workOpen = 99
    return view.workOpen == 3 and held.ledger.workOpen == 15 and view.workOpenRate == held.ledger.workOpenRate
end)())
check("an hour never noted: the ledger itself", Weather.ledgerAt(KEY, 7) == held.ledger)
local seen = {}
Weather.replay(KEY, 1, 4.5, function(hour) table.insert(seen, hour .. "=" .. Weather.getLedger(KEY).workOpen) end)
check("replay: each noted hour between, in order, the ledger as it stood, then now as it is",
    table.concat(seen, " ") == "2=3 3=6 4=10 4.5=15")
seen = {}
Weather.replay(KEY, 0, 9, function(hour) table.insert(seen, hour) return hour < 2 end)
check("a step returning false stops it", table.concat(seen, " ") == "1 2")
check("an error in a step leaves no replay running", not pcall(Weather.replay, KEY, 0, 9, function() error("x") end)
    and Weather.getLedger(KEY) == held.ledger)
for h = 6, 5 + Weather.HISTORY_HOURS do
    held.ledger.lastHour = h
    Weather.noteHistory(h)
end
check("the last HISTORY_HOURS only", #Weather.historyHours(KEY, 0, 1e9) == Weather.HISTORY_HOURS
    and #Weather.historyHours(KEY, 0, 6) == 0)

-- A cloth kind that goes off while wet (as Fish & Meat's Glue Jelly): kept hours by its wetness squared, off at 48.
local cloth = { modData = {} }
function cloth:getModData() return self.modData end
function cloth:hasModData() return true end
function cloth:getSprite() return { getName = function() return Tiles.CLOTHS[1] end } end
local KEEP = 48
local jelly = DryingCloth.register({
    name = "testJelly", title = "Jelly", types = { ["Test.Jelly"] = true }, room = 10, hours = 24,
    curve = { { 0, 0 }, { 15, 1 } }, history = true,
    sprite = function(spot, state) return "jelly_" .. spot .. "_" .. state end,
    lay = function(_, now) return { kept = 0, seen = now } end,
    give = function() end,
    goesOff = function(lot, now)
        local data = lot.data
        local stretch = math.max(now - (data.seen or now), 0)
        data.seen = now
        local dryWas, dryNow = data.dryWas or 0, lot.dry.age
        data.dryWas = dryNow
        local was, after = 1 - math.min(dryWas / 24, 1), 1 - math.min(dryNow / 24, 1)
        local before = data.kept
        data.kept = before + stretch * (was * was + was * after + after * after) / 3
        if data.kept < KEEP then return nil end
        if before >= KEEP then return 0 end
        return (KEEP - before) / (data.kept - before)
    end,
})
local function away(days, everyHour, forget)
    ModData.getOrCreate(DryingCloth.LEDGER_KEY).ledger, ModData.getOrCreate(DryingCloth.LEDGER_KEY).history = nil, nil
    cloth.modData = {}
    H.setHours(1000)
    DryingCloth.getLedger().lastHour = H.hours
    DryingCloth.lay(cloth, { { getFullType = function() return "Test.Jelly" end } }, H.hours, "Open")
    for _, day in ipairs(days) do
        for _ = 1, 24 do
            H.setHours(H.hours + 1)
            DryingCloth.recordWeather(H.hours, day)
            Weather.noteHistory(H.hours)
            if everyHour then DryingCloth.update(cloth, H.hours, "Open") end
        end
    end
    if forget then ModData.getOrCreate(DryingCloth.LEDGER_KEY).history = nil end
    DryingCloth.update(cloth, H.hours, "Open")
    return DryingCloth.recordOf(cloth).lots[1]
end
local stalled, stalledHourly = away({ 0, 0, 0, 20 }), away({ 0, 0, 0, 20 }, true)
check("away 4 days, 3 too cold to dry then 1 drying, one look: gone off, as hour by hour", stalled.dead and stalled.spoiled
    and stalledHourly.dead and stalledHourly.spoiled)
local forgot = away({ 0, 0, 0, 20 }, false, true)
check("without the history the same stretch is one even stretch: it dries (what the replay fixes)", not forgot.dead
    and DryingCloth.state(forgot) == "dry")
local dried, driedHourly = away({ 20, 0, 0, 0 }), away({ 20, 0, 0, 0 }, true)
check("away 4 days, 1 drying then 3 cold, one look: dry, as hour by hour", not dried.dead and DryingCloth.state(dried) == "dry"
    and not driedHourly.dead and near(dried.data.kept, driedHourly.data.kept, 0.01))

H.done()
