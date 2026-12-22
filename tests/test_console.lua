-- Checks the debug console (TPC) loads and its commands run. Run from TraditionalPreservationCore: luajit tests/test_console.lua
local H = dofile("tests/harness.lua")
local check = H.check
package.path = "42/media/lua/shared/?.lua;" .. package.path
H.installClock(100)
H.installModData()
H.installEvents()

-- No Stone Hearth is built near the player.
function getCell() return { getGridSquare = function() return nil end } end
local player = H.player()
function getPlayer() return player end

local TPC, run = H.checkConsole("42/media/lua/client/TraditionalPreservationCoreDev.lua", "TPC")

-- revealMap: the whole map by the meta grid's cells, a radius round the player, or a rectangle.
local known = {}
WorldMapVisited = { getInstance = function() return {
    setKnownInCells = function(_, ...) known = { "cells", ... } end,
    setKnownInSquares = function(_, ...) known = { "squares", ... } end } end }
function getWorld() return { getMetaGrid = function() return { getMinX = function() return 0 end,
    getMinY = function() return 1 end, getMaxX = function() return 80 end, getMaxY = function() return 70 end } end } end
run("revealMap")
check("revealMap() marks the meta grid's cells", known[1] == "cells" and known[2] == 0 and known[3] == 1 and known[4] == 80 and known[5] == 70)
player.getX = function() return 1000.6 end
player.getY = function() return 2000.2 end
run("revealMap", 50)
check("revealMap(r) marks the squares round the player", known[1] == "squares" and known[2] == 950 and known[3] == 1950
    and known[4] == 1050 and known[5] == 2050)
run("revealMap", 2600, 6700, 1500, 5500)
check("revealMap(x1, y1, x2, y2) marks that rectangle, either corner first", known[2] == 1500 and known[3] == 5500
    and known[4] == 2600 and known[5] == 6700)

run("kit")
local counts = {}
for _, fullType in ipairs(player.given) do counts[fullType] = (counts[fullType] or 0) + 1 end
check("kit gives a Stone Hearth and Fit Cauldron's kit", counts["Base.MasonsTrowel_Wood"] == 1 and counts["Base.StoneBlock"] == 12
    and counts["Base.Clay"] == 12 and counts["TraditionalPreservationCore.ForgedCauldron"] == 1 and counts["Base.MetalPipe"] == 2
    and counts["Base.HeavyChain"] == 1 and counts["Base.LargeHook"] == 1 and counts["Base.Pliers"] == 1)
