-- Traditional Preservation core: lime (user, 2026-12-14; WIP/TPCore/NewChains_Design.md section 1). Vanilla Quicklime
-- slaked with a little water is Slaked Lime (a recipe). Stir In Slaked Lime (LimeUI, action TPStirInLime) turns a
-- container of clean water into Milk of Lime, LITRES_PER_LIME litres a lime, all the water at once (a container holds
-- one fluid). Left still for SETTLE_HOURS it settles to clear Limewater over its lime (FluidAgeing: Milk of Lime turns
-- to Limewater on the clock, by place; frost stops it). The lime stays in the container: poured off and topped up with
-- clean water, Stir Up the Lime makes Milk of Lime again, REWETTINGS times, as much water as the lime first made
-- (LITRES_PER_LIME a lime stirred in) at most. Core's, so Dairy's eggs and Fruits &
-- Vegetables' sugar use lime without Salt & Lime, as Brine; Salt & Lime adds scale and soap. Slaked Lime left in the
-- air turns back to chalk: AIR_SLAKE_HOURS after it is first seen it is Slaked Lime (Air-Slaked), which stirs into
-- nothing (user, 2026-12-14), so Quicklime is what you store. Its clock starts at the first look (PlaceKeepingUI's
-- looks: carried things hourly, a container as it is shown, an item as it moves) and goes by the hour, anywhere.
-- Milk of Lime and Limewater in an open vessel (OPEN: buckets, pots, saucepans, bowls, cups...) take up carbon dioxide
-- and go flat in AIR_HOURS of open air (user, 2026-12-14); in a closed one (bottles, jugs, canteens, flasks, jars, any
-- other) never. Counted by the hour at each look on the liquid's own age (FluidAgeing's fluidAge: air), so it goes
-- with the liquid poured on, the higher count winning a mix, and only pauses in a closed vessel. The Brine Barrel
-- counts its own while the liquid stands in it, with a plank to cover it (BrineBarrel's air), and hands it on.
local Weather = require "TraditionalPreservationCore/Weather"
local FluidAgeing = require "TraditionalPreservationCore/FluidAgeing"
local Action = require "TraditionalPreservationCore/Action"

local Lime = {}

Lime.SLAKED = "TraditionalPreservationCore.SlakedLime"
Lime.AIR_SLAKED = "TraditionalPreservationCore.AirSlakedLime"
Lime.AIR_SLAKE_HOURS = 60 * 24
-- Save key on a Slaked Lime: the hour it was first seen. Never rename it once the mod is out.
Lime.SLAKED_AT_KEY = "tpcSlakedAt"
Lime.WATER = "Water"
Lime.MILK = "MilkOfLime"
Lime.LIMEWATER = "Limewater"
Lime.FLAT = "FlatLimewater"
Lime.LITRES_PER_LIME = 2
Lime.SETTLE_HOURS = 24
Lime.REWETTINGS = 2
-- Save key on the container: never rename it once the mod is out. The rewettings its lime has left.
Lime.SEDIMENT_KEY = "tpcLimeSediment"
Lime.SEDIMENT_LIMES_KEY = "tpcLimeSedimentLimes"   -- the limes stirred in (none noted, before Core 0.1.139: one)
-- Settling counts on its own ledger by place, at any warmth above freezing.
Lime.PROCESS = "limeSettle"
Lime.LEDGER_KEY = "TraditionalPreservationCoreLime"
Lime.SETTLE_CURVE = { { -1, 0 }, { 0, 1 }, { 40, 1 } }
-- The fluid kind's own end lies this far: going flat is the air's (AIR_HOURS in an open vessel), not the clock's.
Lime.FLAT_HOURS = 1e7
Lime.AIR_HOURS = 30 * 24
-- Vanilla's open-topped vessels: lime in them meets the air.
Lime.OPEN = {}
for _, name in ipairs({ "Bucket", "BucketEmpty", "BucketCarved", "BucketForged", "BucketLargeWood", "BucketWood", "PaintbucketEmpty",
    "Pot", "PotForged", "Saucepan", "SaucepanCopper", "Bowl", "ClayBowl", "WaterDish", "CeramicCrucible", "CeramicCrucibleSmall",
    "CeramicTeacup", "Teacup", "ClayMug", "Mugl", "MugSpiffo", "MugWhite", "CopperCup", "MetalCup", "GoldCup", "SilverCup",
    "PlasticCup", "DrinkingGlass", "GlassChampagne", "GlassTumbler", "GlassWine", "Goblet", "Goblet_Gold", "Goblet_Silver",
    "Goblet_Wood", "TinCanEmpty", "WateredCan" }) do
    Lime.OPEN["Base." .. name] = true
end

local EPSILON = 0.001

Lime.REFUSALS = {
    notClean = "IGUI_TraditionalPreservationCore_LimeNotClean",
    noWater = "IGUI_TraditionalPreservationCore_LimeNoWater",
    noLime = "IGUI_TraditionalPreservationCore_LimeNoLime",
    noSediment = "IGUI_TraditionalPreservationCore_LimeNoSediment",
    tooMuchWater = "IGUI_TraditionalPreservationCore_LimeTooMuchWater",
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
    settles = true,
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

-- Air-slaking, on plain numbers: hours left before lime first seen at slakedAt is chalk at now (none seen: all of them).
function Lime.airSlakeLeft(slakedAt, now)
    if not slakedAt then return Lime.AIR_SLAKE_HOURS end
    return math.max(Lime.AIR_SLAKE_HOURS - (now - slakedAt), 0)
end

-- An open vessel's air, on plain numbers: record ({ air, at }, or nil for a first look) brought up to now. Returns
-- the record and true once its air reaches AIR_HOURS.
function Lime.airStep(record, open, now)
    record = record or { air = 0, at = now }
    if open then record.air = record.air + math.max(now - record.at, 0) end
    record.at = now
    return record, record.air >= Lime.AIR_HOURS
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

-- Whether a Slaked Lime has gone to chalk by now (its swap waits for the next look).
function Lime.isAirSlaked(lime, now)
    local modData = lime.getModData and lime:getModData()
    return modData ~= nil and Lime.airSlakeLeft(modData[Lime.SLAKED_AT_KEY], now) <= 0
end

-- The good Slaked Lime a character carries, as a Lua list.
local function goodLimes(character)
    local now = getGameTime():getWorldAgeHours()
    local all, good = character:getInventory():getAllTypeRecurse(Lime.SLAKED), {}
    for i = 0, all:size() - 1 do
        if not Lime.isAirSlaked(all:get(i), now) then table.insert(good, all:get(i)) end
    end
    return good
end

function Lime.limesCarried(character)
    return #goodLimes(character)
end

-- Whether a container holds Milk of Lime or Limewater.
function Lime.holdsLime(item)
    local container = item.getFluidContainer and item:getFluidContainer()
    if not container or container:isEmpty() then return false end
    return container:getSpecificFluidAmount(fluidOf(Lime.MILK)) > EPSILON or container:getSpecificFluidAmount(fluidOf(Lime.LIMEWATER)) > EPSILON
end

-- A look at a container's lime: the open air on its fluidAge counted to now (from this look on when it was last
-- counted in another vessel: airItem); past AIR_HOURS its Milk of Lime and Limewater are Flat Limewater. Returns true
-- if it went flat now.
function Lime.airLook(item, now)
    if not Lime.holdsLime(item) then return false end
    now = now or getGameTime():getWorldAgeHours()
    local fluidAge = item:getModData()[FluidAgeing.KEY] or FluidAgeing.look(item, now)
    if not fluidAge then return false end
    local id = item:getID()
    local record = { air = fluidAge.air or 0, at = fluidAge.airItem == id and fluidAge.airAt or now }
    local _, flat = Lime.airStep(record, Lime.OPEN[item:getFullType()] == true, now)
    fluidAge.air, fluidAge.airAt, fluidAge.airItem = record.air, record.at, id
    if not flat then return false end
    local container = item:getFluidContainer()
    local litres = 0
    for _, name in ipairs({ Lime.MILK, Lime.LIMEWATER }) do
        litres = litres + container:getSpecificFluidAmount(fluidOf(name))
        container:adjustSpecificFluidAmount(fluidOf(name), 0)
    end
    container:addFluid(Lime.FLAT, litres)
    if item.sendSyncEntity then item:sendSyncEntity(nil) end
    return true
end

-- A look at a Slaked Lime: its clock starts at the first, and once AIR_SLAKE_HOURS have passed it is swapped for
-- Slaked Lime (Air-Slaked) where it lies. Returns the item there now.
function Lime.airSlake(lime, now)
    now = now or getGameTime():getWorldAgeHours()
    local modData = lime:getModData()
    if not modData[Lime.SLAKED_AT_KEY] then
        modData[Lime.SLAKED_AT_KEY] = now
        return lime
    end
    if not Lime.isAirSlaked(lime, now) then return lime end
    return Action.replaceItem(lime, instanceItem(Lime.AIR_SLAKED)) or lime
end

function Lime.sedimentOf(item)
    return item:getModData()[Lime.SEDIMENT_KEY] or 0
end

-- The most water the lime settled in an item stirs up: LITRES_PER_LIME for each lime stirred in.
function Lime.sedimentLitres(item)
    return (item:getModData()[Lime.SEDIMENT_LIMES_KEY] or 1) * Lime.LITRES_PER_LIME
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
    local limes = goodLimes(character)
    if Lime.stirRefusalFor(water, #limes) then return 0 end
    local used = Lime.limesFor(water)
    for i = 1, used do Action.removeItem(limes[i]) end
    toMilk(item, water)
    item:getModData()[Lime.SEDIMENT_KEY] = Lime.REWETTINGS
    item:getModData()[Lime.SEDIMENT_LIMES_KEY] = used
    return water
end

-- Stir Up the Lime: a container whose lime has rewettings left, holding clean water only, no more than the lime
-- first made (sedimentLitres).
function Lime.stirUpRefusal(item)
    if Lime.sedimentOf(item) <= 0 then return Lime.REFUSALS.noSediment end
    local water = Lime.waterOnly(item:getFluidContainer())
    if not water then return Lime.REFUSALS.notClean end
    if water < 0.1 - EPSILON then return Lime.REFUSALS.noWater end
    if water > Lime.sedimentLitres(item) + EPSILON then return Lime.REFUSALS.tooMuchWater end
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
