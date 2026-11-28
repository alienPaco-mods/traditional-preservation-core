-- Traditional Preservation core: Brine, salt dissolved in water. The fluid is Core's (scripts/
-- TraditionalPreservationCore_fluids.txt), under the name Salt's code and saves read; Salt's springs and leaching make
-- it too. Stir In Salt (BrineUI, action TPStirInSalt) dissolves carried salt (Uses, ItemTag.SALT) into a container of
-- clean water: SALT_USES_PER_LITRE uses turn a litre of its water into Brine. That is the reverse of Salt's boil, where
-- a litre of Brine gives an Evaporated Salt (5 uses), so stirring and boiling never make salt. A container holding
-- only clean Water, or Water and Brine (a brine made stronger), takes it, a whole litre at a time; tainted water or
-- anything else is refused, so what it makes is clean.
local Uses = require "TraditionalPreservationCore/Uses"

local Brine = {}

Brine.FLUID = "Brine"
Brine.WATER = "Water"
Brine.SALT_USES_PER_LITRE = 5   -- Salt's: 1 L of Brine boils to 1 Evaporated Salt, half a vanilla shaker

-- Litres a container may hold past its water and Brine and still count as holding only those (the engine's float
-- rounding).
local EPSILON = 0.001

-- Why salt can't be stirred in, as translation keys (Brine.stirRefusal).
Brine.REFUSALS = {
    notClean = "IGUI_TraditionalPreservationCore_BrineNotClean",
    noWater = "IGUI_TraditionalPreservationCore_BrineNoWater",
    noSalt = "IGUI_TraditionalPreservationCore_BrineNoSalt",
}

-- Whole litres of water to turn into Brine: as many as wanted (all when nil), the water there and the salt uses
-- carried allow.
function Brine.stirLitres(water, uses, wanted)
    local most = math.min(math.floor(water + EPSILON), math.floor(uses / Brine.SALT_USES_PER_LITRE + EPSILON))
    if wanted then most = math.min(most, wanted) end
    return math.max(most, 0)
end

-- Why litres of water and uses of salt make no Brine (a key of REFUSALS), or nil when they make a litre or more.
function Brine.refusalFor(water, uses)
    if not water then return Brine.REFUSALS.notClean end
    if water < 1 - EPSILON then return Brine.REFUSALS.noWater end
    if uses < Brine.SALT_USES_PER_LITRE then return Brine.REFUSALS.noSalt end
    return nil
end

-- The engine

-- Vanilla's fluid objects, looked up the first time each is asked for (the engine may not have them at load).
local fluids = {}
local function fluidOf(name)
    fluids[name] = fluids[name] or Fluid.Get(name)
    return fluids[name]
end

-- Litres of clean water and of Brine in a fluid container holding nothing else; nil when empty or holding anything
-- else (tainted water among it).
function Brine.waterAndBrine(container)
    if not container or container:isEmpty() then return nil end
    local water = container:getSpecificFluidAmount(fluidOf(Brine.WATER))
    local brine = container:getSpecificFluidAmount(fluidOf(Brine.FLUID))
    if container:getAmount() - water - brine > EPSILON then return nil end
    return water, brine
end

-- Why salt can't be stirred into an item's fluid now (a key of REFUSALS), or nil.
function Brine.stirRefusal(item, character)
    local water = Brine.waterAndBrine(item:getFluidContainer())
    return Brine.refusalFor(water, Uses.count(character, ItemTag.SALT))
end

-- Stirs salt into an item's water, wanted whole litres (all it can when nil), and takes the salt from what the
-- character has in reach. Returns the litres turned into Brine (0 when refused).
function Brine.stirIn(item, character, wanted)
    local container = item:getFluidContainer()
    local water = Brine.waterAndBrine(container)
    local uses = Uses.count(character, ItemTag.SALT)
    if Brine.refusalFor(water, uses) then return 0 end
    local litres = Brine.stirLitres(water, uses, wanted)
    if litres <= 0 then return 0 end
    -- adjustSpecificFluidAmount sets the amount (ENGINE_NOTES), so the water left is set and the Brine added.
    container:adjustSpecificFluidAmount(fluidOf(Brine.WATER), water - litres)
    container:addFluid(Brine.FLUID, litres)
    Uses.take(character, ItemTag.SALT, litres * Brine.SALT_USES_PER_LITRE)
    item:sendSyncEntity(nil)
    return litres
end

return Brine
