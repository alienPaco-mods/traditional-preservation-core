-- Checks lime: slaking, Milk of Lime, settling to Limewater, stirring the lime up again. Run from
-- TraditionalPreservationCore: luajit tests/test_lime.lua
local H = dofile("tests/harness.lua")
local check, near = H.check, H.near
H.installClock(100)
H.installModData()
package.path = "42/media/lua/shared/?.lua;" .. package.path
Fluid = { Get = function(name) return name end }
local Lime = require "TraditionalPreservationCore/Lime"
local FluidAgeing = require "TraditionalPreservationCore/FluidAgeing"

-- The rules
check("2 L a lime: 10 L takes 5, 3 L takes 2, a splash takes 1", Lime.limesFor(10) == 5 and Lime.limesFor(3) == 2
    and Lime.limesFor(0.5) == 1)
check("clean water only, some of it, and the limes for all of it", Lime.stirRefusalFor(nil, 9) == Lime.REFUSALS.notClean
    and Lime.stirRefusalFor(0, 9) == Lime.REFUSALS.noWater and Lime.stirRefusalFor(10, 4) == Lime.REFUSALS.noLime
    and Lime.stirRefusalFor(10, 5) == nil)

-- Settling: Milk of Lime turns to Limewater in 24 hours, frost stops it
local kind = FluidAgeing.fluidKindOf(Lime.MILK)
check("Milk of Lime is a fluid kind that turns to Limewater in a day", kind and kind.turnHours == 24
    and kind.fresh[Lime.MILK] == Lime.LIMEWATER)
check("it settles at any warmth above freezing, not frozen", kind.rate(15) == 1 and kind.rate(2) == 1 and kind.rate(-5) == 0)
check("it settles: Milk of Lime poured into Limewater clouds the lot, the younger age",
    kind.settles and FluidAgeing.merge({ age = 30 }, { age = 2 }, kind).age == 2
    and FluidAgeing.merge({ age = 2 }, { age = 30 }, kind).age == 2)
check("two settled shares keep the older; a kind that doesn't settle always the older",
    FluidAgeing.merge({ age = 30 }, { age = 40 }, kind).age == 40 and FluidAgeing.merge({ age = 30 }, { age = 2 }).age == 30)

-- Stirring in and up, on a container and a character
local function container(fluids)
    local c = { fluids = fluids }
    function c:isEmpty() return self:getAmount() <= 0 end
    function c:getAmount() local t = 0; for _, v in pairs(self.fluids) do t = t + v end; return t end
    function c:getSpecificFluidAmount(name) return self.fluids[name] or 0 end
    function c:adjustSpecificFluidAmount(name, amount) self.fluids[name] = amount end
    function c:addFluid(name, amount) self.fluids[name] = (self.fluids[name] or 0) + amount end
    return c
end
local function item(fluids)
    local it = { modData = {}, fc = container(fluids) }
    function it:getFluidContainer() return self.fc end
    function it:getModData() return self.modData end
    function it:sendSyncEntity() end
    return it
end
local limes = {}
for i = 1, 6 do limes[i] = { getContainer = function() return { Remove = function(_, l) l.gone = true end } end } end
local character = { getInventory = function() return { getAllTypeRecurse = function()
    local left = {}
    for _, l in ipairs(limes) do if not l.gone then table.insert(left, l) end end
    return H.list(left)
end } end }
local bucket = item({ Water = 5 })
check("5 L of water and 3 limes: all of it is Milk of Lime", Lime.stirIn(bucket, character) == 5
    and near(bucket.fc.fluids.MilkOfLime, 5) and bucket.fc.fluids.Water == 0 and Lime.limesCarried(character) == 3)
check("its lime can be stirred up twice more", Lime.sedimentOf(bucket) == 2)
check("tainted or mixed water is refused", Lime.stirRefusal(item({ Water = 2, TaintedWater = 1 }), character) == Lime.REFUSALS.notClean)
check("while it holds the milk or limewater, no stirring up", Lime.stirUpRefusal(bucket) == Lime.REFUSALS.notClean)
check("its 3 limes noted: it stirs up 6 L at most", Lime.sedimentLitres(bucket) == 6)
bucket.fc.fluids = { Water = 10 }
check("topped up past what its lime made: refused, 6 L at most", Lime.stirUpRefusal(bucket) == Lime.REFUSALS.tooMuchWater
    and Lime.stirUp(bucket) == 0 and Lime.sedimentOf(bucket) == 2)
local small = item({ Water = 0.5 })
Lime.stirIn(small, character)
small.fc.fluids = { Water = 2.5 }
check("one lime in half a litre: a 2.5 L refill is refused, 2 L stirs up", Lime.stirUpRefusal(small) == Lime.REFUSALS.tooMuchWater
    and (function() small.fc.fluids = { Water = 2 } return Lime.stirUp(small) == 2 end)())
local old = item({ Water = 3 })
old:getModData()[Lime.SEDIMENT_KEY] = 2
check("sediment from before the lime count stirs up 2 L (one lime)", Lime.sedimentLitres(old) == 2
    and Lime.stirUpRefusal(old) == Lime.REFUSALS.tooMuchWater)
bucket.fc.fluids = { Water = 4 }
check("poured off and topped up with water: stirred up, Milk of Lime again, once fewer", Lime.stirUp(bucket) == 4
    and near(bucket.fc.fluids.MilkOfLime, 4) and Lime.sedimentOf(bucket) == 1)
bucket.fc.fluids = { Water = 4 }
Lime.stirUp(bucket)
bucket.fc.fluids = { Water = 4 }
check("after the second, the lime is spent", Lime.sedimentOf(bucket) == 0 and Lime.stirUpRefusal(bucket) == Lime.REFUSALS.noSediment)

