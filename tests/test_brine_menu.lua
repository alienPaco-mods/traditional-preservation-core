-- Checks Stir In Salt's menu (BrineUI) with stand-ins for the engine: the row in a clean water container's submenu,
-- One and All with the salt each takes, greyed with the reason, and what choosing queues.
-- Run from TraditionalPreservationCore: luajit tests/test_brine_menu.lua
local H = dofile("tests/harness.lua")
local check = H.check
package.path = "42/media/lua/shared/?.lua;42/media/lua/client/?.lua;" .. package.path
H.installEvents()
H.installGetText()
local realRequire = require
require = function(name)
    if name:find("^TraditionalPreservationCore/") then return realRequire(name) end
end
local ui = H.installMenus()

ItemTag = { SALT = "base:salt" }
ArrayList = { new = function()
    local list = { items = {} }
    function list:add(item) table.insert(self.items, item) end
    function list:size() return #self.items end
    function list:get(i) return self.items[i + 1] end
    return list
end }
Fluid = { Get = function(name) return { name = name } end }
ISBaseTimedAction = H.class("ISBaseTimedAction")
CharacterActionAnims = { Craft = "Craft" }
dofile("42/media/lua/shared/TimedActions/TPStirInSalt.lua")

local saltUses = 23
local player = { isTimedActionInstant = function() return false end, getInventory = function()
    return { getAllTagRecurse = function(_, tag, list)
        if tag == "base:salt" and saltUses > 0 then
            list:add({ getCurrentUses = function() return saltUses end })
        end
        return list
    end, containsRecursive = function() return true end }
end }
function getSpecificPlayer() return player end
dofile("42/media/lua/client/TraditionalPreservationCore/BrineUI.lua")

local function bucket(fluids)
    local container = { fluids = fluids }
    function container:isEmpty() return next(self.fluids) == nil end
    function container:getAmount()
        local total = 0
        for _, litres in pairs(self.fluids) do total = total + litres end
        return total
    end
    function container:getSpecificFluidAmount(fluid) return self.fluids[fluid.name] or 0 end
    return { class = "InventoryItem", getFluidContainer = function() return container end,
        getDisplayName = function() return "Bucket" end, getTexture = function() return "Item_Bucket" end }
end

local function open(item)
    local context = H.menu()
    H.fire("OnFillInventoryObjectContextMenu", 0, context, { item })
    for _, option in ipairs(context.options) do
        if option.subOption then
            local sub = context:getSubMenu(option.subOption)
            for _, row in ipairs(sub.options) do
                if row.name == getText("ContextMenu_TraditionalPreservationCore_StirInSalt") then return row, context end
            end
        end
    end
end

local row, context = open(bucket({ Water = 10 }))
check("a bucket of clean water has Stir In Salt in its submenu", row ~= nil and row.iconTexture == "Item_Salt")
local sub = context:getSubMenu(row.subOption)
check("One and All (4): 23 uses make 4 litres", #sub.options == 2
    and sub.options[2].name == getText("ContextMenu_TraditionalPreservationCore_PiecesAll", "4")
    and sub.options[2].toolTip.description:find("20 uses", 1, true) ~= nil)
sub.options[1].onSelect(sub.options[1].target, unpack(sub.options[1].args))
check("One queues a stir of a litre", #ui.queued == 1 and ui.queued[1].litres == 1)
row = open(bucket({ Water = 5, TaintedWater = 5 }))
check("tainted water has no row", row == nil)
saltUses = 3
row = open(bucket({ Water = 10 }))
check("too little salt: greyed, saying the uses", row.isDisabled == true and row.toolTip.description:find("3", 1, true) ~= nil)

H.done()
