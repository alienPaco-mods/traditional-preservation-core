-- Checks the Base Ledger's notes read as the window lists them (BaseLedgerBook): stations by band rank with their
-- times said as of now and "ready now" once run out, Upcoming work by span, the Larder's lists and kcal totals by why
-- food keeps, the coverage counts, the desk's reach, and the Larder's number texts; and the idle stations' one line
-- (BaseLedgerUI.idleLine).
-- Run from TraditionalPreservationCore: luajit tests/test_base_ledger_book.lua
local H = dofile("tests/harness.lua")
local check, near = H.check, H.near
package.path = "42/media/lua/shared/?.lua;42/media/lua/client/?.lua;" .. package.path
H.installClock(100)
H.installModData()

local TEXTS = { IGUI_TraditionalPreservationCore_LedgerUnitHours = "%1h", IGUI_TraditionalPreservationCore_LedgerUnitDays = "%1d",
    IGUI_TraditionalPreservationCore_LedgerUnitMonths = "%1m", IGUI_TraditionalPreservationCore_LedgerUnitYears = "%1y",
    IGUI_TraditionalPreservationCore_LedgerIdleMore = "%1, and %2 more",
    IGUI_TraditionalPreservationCore_Room_kidsbedroom = "Children's Bedroom" }
function getTextOrNull(key) return TEXTS[key] end
function getText(key, ...)
    local text = TEXTS[key] or key
    for index, value in ipairs({ ... }) do text = text:gsub("%%" .. index, value) end
    return text
end

