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

local script = io.open("42/media/scripts/TraditionalPreservationCore_Lime.txt"):read("*a")
check("Slake Quicklime: a vanilla Quicklime and 0.1 L of water, the container kept, give Slaked Lime 0.4",
    script:find("item 1 [Base.Quicklime]", 1, true) and script:find("-fluid 0.1 [Water]", 1, true)
    and script:find("Weight = 0.4,", 1, true) and script:find("item 1 TraditionalPreservationCore.SlakedLime", 1, true))
check("Slaked Lime (Air-Slaked) is an item", script:find("item AirSlakedLime", 1, true) ~= nil)

H.done()
