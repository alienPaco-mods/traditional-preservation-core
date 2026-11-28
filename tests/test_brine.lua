-- Checks Brine (Stir In Salt: carried salt dissolved into clean water, 5 uses a litre) outside the game.
-- Run from TraditionalPreservationCore: luajit tests/test_brine.lua
local H = dofile("tests/harness.lua")
local check = H.check
H.useModPaths()

ItemTag = { SALT = "base:salt" }
ArrayList = { new = function()
    local list = { items = {} }
    function list:add(item) table.insert(self.items, item) end
    function list:size() return #self.items end
    function list:get(i) return self.items[i + 1] end
    return list
end }
Fluid = { Get = function(name) return { name = name } end }

local Brine = require "TraditionalPreservationCore/Brine"

-- Plain rules
check("a litre takes 5 uses, as a litre of Brine boils to an Evaporated Salt", Brine.SALT_USES_PER_LITRE == 5)
check("as many whole litres as the water and the salt allow", Brine.stirLitres(10, 23) == 4 and Brine.stirLitres(2.5, 50) == 2
    and Brine.stirLitres(10, 50) == 10)
check("One is a litre", Brine.stirLitres(10, 50, 1) == 1)
check("too little salt or water: none", Brine.stirLitres(10, 4) == 0 and Brine.stirLitres(0.6, 50) == 0)
check("refusals: not clean, under a litre of water, under 5 uses", Brine.refusalFor(nil, 50) == Brine.REFUSALS.notClean
    and Brine.refusalFor(0.5, 50) == Brine.REFUSALS.noWater and Brine.refusalFor(3, 4) == Brine.REFUSALS.noSalt
    and Brine.refusalFor(3, 5) == nil)

-- The engine: a stand-in container of fluids by name, and salt carried.
local function bucket(fluids)
    local container = { fluids = fluids }
    function container:isEmpty() return self:getAmount() <= 0 end
    function container:getAmount()
        local total = 0
        for _, litres in pairs(self.fluids) do total = total + litres end
        return total
    end
    function container:getSpecificFluidAmount(fluid) return self.fluids[fluid.name] or 0 end
    function container:adjustSpecificFluidAmount(fluid, litres) self.fluids[fluid.name] = litres > 0 and litres or nil end
    function container:addFluid(name, litres) self.fluids[name] = (self.fluids[name] or 0) + litres end
    return { getFluidContainer = function() return container end, sendSyncEntity = function() end, container = container }
end
local function salt(uses)
    local o = { tag = "base:salt", uses = uses }
    function o:getCurrentUses() return self.uses end
    function o:setCurrentUses(n) self.uses = n end
    function o:getWorldItem() return nil end
    function o:getContainer() return { Remove = function() o.removed = true end } end
    return o
end
local function carrying(items)
    return { getInventory = function()
        return { getAllTagRecurse = function(_, tag, list)
            for _, item in ipairs(items) do if item.tag == tag then list:add(item) end end
            return list
        end }
    end }
end

local water = bucket({ Water = 10 })
local bag = salt(50)
local who = carrying({ bag })
check("clean water reads as its water and no Brine", Brine.waterAndBrine(water.container) == 10)
check("One turns a litre into Brine and takes 5 uses", Brine.stirIn(water, who, 1) == 1
    and water.container.fluids.Water == 9 and water.container.fluids.Brine == 1 and bag.uses == 45)
check("All turns the rest the salt allows", Brine.stirIn(water, who) == 9 and water.container.fluids.Water == nil
    and water.container.fluids.Brine == 10 and bag.uses == 0)
local tainted = bucket({ Water = 5, TaintedWater = 5 })
check("tainted water is refused, nothing taken", Brine.stirIn(tainted, carrying({ salt(50) })) == 0
    and Brine.stirRefusal(tainted, carrying({ salt(50) })) == Brine.REFUSALS.notClean)
local milk = bucket({ CowMilk = 5 })
check("so is anything else", Brine.waterAndBrine(milk.container) == nil)
local weak = bucket({ Water = 6, Brine = 4 })
check("a weak brine is made stronger", Brine.stirIn(weak, carrying({ salt(10) })) == 2 and weak.container.fluids.Brine == 6)

H.done()