-- Air-slaking: two months after it is first seen, Slaked Lime is chalk, swapped where it lies
check("60 days to chalk from the first look", Lime.AIR_SLAKE_HOURS == 60 * 24 and Lime.airSlakeLeft(nil, 500) == 1440
    and Lime.airSlakeLeft(100, 100 + 1000) == 440 and Lime.airSlakeLeft(100, 100 + 2000) == 0)
local bag = { added = {} }
function bag:Remove(it) it.gone = true end
function bag:AddItem(it) table.insert(self.added, it) end
function instanceItem(fullType) return { fullType = fullType } end
local function lime()
    local it = { modData = {} }
    function it:getModData() return self.modData end
    function it:getContainer() return bag end
    function it:getWorldItem() return nil end
    return it
end
local aired = lime()
check("the first look starts its clock, the lime kept", Lime.airSlake(aired, 1000) == aired and aired.modData[Lime.SLAKED_AT_KEY] == 1000)
check("a day short of two months: still Slaked Lime", Lime.airSlake(aired, 1000 + 1416) == aired and not aired.gone)
local chalk = Lime.airSlake(aired, 1000 + 1440)
check("two months on: Slaked Lime (Air-Slaked) where it lay", chalk.fullType == Lime.AIR_SLAKED and aired.gone and bag.added[1] == chalk)
H.setHours(5000)
local old, good = lime(), lime()
old.modData[Lime.SLAKED_AT_KEY], good.modData[Lime.SLAKED_AT_KEY] = 100, 4900
local chalky = { getInventory = function() return { getAllTypeRecurse = function() return H.list({ old, good }) end } end }
check("a lime gone to chalk, not yet swapped, isn't counted", Lime.limesCarried(chalky) == 1
    and Lime.stirRefusal(item({ Water = 4 }), chalky) == Lime.REFUSALS.noLime)

-- Limewater in the open air: flat in 30 days in an open vessel, never in a closed one
check("buckets, pots, saucepans and bowls are open; bottles, jars and canteens closed", Lime.OPEN["Base.Bucket"]
    and Lime.OPEN["Base.Pot"] and Lime.OPEN["Base.Saucepan"] and Lime.OPEN["Base.Bowl"] and not Lime.OPEN["Base.WaterBottle"]
    and not Lime.OPEN["Base.EmptyJar"] and not Lime.OPEN["Base.Canteen"])
local record, flat = Lime.airStep(nil, true, 100)
record, flat = Lime.airStep(record, true, 100 + 719)
check("open: 29.96 days counted, not yet flat", near(record.air, 719) and not flat)
record, flat = Lime.airStep(record, true, 100 + 720)
check("open: 30 days, flat", flat)
local shut = Lime.airStep(nil, false, 0)
shut = Lime.airStep(shut, false, 5000)
check("closed: no air counted", shut.air == 0)
local nextId = 0
local function vessel(fullType, fluids)
    local v = item(fluids)
    v.fullType = fullType
    nextId = nextId + 1
    v.id = nextId
    function v:getFullType() return self.fullType end
    function v:getID() return self.id end
    function v.fc:getCapacity() return 10 end
    v.modData[FluidAgeing.KEY] = { process = Lime.PROCESS, age = 30 }
    return v
end
local pot = vessel("Base.Pot", { Limewater = 2 })
check("a pot of limewater: the first look starts its clock, on the limewater's own age",
    not Lime.airLook(pot, 0) and pot.modData[FluidAgeing.KEY].air == 0)
Lime.airLook(pot, 500)
-- Poured on: FluidAgeing's copy carries the count; the new vessel counts on from its first look.
local poured = vessel("Base.Bucket", { Limewater = 2 })
poured.modData[FluidAgeing.KEY] = FluidAgeing.copy(pot.modData[FluidAgeing.KEY])
check("poured into a bucket, its 500 open hours go with it", not Lime.airLook(poured, 600) and near(poured.modData[FluidAgeing.KEY].air, 500))
check("the bucket counts on from there: flat at 30 days in all", not Lime.airLook(poured, 600 + 219) and Lime.airLook(poured, 600 + 220)
    and near(poured.fc.fluids.FlatLimewater, 2) and poured.fc.fluids.Limewater == 0)
local bottle = vessel("Base.WaterBottle", { Limewater = 1, MilkOfLime = 0 })
bottle.modData[FluidAgeing.KEY] = FluidAgeing.copy(pot.modData[FluidAgeing.KEY])
Lime.airLook(bottle, 1000)
check("a bottle keeps: its count pauses, kept", not Lime.airLook(bottle, 6000) and bottle.fc.fluids.Limewater == 1
    and near(bottle.modData[FluidAgeing.KEY].air, 500))
local mixed = FluidAgeing.merge({ age = 10, air = 100 }, { age = 5, air = 400 })
check("mixed, the higher count wins", mixed.air == 400 and FluidAgeing.merge({ age = 1 }, { age = 2 }).air == nil)
check("no lime in it: nothing to count", not Lime.airLook(vessel("Base.Bucket", { Water = 3 }), 600))

local script = io.open("42/media/scripts/TraditionalPreservationCore_Lime.txt"):read("*a")
check("Slake Quicklime: a vanilla Quicklime and 0.1 L of water, the container kept, give Slaked Lime 0.4",
    script:find("item 1 [Base.Quicklime]", 1, true) and script:find("-fluid 0.1 [Water]", 1, true)
    and script:find("Weight = 0.4,", 1, true) and script:find("item 1 TraditionalPreservationCore.SlakedLime", 1, true))
check("Slaked Lime (Air-Slaked) is an item", script:find("item AirSlakedLime", 1, true) ~= nil)

H.done()
