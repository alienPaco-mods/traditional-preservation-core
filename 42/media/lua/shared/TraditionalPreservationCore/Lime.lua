-- Traditional Preservation core: lime (user, 2026-12-14; WIP/TPCore/NewChains_Design.md section 1). Vanilla Quicklime
-- slaked with a little water is Slaked Lime (a recipe). Stir In Slaked Lime (LimeUI, action TPStirInLime) turns a
-- container of clean water into Milk of Lime, LITRES_PER_LIME litres a lime, all the water at once (a container holds
-- one fluid). Left still for SETTLE_HOURS it settles to clear Limewater over its lime (FluidAgeing: Milk of Lime turns
-- to Limewater on the clock, by place; frost stops it). The lime stays in the container: poured off and topped up with
-- clean water, Stir Up the Lime makes Milk of Lime again, REWETTINGS times. Core's, so Dairy's eggs and Fruits &
-- Vegetables' sugar use lime without Salt & Lime, as Brine; Salt & Lime adds scale and soap.
local Weather = require "TraditionalPreservationCore/Weather"
local FluidAgeing = require "TraditionalPreservationCore/FluidAgeing"
local Action = require "TraditionalPreservationCore/Action"

local Lime = {}

Lime.SLAKED = "TraditionalPreservationCore.SlakedLime"
Lime.WATER = "Water"
Lime.MILK = "MilkOfLime"
Lime.LIMEWATER = "Limewater"
Lime.FLAT = "FlatLimewater"
Lime.LITRES_PER_LIME = 2
Lime.SETTLE_HOURS = 24
Lime.REWETTINGS = 2
-- Save key on the container: never rename it once the mod is out. The rewettings its lime has left.
Lime.SEDIMENT_KEY = "tpcLimeSediment"
-- Settling counts on its own ledger by place, at any warmth above freezing.
Lime.PROCESS = "limeSettle"
Lime.LEDGER_KEY = "TraditionalPreservationCoreLime"
Lime.SETTLE_CURVE = { { -1, 0 }, { 0, 1 }, { 40, 1 } }
-- Limewater doesn't go flat yet (the design's open/closed vessel rule waits on per-vessel ageing): its end lies this far.
Lime.FLAT_HOURS = 1e7

local EPSILON = 0.001

Lime.REFUSALS = {
    notClean = "IGUI_TraditionalPreservationCore_LimeNotClean",
    noWater = "IGUI_TraditionalPreservationCore_LimeNoWater",
    noLime = "IGUI_TraditionalPreservationCore_LimeNoLime",
    noSediment = "IGUI_TraditionalPreservationCore_LimeNoSediment",
}

local function settleRate(celsius) return Weather.curve(Lime.SETTLE_CURVE, celsius) end
local processes = { [Lime.PROCESS] = settleRate }

function Lime.newLedger(now)
    return Weather.newLedger(now, processes)
end

function Lime.getLedger()
    return Weather.fillLedger(Weather.getLedger(Lime.LEDGER_KEY, Lime.newLedger), processes)
end

function Lime.recordWeather(now, temperature)
    Weather.advance(Lime.getLedger(), now, temperature, processes)
end

Lime.FLUID_KIND = FluidAgeing.register({
    process = Lime.PROCESS,
    rate = settleRate,
    turnHours = Lime.SETTLE_HOURS,
    spoilHours = Lime.FLAT_HOURS,
    fresh = { [Lime.MILK] = Lime.LIMEWATER },
    spoiled = { [Lime.MILK] = Lime.FLAT },
    getLedger = function() return Lime.getLedger() end,
    keepWords = { fresh = "IGUI_TraditionalPreservationCore_LimeSettles", turned = "IGUI_TraditionalPreservationCore_LimeSettled" },
}) or FluidAgeing.fluidKind(Lime.PROCESS)

-- The rules, on plain numbers

-- Slaked limes it takes to turn litres of water into Milk of Lime: all the water, LITRES_PER_LIME a lime.
function Lime.limesFor(litres)
    return math.max(math.ceil(litres / Lime.LITRES_PER_LIME - EPSILON), 0)
end

-- Why litres of water (nil: not clean water only) and limes carried make no Milk of Lime (a key of REFUSALS), or nil.
function Lime.stirRefusalFor(water, limes)
    if not water then return Lime.REFUSALS.notClean end
    if water < 0.1 - EPSILON then return Lime.REFUSALS.noWater end
    if limes < Lime.limesFor(water) then return Lime.REFUSALS.noLime end
    return nil
end

-- The engine

local fluids = {}
local function fluidOf(name)
    fluids[name] = fluids[name] or Fluid.Get(name)
    return fluids[name]
end

-- Litres of clean water in a fluid container holding nothing else; nil when empty or holding anything else.
function Lime.waterOnly(container)
    if not container or container:isEmpty() then return nil end
    local water = container:getSpecificFluidAmount(fluidOf(Lime.WATER))
    if container:getAmount() - water > EPSILON then return nil end
    return water
end

function Lime.limesCarried(character)
    return character:getInventory():getAllTypeRecurse(Lime.SLAKED):size()
end

function Lime.sedimentOf(item)
    return item:getModData()[Lime.SEDIMENT_KEY] or 0
end

-- Turns all of a container's water into Milk of Lime, its settling started over.
local function toMilk(item, water)
    local container = item:getFluidContainer()
    container:adjustSpecificFluidAmount(fluidOf(Lime.WATER), 0)
    container:addFluid(Lime.MILK, water)
    item:getModData()[FluidAgeing.KEY] = nil
    item:sendSyncEntity(nil)
end

function Lime.stirRefusal(item, character)
    return Lime.stirRefusalFor(Lime.waterOnly(item:getFluidContainer()), Lime.limesCarried(character))
end

-- Stirs slaked lime into all of an item's water, taking the limes from the character. Returns the litres made.
function Lime.stirIn(item, character)
    local water = Lime.waterOnly(item:getFluidContainer())
    local limes = character:getInventory():getAllTypeRecurse(Lime.SLAKED)
    if Lime.stirRefusalFor(water, limes:size()) then return 0 end
    for i = 1, Lime.limesFor(water) do Action.removeItem(limes:get(i - 1)) end
    toMilk(item, water)
    item:getModData()[Lime.SEDIMENT_KEY] = Lime.REWETTINGS
    return water
end

-- Stir Up the Lime: a container whose lime has rewettings left, holding clean water only.
function Lime.stirUpRefusal(item)
    if Lime.sedimentOf(item) <= 0 then return Lime.REFUSALS.noSediment end
    local water = Lime.waterOnly(item:getFluidContainer())
    if not water then return Lime.REFUSALS.notClean end
    if water < 0.1 - EPSILON then return Lime.REFUSALS.noWater end
    return nil
end

function Lime.stirUp(item)
    if Lime.stirUpRefusal(item) then return 0 end
    local water = Lime.waterOnly(item:getFluidContainer())
    toMilk(item, water)
    local modData = item:getModData()
    modData[Lime.SEDIMENT_KEY] = Lime.sedimentOf(item) - 1
    return water
end

return Lime