local given = #player.given
run("kit", "cauldron")
check("kit(\"cauldron\") gives Fit Cauldron's kit", #player.given == given + 6)
given = #player.given
run("kit", "forge")
check("kit(\"forge\") gives the forging and the magazine", #player.given == given + 10)
local before = #player.given
run("kit", "stone")
check("kit(\"stone\") gives what a Stone Hearth is built from", #player.given == before + 25)
check("an unknown kind lists the kits and gives nothing", run("kit", "?"):find("TPC.kit(\"stone\")", 1, true) ~= nil
    and #player.given == before + 25)
given = #player.given
run("kit", "cloth")
check("kit(\"cloth\") gives a Sheet and 2 Stones", #player.given == given + 3)
before = #player.given
run("kit", "smokehouse")
check("kit(\"smokehouse\") gives what a Smokehouse is built from: a hammer, 14 planks, 20 nails, 2 large hooks", #player.given == before + 37)
before = #player.given
run("kit", "flue")
check("kit(\"flue\") gives both flue kits and their tools", #player.given == before + 10)
before = #player.given
run("kit", "hole")
check("kit(\"hole\") gives a stove food, an oven food and a pot", #player.given == before + 3)
before = #player.given
run("kit", "ledger")
check("kit(\"ledger\") gives what a Base Ledger is built from: a hammer, a saw, 4 planks, 4 nails, a Journal, a Pen", #player.given == before + 12)
before = #player.given
run("kit", "ash")
check("kit(\"ash\") gives 12 Wood Ash, a full Leaching Vat charge", #player.given == before + 12)
check("ash and burn say so when no Stone Hearth is near", run("ash"):find("No Stone Hearth", 1, true) ~= nil
    and run("burn", 20):find("No Stone Hearth", 1, true) ~= nil)
-- The ledger's window module is the client's (StationReport needs the UI): a stand-in that leaves the lines as read.
package.loaded["TraditionalPreservationCore/StationReport"] = { aged = function(lines) return lines, false end }
check("ledger with nothing seen: no desks", run("ledger"):find("Desks (0): none seen", 1, true) ~= nil)
local BaseLedger = require "TraditionalPreservationCore/BaseLedger"
BaseLedger.addDesk(5, 6, 0)
BaseLedger.seeStation(7, 6, 0, { title = "Salting Tub", room = "basement", band = { rank = 1 }, lines = { "CURING: 18 hours" } })
BaseLedger.findStore(8, 6, 0, "Crate")
BaseLedger.seeStore(9, 6, 0, nil, { name = "Fridge", foods = { { name = "Milk", count = 2, kcal = 300, staleAt = 112, rottenAt = 160 } } })
local ledger = run("ledger")
check("ledger: the desk, a station as seen, a store not looked in and one with its food", ledger:find("Desks (1): 5,6,0", 1, true)
    and ledger:find("== Salting Tub (7,6,0) basement, rank 1, seen 0.0 h ago", 1, true) and ledger:find("CURING: 18 hours", 1, true)
    and ledger:find("Crate (8,6,0) outside: not looked in", 1, true) and ledger:find("2 Milk, 300 kcal: stale 12 h, rotten 60 h", 1, true))
local ledgerKept = require("TraditionalPreservationCore/BaseLedger").kept()
ledgerKept.plants["9,6,0"] = { x = 9, y = 6, z = 0, seenAt = 0, name = "Potatoes", phase = "Young",
    water = "Fine", farming = 6, times = { harvest = 30 } }
ledgerKept.pens["Barn,0,0"] = { name = "Barn", seenAt = 0, troughs = 1, feed = 2, water = 10 }
ledgerKept.animals["4"] = { name = "Bess", type = "Cow", pen = "Barn,0,0", care = 3, seenAt = 0, x = 1, y = 2, z = 0,
    looks = "Well Fed, Not Thirsty", health = "Healthy", pregnant = "Gestating", dueMonth = 6 }
ledger = run("ledger")
check("ledger: crops, pens and animals as noted, with the skill", ledger:find("~~ Potatoes (9,6,0) Farming 6", 1, true)
    and ledger:find("## Barn,0,0", 1, true) and ledger:find("@@ 4 Bess (Cow, Barn,0,0) Animal Care 3", 1, true)
    and ledger:find("pregnant Gestating, due month 7", 1, true))
check("smokehouse says so when none is near", run("smokehouse"):find("No Smokehouse", 1, true) ~= nil)
check("cloth says so when none is near", run("cloth"):find("No Drying Cloth", 1, true) ~= nil)
check("dryCloth dries nothing when no cloth is near", run("dryCloth", 48):find("Dried 0 lot(s) on 0 cloth(s) by 48.0 hours", 1, true) ~= nil)
local square = player.getCurrentSquare
player.getCurrentSquare = function() return nil end
check("pieceList says so with no floor under the player", run("pieceList"):find("No floor", 1, true) ~= nil)
player.getCurrentSquare = square
local multiplier = 1
getGameTime = function()
    return { setMultiplier = function(_, x) multiplier = x end, getTrueMultiplier = function() return multiplier end }
end
check("speed sets the game's multiplier and says so", run("speed", 60):find("x60", 1, true) ~= nil and multiplier == 60)
check("speed() only shows it", run("speed"):find("x60", 1, true) ~= nil and multiplier == 60)
H.installClock(100)

-- The engine's temperature override, as the debug menu's Climate debugger uses it.
local override = {}
function override:setEnableAdmin(on) self.on = on end
function override:setAdminValue(value) self.value = value end
ClimateManager = { FLOAT_TEMPERATURE = 4 }
function getClimateManager()
    return { getClimateFloat = function(_, id) return id == 4 and override or nil end,
        isUpdated = function() return true end, getTemperature = function() return 18 end, getHumidity = function() return 0.5 end }
end
local Weather = require("TraditionalPreservationCore/Weather")
local weatherModData = Weather.weatherModData()
weatherModData.groundTemperature = 9
run("setWeather", 4)
check("setWeather sets the engine's override and the season's mean", override.on == true and override.value == 4
    and weatherModData.seasonTemperature == 4 and weatherModData.groundTemperature == 9)
run("setWeather", 12, 6, 5)
check("and takes a season and a ground of their own", override.value == 12 and weatherModData.seasonTemperature == 6 and weatherModData.groundTemperature == 5)
run("setWeather")
check("setWeather() ends the override and leaves the means to drift", override.on == false and weatherModData.seasonTemperature == 6)

for _, command in ipairs({ "cauldronInfo", "cauldron", "fuel", "hot" }) do
    check(command .. " says so when no Stone Hearth is near", run(command):find("No Stone Hearth", 1, true) ~= nil)
end


-- inventory with a match: the matching items, then WHERE each one is (carried, a container and its square, the floor).
do
    local function item(name, extra)
        local o = { name = name }
        function o:getDisplayName() return self.name end
        function o:getDisplayCategory() return "Material" end
        function o:getUnequippedWeight() return 1 end
        function o:getFluidContainer() return nil end
        function o:IsDrainable() return false end
        function o:IsLiterature() return false end
        function o:getOutermostContainer() return self.container end
        function o:getWorldItem() return self.world end
        for k, v in pairs(extra or {}) do o[k] = v end
        return o
    end
    local function list(items) return { size = function() return #items end, get = function(_, i) return items[i + 1] end } end
    local function square(x, y, z) return { getX = function() return x end, getY = function() return y end, getZ = function() return z end } end
    local crateSquare, floorSquare = square(5716, 5724, -1), square(5700, 5720, 0)
    local crate = { getType = function() return "crate" end, getParent = function() return { getSquare = function() return crateSquare end } end }
    local carried = { getType = function() return "none" end, getParent = function() return nil end }
    local hooks = { item("Large Hook"), item("Large Hook"), item("Large Hook") }
    for _, hook in ipairs(hooks) do hook.container = crate end
    crate.getItems = function() return list(hooks) end
    local onFloor = item("Large Hook", { world = { getSquare = function() return floorSquare end } })
    local held = item("Large Hook")
    held.container = carried
    carried.getItems = function() return list({ held, item("Nails", { container = carried }) }) end
    local invPlayer = { getX = function() return 5700.5 end, getY = function() return 5720.5 end,
        getInventory = function() return carried end }
    local realGetPlayer, realGetCell, realGameTime = getPlayer, getCell, getGameTime
    getGameTime = function() return { getMonth = function() return 4 end, getDay = function() return 21 end,
        getHour = function() return 12 end, getMinutes = function() return 0 end, getWorldAgeHours = function() return 7000 end } end
    getPlayer = function() return invPlayer end
    getCell = function()
        return { getVehicles = function() return { iterator = function() return { hasNext = function() return false end } end } end,
            getGridSquare = function(_, x, y, z)
                if x == 5700 and y == 5720 and z == 0 then
                    return { getObjects = function() return list({ { getContainerCount = function() return 1 end,
                        getContainerByIndex = function() return crate end, getFluidContainer = function() return nil end,
                        getSprite = function() return nil end, isFloor = function() return false end } }) end,
                        getWorldObjects = function() return list({ { getItem = function() return onFloor end } }) end }
                end
            end }
    end
    GameEntity = { getDefaultEntityDisplayName = function() return "x" end }
    Translator = { getEntityText = function() return "x" end }
    instanceof = function() return false end
    package.preload["TraditionalPreservationCore/KeepingTooltip"] = function() return {} end
    local out = run("inventory", 1, "hook")
    check("inventory with a match lists only the matching items", out:find("Large Hook", 1, true) ~= nil and out:find("Nails", 1, true) == nil)
    check("and WHERE each is: carried, the crate and its square, the floor", out:find("WHERE (3 places)", 1, true) ~= nil
        and out:find("carried", 1, true) ~= nil and out:find("crate 5716,5724,-1", 1, true) ~= nil
        and out:find("floor 5700,5720,0", 1, true) ~= nil and out:find("3  crate 5716,5724,-1", 1, true) ~= nil)
    check("no WHERE without a match", run("inventory", 1):find("WHERE", 1, true) == nil)
    getPlayer, getCell, getGameTime = realGetPlayer, realGetCell, realGameTime
end

-- A fluid the game doesn't have, or the arguments out of order, are refused before anything is poured.
local realFluid = Fluid
Fluid = { Get = function(name) return name == "CowMilk" and {} or nil end }
check("cauldron refuses a fluid the game doesn't have", run("cauldron", 20, 85, "Milk"):find("No fluid named Milk", 1, true) ~= nil)
check("and arguments out of order", run("cauldron", "CowMilk", 20):find("numbers first", 1, true) ~= nil)
check("a real fluid goes on to look for the hearth", run("cauldron", 20, 85, "CowMilk"):find("No Stone Hearth", 1, true) ~= nil)
Fluid = realFluid

H.done()
