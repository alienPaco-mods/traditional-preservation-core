-- Checks Add to for bags of food that never spoils. Run from TraditionalPreservationCore: luajit tests/test_bulk_bags.lua
local H = dofile("tests/harness.lua")
local check, near = H.check, H.near
package.path = "42/media/lua/shared/?.lua;" .. package.path
local BulkBags = require "TraditionalPreservationCore/BulkBags"

local function bag(fullType, baseHunger, share, values, replace)
    local it = { fullType = fullType, base = baseHunger, v = {} }
    for name, full in pairs(values) do it.v[name] = full * share end
    it.v.HungChange = baseHunger * share
    function it:getFullType() return self.fullType end
    function it:getBaseHunger() return self.base end
    function it:getCurrentUses() return math.floor(math.abs(self.v.HungChange) * 100 + 1e-6) end
    function it:getReplaceOnUseFullType() return replace end
    function it:getContainer() return self.container end
    for _, value in ipairs(BulkBags.VALUES) do
        local get, set = value[1], value[2]
        local name = set:gsub("^set", "")
        it[get] = function(self) return self.v[name] or 0 end
        it[set] = function(self, x) self.v[name] = x end
    end
    return it
end
local function inventory(items)
    local inv = { items = {} }
    function inv:Remove(item) for i, held in ipairs(self.items) do if held == item then table.remove(self.items, i) return end end end
    function inv:AddItem(fullType) local made = { fullType = fullType }; table.insert(self.items, made); return made end
    for _, item in ipairs(items) do item.container = inv; table.insert(inv.items, item) end
    return inv
end

local PASTA = { Calories = 3360, Carbohydrates = 656, Proteins = 112, Lipids = 16, ThirstChange = 60, UnhappyChange = 40 }
local a, b = bag("Base.Pasta", -0.6, 2 / 6, PASTA), bag("Base.Pasta", -0.6, 3 / 6, PASTA)
local inv = inventory({ a, b })
check("listed: Pasta, Flour, Brown Sugar; a mod adds its own", BulkBags.takes(a) and BulkBags.takes(bag("Base.Flour2", -0.6, 1, {}))
    and BulkBags.takes(bag("Base.SugarBrown", -0.3, 1, {})) and not BulkBags.takes(bag("Base.Rice", -0.6, 1, {})))
check("a full bag is 60 uses, a half one has room for 30", BulkBags.fullUses(b) == 60 and BulkBags.room(b) == 30)
check("two part bags of the same type can be added", BulkBags.canAdd(a, b) and not BulkBags.canAdd(a, a)
    and not BulkBags.canAdd(a, bag("Base.Flour2", -0.6, 0.5, {})))
local total = a.v.Calories + b.v.Calories
check("2 portions into 3: all go, the bag is 5 sixths", BulkBags.addTo(a, b) == 20 and b:getCurrentUses() == 50
    and near(b.v.Calories, 3360 * 5 / 6) and near(b.v.ThirstChange, 50) and near(b.v.UnhappyChange, 40 * 5 / 6))
check("the empty bag is gone, nothing gained", #inv.items == 1 and near(b.v.Calories, total))
local c = bag("Base.Pasta", -0.6, 3 / 6, PASTA)
inventory({ c, b })
check("3 portions into a bag with room for 1: 1 goes, 2 stay", BulkBags.addTo(c, b) == 10 and b:getCurrentUses() == 60
    and c:getCurrentUses() == 20 and near(c.v.Calories + b.v.Calories, 3360 * 8 / 6))
check("a full bag takes no more", not BulkBags.canAdd(c, b))
BulkBags.add("Test.BagOfSalt")
local salt1, salt2 = bag("Test.BagOfSalt", -0.5, 0.2, { ThirstChange = 100 }, "Base.PaperBag"), bag("Test.BagOfSalt", -0.5, 0.4, { ThirstChange = 100 }, "Base.PaperBag")
local saltInv = inventory({ salt1, salt2 })
local moved, left = BulkBags.addTo(salt1, salt2)
check("a Bag of Salt tipped empty leaves its Paper Bag", moved == 10 and left and left.fullType == "Base.PaperBag"
    and salt2:getCurrentUses() == 30 and #saltInv.items == 2)

H.done()
