-- Checks the Base Ledger's sightings (BaseLedger) and the look that writes them (BaseLedgerLook) on stand-ins for the
-- world: desks noted and struck out, nothing written outside a desk's reach, a station written as its window shows it
-- and not again within 10 minutes, containers passed listed to look in, a container's food written by its tile when
-- the inventory windows show it, food on the floor and fluid in a placed container, a generator's fuel, condition,
-- draw and barrel, and what is gone struck out.
-- Run from TraditionalPreservationCore: luajit tests/test_base_ledger.lua
local H = dofile("tests/harness.lua")
local check, near = H.check, H.near
package.path = "42/media/lua/shared/?.lua;42/media/lua/client/?.lua;" .. package.path
H.installClock(100)
H.installModData()

function instanceof(object, name)
    return type(object) == "table" and (object.class == name or (object.classes or {})[name] == true)
end

local Tiles = require "TraditionalPreservationCore/Tiles"
local BaseLedger = require "TraditionalPreservationCore/BaseLedger"

-- The sightings alone
BaseLedger.addDesk(100, 100, 0)
check("a desk reaches 50 tiles round it, any floor", BaseLedger.deskReaching(150, 50) ~= nil and BaseLedger.deskReaching(151, 100) == nil)
check("a station never seen is due", BaseLedger.stationDue(110, 100, 0))
BaseLedger.seeStation(110, 100, 0, { title = "Salting Tub" })
check("seen just now: not due", not BaseLedger.stationDue(110, 100, 0))
H.setHours(100 + 1 / 6)
check("due again 10 minutes on", BaseLedger.stationDue(110, 100, 0))
BaseLedger.seeStore(105, 100, 0, nil, { name = "Crate", foods = { { name = "Potato", count = 3 } } })
BaseLedger.findStore(105, 100, 0, "Crate")
check("passing a container looked in leaves its sighting", BaseLedger.kept().stores["105,100,0"].lookedIn
    and #BaseLedger.kept().stores["105,100,0"].foods == 1)
BaseLedger.findStore(106, 100, 0, "Fridge", "kitchen")
check("one passed is listed, not looked in", BaseLedger.kept().stores["106,100,0"].lookedIn == false
    and BaseLedger.kept().stores["106,100,0"].room == "kitchen")
check("a container passed is due, so a loot window writes it", BaseLedger.storeDue(106, 100, 0))
BaseLedger.seeStation(140, 100, 0, { title = "Far" })
BaseLedger.strikeOut(105, 100, 0, 3, {}, { ["105,100,0"] = true })
check("strikeOut: gone within sight go, found and out of sight stay", BaseLedger.kept().stores["106,100,0"] == nil
    and BaseLedger.kept().stores["105,100,0"] ~= nil and BaseLedger.kept().stations["110,100,0"] ~= nil
    and BaseLedger.kept().stations["140,100,0"] ~= nil)
check("a floor's food is its own store on the tile", BaseLedger.tile(1, 2, 0, BaseLedger.STORE_PLACED) == "1,2,0,placed")
H.installModData()

-- The world's stand-ins
local KeepingTooltip = { forecasts = {} }
function KeepingTooltip.forecastOf(item) return KeepingTooltip.forecasts[item] end
function KeepingTooltip.fluidForecastOf(isoObject) return KeepingTooltip.forecasts[isoObject] end
KeepingTooltip.basement = {}
function KeepingTooltip.forecastAt(item, place) return place == "Basement" and KeepingTooltip.basement[item] or nil end
package.loaded["TraditionalPreservationCore/KeepingTooltip"] = KeepingTooltip
local MILK = {}
package.loaded["TraditionalPreservationCore/FluidAgeing"] = { FREEZER = "Freezer",
    foodRotSpeed = function() return 1 end, fluidKindIn = function(container) return container.kind end }
package.loaded["TraditionalPreservationCore/Container"] = { of = function(owner)
    return owner.getFluidContainer and owner:getFluidContainer() or nil end }
local renders = 0
local StationReport = { tubs = {} }
local TubWindow = { Type = "TubWindow" }
function StationReport.stationOf(isoObject)
    if isoObject.tub then return isoObject.tub, TubWindow end
end
function StationReport.linesOf(class, playerObj, station)
    renders = renders + 1
    return { "CURING: cured in about 18 hours" }, { title = "Salting Tub", reportBand = { word = "Curing", text = "cured in about 18 hours", rank = 1 },
        reportTimes = { { text = "18 hours", hours = 18, formatter = "hoursText" } } }
end
package.loaded["TraditionalPreservationCore/StationReport"] = StationReport
package.loaded["TraditionalPreservationCore/BaseLedgerFarm"] = { lookAround = function() end }   -- test_base_ledger_farm
local closeListeners = {}
package.loaded["TraditionalPreservationCore/InfoWindow"] = { onClose = function(fn) table.insert(closeListeners, fn) end }

local function food(name, kcal, more)
    local item = { class = "Food", name = name, kcal = kcal, age = 0, offAge = 5, offAgeMax = 10, rotten = false }
    for key, value in pairs(more or {}) do item[key] = value end
    function item:getDisplayName() return self.name end
    function item:getFullType() return "Test." .. self.name end
    function item:getCalories() return self.kcal end
    function item:isRotten() return self.rotten end
    function item:getAge() return self.age end
    function item:getOffAge() return self.offAge end
    function item:getOffAgeMax() return self.offAgeMax end
    function item:getFluidContainer() return nil end
    return item
end

local squares = {}
local function square(x, y, room)
    local self = { x = x, y = y, objects = {}, onFloor = {} }
    function self:getX() return self.x end
    function self:getY() return self.y end
    function self:getZ() return 0 end
    function self:getRoom() return room and { getName = function() return room end } or nil end
    function self:getObjects() return H.list(self.objects) end
    function self:getWorldObjects() return H.list(self.onFloor) end
    squares[x .. "," .. y] = self
    return self
end
function getCell()
    return { getGridSquare = function(_, x, y) return squares[x .. "," .. y] end }
end
local function placed(on, more)
    local isoObject = { square = on, containers = 0 }
    for key, value in pairs(more or {}) do isoObject[key] = value end
    function isoObject:getSquare() return self.square end
    function isoObject:getSprite() return { getName = function() return self.sprite or "fixtures_01" end } end
    function isoObject:getContainerCount() return self.containers end
    function isoObject:getObjectName() return self.name or "Thing" end
    function isoObject:getFluidContainer() return self.fluid end
    table.insert(on.objects, isoObject)
    return isoObject
end
local function bag(items)
    local self = { class = "ItemContainer", items = items }
    function self:getAllEvalRecurse(test)
        local found = {}
        for _, item in ipairs(self.items) do if test(item) then table.insert(found, item) end end
        return H.list(found)
    end
    return self
end

-- A kitchen round 50, 50: the desk at 51, 50, a Salting Tub at 50, 51, a crate at 49, 50, a potato on the floor at
-- 50, 49 and an Amphora of milk at 52, 51.
for x = 40, 60 do for y = 40, 60 do square(x, y, "kitchen") end end
local desk = placed(squares["51,50"], { sprite = Tiles.LEDGERS[2] })
local tub = placed(squares["50,51"])
tub.tub = tub
local crate = placed(squares["49,50"], { containers = 1, name = "Crate" })
local potato = food("Potato", 80)
table.insert(squares["50,49"].onFloor, { getItem = function() return potato end })
KeepingTooltip.forecasts[potato] = { place = "AiredRoom", stale = 2, rotten = 6 }
local milk = { kind = MILK, isEmpty = function() return false end, getAmount = function() return 12.5 end,
    getPrimaryFluid = function() return { getTranslatedName = function() return "Cow's Milk" end } end }
local amphora = placed(squares["52,51"], { fluid = milk, name = "Amphora" })
KeepingTooltip.forecasts[amphora] = { place = "OpenAir", stale = 1, rotten = 3 }
-- A generator at 48, 50 with a Crude Fuel Barrel's container on it (gasoline: no ageing fluid, so no floor row).
local gasoline = { getAmount = function() return 55 end, getCapacity = function() return 60 end }
local generator = placed(squares["48,50"], { classes = { IsoGenerator = true }, fluid = gasoline })
function generator:isActivated() return true end
function generator:getFuel() return 10 end
function generator:getMaxFuel() return 10 end
function generator:getCondition() return 97 end
function generator:getTotalPowerUsing() return 0.0204 end

local BaseLedgerLook = require "TraditionalPreservationCore/BaseLedgerLook"

-- A container's name as the loot window gives it.
local TITLES = { IGUI_ContainerTitle_crate = "Crate" }
function getTextOrNull(key) return TITLES[key] end
local function holdingContainer(custom, kind)
    return { getCustomName = function() return custom end, getType = function() return kind end,
        getDisplayType = function() return kind end }
end
local objectNamed = { getObjectName = function() return "Generic Entity" end }
check("a container the player named: that name, marked named", select(1, BaseLedgerLook.containerName(holdingContainer("Salt Box", "crate"),
    objectNamed)) == "Salt Box" and select(2, BaseLedgerLook.containerName(holdingContainer("Salt Box", "crate"), objectNamed)))
check("else its type's title, as the loot window", BaseLedgerLook.containerName(holdingContainer(nil, "crate"), objectNamed) == "Crate")
check("else the object's name", BaseLedgerLook.containerName(holdingContainer(nil, "odd"), objectNamed) == "Generic Entity")
local at = squares["50,50"]
local playerObj = { getSquare = function() return at end }

-- Away from any desk: nothing is written. (The desk is noted only when seen.)
desk.sprite = "fixtures_01"
BaseLedgerLook.lookAround(playerObj)
local kept = BaseLedger.kept()
check("no desk: no sightings", next(kept.stations) == nil and next(kept.stores) == nil and next(kept.desks) == nil)
desk.sprite = Tiles.LEDGERS[2]
H.setHours(200)
BaseLedgerLook.lookAround(playerObj)
check("the desk noted by its tile", kept.desks["51,50,0"] ~= nil)
local sighting = kept.stations["50,51,0"]
check("the tub written as its window shows it, with the hour and room", sighting and sighting.title == "Salting Tub"
    and sighting.band.rank == 1 and sighting.lines[1]:find("CURING") and sighting.seenAt == 200 and sighting.room == "kitchen"
    and sighting.times[1].hours == 18)
check("the crate passed: to look in", kept.stores["49,50,0"] and kept.stores["49,50,0"].lookedIn == false
    and kept.stores["49,50,0"].name == "Crate")
local floor = kept.stores["50,49,0,placed"]
check("the potato on the floor: count, kcal, when it goes stale and rots", floor and floor.foods[1].name == "Potato"
    and floor.foods[1].count == 1 and floor.foods[1].kcal == 80 and near(floor.foods[1].staleAt, 200 + 48)
    and near(floor.foods[1].rottenAt, 200 + 144) and near(floor.foods[1].baseStaleDays, 5))
local jar = kept.stores["52,51,0,placed"]
check("the Amphora's milk: its own row, litres and holder", jar and jar.foods[1].name == "Cow's Milk, 12.5 L (Amphora)"
    and near(jar.foods[1].staleAt, 200 + 24))
local gen = kept.generators["48,50,0"]
check("the generator: on, tank, condition, litres an hour and the barrel's litres", gen and gen.on and gen.fuel == 10
    and gen.maxFuel == 10 and gen.condition == 97 and near(gen.perHour, 0.0204) and gen.barrel.litres == 55
    and gen.barrel.capacity == 60 and gen.seenAt == 200)
check("its gasoline isn't a floor row", kept.stores["48,50,0,placed"] == nil)
local before = renders
H.setHours(200.05)
BaseLedgerLook.lookAround(playerObj)
check("a station seen 3 minutes ago isn't rendered again", renders == before)
H.setHours(200.5)
BaseLedgerLook.lookAround(playerObj)
check("half an hour on it is", renders == before + 1 and kept.stations["50,51,0"].seenAt == 200.5)

-- What the player changes is noted as left: an action ending, or the station's window closing.
local queue = {}
ISTimedActionQueue = { queues = { [playerObj] = queue } }
before = renders
H.setHours(200.52)
queue.current = { Type = "TPSaltingTubAction" }
BaseLedgerLook.actionWatch(playerObj)
check("an action starting writes nothing", renders == before)
queue.current = { Type = "ISWalkToTimedAction" }
BaseLedgerLook.actionWatch(playerObj)
check("one ending writes the station in sight at once, within the 10 minutes", renders == before + 1
    and kept.stations["50,51,0"].seenAt == 200.52)
queue.current = nil
BaseLedgerLook.actionWatch(playerObj)
check("a walk ending writes nothing", renders == before + 1)
check("the look listens for info windows closing", #closeListeners == 1)
closeListeners[1]({ station = tub, playerObj = playerObj })
check("a station's window closing writes it", renders == before + 2)
closeListeners[1]({ station = placed(squares["49,50"]), playerObj = playerObj })
check("a window on no station (the ledger's own) writes nothing", renders == before + 2)
ISTimedActionQueue = nil
H.setHours(200.5)

-- The loot window shows the crate: its food written, by its tile; a bag carried is no store.
local pork = food("Salt Pork", 900)
local frozen = food("Frozen Fish", 300)
local lard = food("Lard", 2000)
local spoiled = food("Potato", 80, { rotten = true })
KeepingTooltip.forecasts[pork] = { place = "Cellar", stale = 20, rotten = 60 }
KeepingTooltip.basement[pork] = { place = "Basement", stale = 30, rotten = 90 }
KeepingTooltip.forecasts[frozen] = { place = "Freezer", stale = math.huge, rotten = math.huge }
-- A packed box of a food that keeps for good, counted as what it holds (Salt's Box of Salt Bags).
local saltBag = food("Bag of Salt", 0)
function instanceItem(fullType) return fullType == "Test.BagOfSalt" and saltBag or nil end
BaseLedgerLook.countPacked("Test.BoxOfSaltBags", "Test.BagOfSalt", 5)
local box = { getFullType = function() return "Test.BoxOfSaltBags" end, getFluidContainer = function() return nil end }
local crateItems = bag({ pork, food("Salt Pork", 900), frozen, lard, spoiled,
    { getFullType = function() return "Test.Plank" end, getFluidContainer = function() return nil end }, box, saltBag })
KeepingTooltip.forecasts[crateItems.items[2]] = { place = "Cellar", stale = 10, rotten = 50 }
function crateItems:getParent() return crate end
crate.classes = { IsoObject = true }
local carried = bag({ pork })
function carried:getParent() return { classes = { IsoObject = true, IsoGameCharacter = true }, getSquare = function() return at end } end
BaseLedgerLook.lookIn({ crateItems, carried })
local store = kept.stores["49,50,0"]
local byName = {}
for _, row in ipairs(store.foods) do byName[row.name] = row end
check("looked in now", store.lookedIn and store.seenAt == 200.5)
check("two Salt Pork as one row: the count, kcal and the soonest", byName["Salt Pork"].count == 2 and byName["Salt Pork"].kcal == 1800
    and near(byName["Salt Pork"].staleAt, 200.5 + 240))
check("the storage forecast: the keeper's days in a basement, vanilla's clock none", near(byName["Salt Pork"].basementStaleDays, 30)
    and near(byName["Salt Pork"].basementRottenDays, 90) and byName["Lard"].basementRottenDays == nil)
check("frozen: not ageing, no times", byName["Frozen Fish"].notAgeing and byName["Frozen Fish"].staleAt == nil
    and byName["Frozen Fish"].place == "Freezer")
check("a fat that never spoils", byName["Lard"].keepsForever)
check("a rotten one says so", byName["Potato"].rotten)
check("a box of salt bags counts as its 5 bags, with a loose one: 6, keeping for good",
    byName["Bag of Salt"].count == 6 and byName["Bag of Salt"].keepsForever)
check("what isn't food is left out", #store.foods == 5)

-- Out of reach: nothing; and things gone are struck out when near again.
local farCrate = bag({ pork })
local far = placed(square(200, 200), { containers = 1, classes = { IsoObject = true } })
function farCrate:getParent() return far end
BaseLedgerLook.lookIn({ farCrate })
check("a container out of every desk's reach isn't written", kept.stores["200,200,0"] == nil)
tub.tub = nil
squares["50,49"].onFloor = {}
H.setHours(201)
BaseLedgerLook.lookAround(playerObj)
check("the tub picked up: struck out", kept.stations["50,51,0"] == nil)
check("the potato eaten: struck out", kept.stores["50,49,0,placed"] == nil)
check("the crate stays", kept.stores["49,50,0"] ~= nil)
check("the generator seen again, half an hour on", kept.generators["48,50,0"].seenAt == 201)
generator.fluid = nil
H.setHours(201.5)
BaseLedgerLook.lookAround(playerObj)
check("a bare generator: no barrel", kept.generators["48,50,0"] and kept.generators["48,50,0"].barrel == nil)
for i, isoObject in ipairs(squares["48,50"].objects) do
    if isoObject == generator then table.remove(squares["48,50"].objects, i) end
end
H.setHours(202)
BaseLedgerLook.lookAround(playerObj)
check("the generator picked up: struck out", kept.generators["48,50,0"] == nil)
desk.sprite = "fixtures_01"
BaseLedgerLook.lookAround(playerObj)
check("the desk picked up: struck out", kept.desks["51,50,0"] == nil)

H.done()