-- StationReport.aged as the game's: each noted time the hours less, said again; run out left as it was.
local StationReport = {}
function StationReport.aged(lines, times, hoursAgo)
    local aged, ranOut = {}, false
    for index, line in ipairs(lines) do
        for _, time in ipairs(times or {}) do
            local start = line:find(time.text, 1, true)
            if start then
                local left = time.hours - hoursAgo
                if left <= 0 then ranOut = true else
                    line = line:sub(1, start - 1) .. string.format("%d hours", math.ceil(left)) .. line:sub(start + #time.text)
                end
            end
        end
        aged[index] = line
    end
    return aged, ranOut
end
package.loaded["TraditionalPreservationCore/StationReport"] = StationReport
package.loaded["TraditionalPreservationCore/FluidAgeing"] = { FREEZER = "Freezer", FRIDGE = "Fridge" }

local BaseLedger = require "TraditionalPreservationCore/BaseLedger"
local Book = require "TraditionalPreservationCore/BaseLedgerBook"

local function hoursTime(hours) return { { text = hours .. " hours", hours = hours, formatter = "hoursText" } } end
local kept = {
    stations = {
        ["1,1,0"] = { x = 1, y = 1, z = 0, seenAt = 90, title = "Salting Tub", room = "basement",
            band = { word = "Curing", text = "cured in 18 hours", rank = 1 }, times = hoursTime(18),
            note = "Meat: 16 cuts", lines = { "CURING: cured in 18 hours" } },
        ["2,1,0"] = { x = 2, y = 1, z = 0, seenAt = 99, title = "Fermenting Shelf",
            band = { word = "Fermenting", text = "one hungry in 4 hours", rank = 1 }, times = hoursTime(4), lines = {} },
        ["3,1,0"] = { x = 3, y = 1, z = 0, seenAt = 20, title = "Brine Barrel",
            band = { word = "Fermenting", text = "ready in 500 hours", rank = 1 }, times = hoursTime(500), lines = {} },
        ["4,1,0"] = { x = 4, y = 1, z = 0, seenAt = 99.5, title = "Gantry",
            band = { word = "Drying", text = "done in 100 hours", rank = 1 }, times = hoursTime(100), lines = {} },
        ["5,1,0"] = { x = 5, y = 1, z = 0, seenAt = 50, title = "Vessel",
            band = { word = "Ready", text = "wort to draw off", rank = 2 }, lines = {} },
        ["6,1,0"] = { x = 6, y = 1, z = 0, seenAt = 50, title = "Churn", band = { word = "Empty", text = "pour in cream", rank = 0 } },
        ["7,1,0"] = { x = 7, y = 1, z = 0, seenAt = 50, title = "Tub B", band = { word = "Curing", text = "cured in 20 hours",
            rank = 1 }, times = hoursTime(20) },
    },
    stores = {
        ["1,2,0"] = { x = 1, y = 2, z = 0, seenAt = 95, name = "Crate", room = "basement", lookedIn = true, foods = {
            { name = "Salt Fish", count = 2, kcal = 400, staleAt = 130, rottenAt = 400 },
            { name = "Turnip", count = 5, kcal = 100, staleAt = 1000, rottenAt = 2000, baseStaleDays = 10, baseRottenDays = 20 },
            { name = "Lard", count = 1, kcal = 900, keepsForever = true },
            { name = "Old Bread", count = 1, kcal = 50, rotten = true },
            { name = "Milk", count = 1, kcal = 0, staleNow = true, rottenAt = 150 },
        } },
        ["2,2,0"] = { x = 2, y = 2, z = 0, seenAt = 30, name = "Freezer", room = "kitchen", lookedIn = true, foods = {
            { name = "Frozen Meat", count = 3, kcal = 3000, notAgeing = true, place = "Freezer" },
        } },
        ["3,2,0,placed"] = { x = 3, y = 2, z = 0, seenAt = 99, name = "Floor", lookedIn = true, foods = {
            { name = "Snow Fish", count = 1, kcal = 600, notAgeing = true, place = "Open" },
            { name = "Rotting Ham", count = 1, kcal = 300, rottenAt = 99 },
        } },
        ["4,2,0"] = { x = 4, y = 2, z = 0, name = "Fridge", lookedIn = false, foods = {} },
        ["90,90,0"] = { x = 90, y = 90, z = 0, seenAt = 99, name = "Far Crate", lookedIn = true, foods = {
            { name = "Far Apple", count = 1, kcal = 50, rottenAt = 500 } } },
    },
}

-- The desk's reach
local view = Book.within(kept, { x = 0, y = 0 })
check("within: a store past the desk's reach is left out", view.stores["90,90,0"] == nil and view.stores["1,2,0"] ~= nil)
check("within: stations in reach kept", view.stations["1,1,0"] ~= nil)

-- Stations
local stations = Book.stations(view, 100)
check("most urgent first: waiting before working, idle last", stations[1].title == "Vessel" and stations[#stations].title == "Churn")
check("working by the soonest time: one run out (Tub B) first, then the shelf (3 h left)", stations[2].title == "Tub B"
    and stations[2].ranOut and stations[3].title == "Fermenting Shelf" and near(stations[3].left, 3))
local byTitle = {}
for _, station in ipairs(stations) do byTitle[station.title] = station end
check("a band's time said as of now", byTitle["Salting Tub"].text == "cured in 8 hours" and near(byTitle["Salting Tub"].hoursAgo, 10))
check("the note kept and aged too", byTitle["Salting Tub"].note == "Meat: 16 cuts")
check("a time run out: ranOut, left at 0 or less", byTitle["Brine Barrel"].ranOut == false and byTitle["Gantry"].ranOut == false)
local runOut = Book.station("x", { x = 0, y = 0, z = 0, seenAt = 50, title = "T", band = { text = "ready in 10 hours", rank = 1 },
    times = hoursTime(10) }, 100)
check("seen 50 h ago with 10 h left: ran out", runOut.ranOut and runOut.left <= 0)
check("no band time: no left, not ran out", byTitle["Vessel"].left == nil and not byTitle["Vessel"].ranOut)
local groups = Book.byRank(stations)
check("by rank: one waiting, five working, one idle, none at risk", #groups[2] == 1 and #groups[1] == 5 and #groups[0] == 1
    and #groups[3] == 0)

local barrel = Book.station("b", { x = 0, y = 0, z = 0, seenAt = 0, title = "Brine Barrel", band = { word = "Ready",
    text = "keeps 1700 hours here", rank = 2 }, times = { { text = "1700 hours", hours = 1700, formatter = "keepTime" } } }, 100)
check("a keeping time is no work: no time left, said as of now all the same", barrel.left == nil and not barrel.ranOut
    and barrel.text == "keeps 1600 hours here")
local spoiling = Book.station("s", { x = 0, y = 0, z = 0, seenAt = 90, title = "Tub", band = { word = "Spoiling",
    text = "spoils in 30 hours", rank = 3 }, times = { { text = "30 hours", hours = 30, formatter = "keepTime" } } }, 100)
check("at risk, a keeping time counts: how long before it spoils", near(spoiling.left, 20))
check("an opened barrel isn't upcoming work", #Book.upcoming({ barrel }).later == 0)

-- Upcoming work
local upcoming = Book.upcoming({ runOut, byTitle["Fermenting Shelf"], byTitle["Salting Tub"], byTitle["Gantry"],
    byTitle["Brine Barrel"], byTitle["Vessel"] })
check("within 24 hours, soonest first, the run out one first", #upcoming.day == 3 and upcoming.day[1] == runOut
    and upcoming.day[2].title == "Fermenting Shelf")
check("within 7 days: the Gantry (99.5 h)", #upcoming.week == 1 and upcoming.week[1].title == "Gantry")
check("later: the Brine Barrel (420 h)", #upcoming.later == 1 and upcoming.later[1].title == "Brine Barrel")

-- Larder
local larder = Book.larder(view, 100)
local function names(rows)
    local list = {}
    for _, row in ipairs(rows) do table.insert(list, row.name) end
    return table.concat(list, ",")
end
check("going off within 48 h: the salt fish (stale in 30 h)", names(larder.goingOff) == "Salt Fish" and near(larder.goingOff[1].goingOffHours, 30))
check("stale or rotten: the stale milk, the rotten bread and the ham past its time", names(larder.spoiled) == "Old Bread,Milk,Rotting Ham")
check("keeping, soonest to rot first", names(larder.keeping) == "Salt Fish,Turnip")
check("days from now", near(larder.keeping[1].staleDays, 30 / 24) and near(larder.keeping[1].rottenDays, 300 / 24))
check("not ageing, most kcal first, fats included", names(larder.notAgeing) == "Frozen Meat,Lard,Snow Fish")
check("one container not looked in", larder.notLookedIn == 1)
check("where: the room alone, a floor outside its name; the holder the room and the name", larder.keeping[1].where == "Basement"
    and larder.notAgeing[3].where == "Floor" and larder.keeping[1].holder == "Basement, Crate")
local totals = larder.totals
check("totals: powered (the freezer), frozen (on the floor), forever (lard), other (the rest, not rotten)",
    totals.powered == 3000 and totals.frozen == 600 and totals.forever == 900 and totals.other == 500 and totals.total == 5000)
check("keepsBy: a fridge counts as powered", Book.keepsBy({ place = "Fridge" }) == "powered")

-- Coverage
local coverage = Book.coverage(view, 100)
check("coverage: 7 stations, 3 containers (a floor isn't one)", coverage.stations == 7 and coverage.containers == 3)
check("coverage: seen within a day, 1-3 days, older; one not looked in",
    coverage.day == 5 and coverage.days == 4 and coverage.older == 1 and coverage.notLookedIn == 1)

-- Rooms and containers' names
check("rooms: run-together names split, each word capitalised", Book.roomName("diningroom") == "Dining Room" and Book.roomName("livingroom") == "Living Room"
    and Book.roomName("garagestorage") == "Garage Storage" and Book.roomName("hospitalhallway") == "Hospital Hallway")
check("rooms: one word stays, ww_ and underscores go", Book.roomName("bedroom") == "Bedroom" and Book.roomName("storage") == "Storage"
    and Book.roomName("ww_kitchen") == "Kitchen" and Book.roomName("restaurantkitchen_fancy") == "Restaurantkitchen Fancy")
check("rooms: a translation of its own first; none for no room", Book.roomName("kidsbedroom") == "Children's Bedroom"
    and Book.roomName(nil) == nil and Book.roomName("") == nil)
local named = Book.larder({ stores = { ["9,9,0"] = { x = 9, y = 9, z = 0, seenAt = 99, name = "Salt Box", named = true,
    room = "kitchen", lookedIn = true, foods = { { name = "Salt Fish", count = 1, kcal = 100, rottenAt = 900 } } } } }, 100)
check("a container the player named: its name in the column, room and name in the hover",
    named.keeping[1].where == "Salt Box" and named.keeping[1].holder == "Kitchen, Salt Box")

-- Texts
check("times with units: hours under two days, then years, months and days, a nothing part left out",
    Book.daysText(1.3) == "32h" and Book.daysText(13.2) == "13d" and Book.daysText(122) == "4m 2d"
    and Book.daysText(458) == "1y 3m 3d" and Book.daysText(730) == "2y" and Book.daysText(395) == "1y 1m" and Book.daysText(nil) == "-")
check("kcal set apart by thousands", Book.kcalText(471559) == "471,559" and Book.kcalText(500) == "500"
    and Book.kcalText(1234567) == "1,234,567")

-- The idle stations' line (the window's)
package.loaded["TraditionalPreservationCore/UI"] = { say = function(key, ...) return getText(key, ...) end,
    keepDoorsFree = function() end }
package.loaded["TraditionalPreservationCore/Tiles"] = { LEDGERS = {} }
package.loaded["TraditionalPreservationCore/InfoWindow"] = { derive = function() return {} end, BAND_AT_RISK = { {} },
    BAND_WAITING = { {} }, BAND_WORKING = { {} }, BAND_IDLE = { {} } }
package.loaded["TraditionalPreservationCore/Weather"] = {}
local BaseLedgerUI = require "TraditionalPreservationCore/BaseLedgerUI"
local idle = {}
for _, title in ipairs({ "Smokehouse", "Hanging Beam", "Hanging Beam", "Churn", "Setting Pan", "Setting Pan", "Setting Pan",
    "Malting Floor" }) do table.insert(idle, { title = title }) end
check("idle: names, a count after a repeated one, the rest as more", BaseLedgerUI.idleLine(idle)
    == "Smokehouse, Hanging Beam (2), Churn, Setting Pan (3), and 1 more")

H.done()
