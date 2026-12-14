-- Traditional Preservation core: Add to on a bag of food that never spoils (BulkBags): a row for each other bag of the
-- same type carried that isn't full, saying how full it is; the action is TPAddToBag.
require "TimedActions/TPAddToBag"
local BulkBags = require "TraditionalPreservationCore/BulkBags"
local UI = require "TraditionalPreservationCore/UI"

local function onAdd(playerObj, source, target)
    ISInventoryPaneContextMenu.transferIfNeeded(playerObj, source)
    ISInventoryPaneContextMenu.transferIfNeeded(playerObj, target)
    ISTimedActionQueue.add(TPAddToBag:new(playerObj, source, target))
end

local function fillAddToMenu(playerNum, context, items)
    local source = UI.firstSelected(items, BulkBags.takes)
    if not source or source:getCurrentUses() <= 0 then return end
    local playerObj = getSpecificPlayer(playerNum)
    local found = playerObj:getInventory():getAllEvalRecurse(function(item) return BulkBags.canAdd(source, item) end)
    if found:size() == 0 then return end
    local option = context:addOption(getText("ContextMenu_TraditionalPreservationCore_AddToBag"))
    option.iconTexture = source:getTex()
    local subMenu = context:getNew(context)
    context:addSubMenu(option, subMenu)
    for i = 0, found:size() - 1 do
        local target = found:get(i)
        local row = subMenu:addOption(UI.say("ContextMenu_TraditionalPreservationCore_AddToBagRow", target:getDisplayName(),
            UI.percent(target:getCurrentUses() / math.max(BulkBags.fullUses(target), 1))), playerObj, onAdd, source, target)
        row.itemForTexture = target
    end
end

Events.OnFillInventoryObjectContextMenu.Add(fillAddToMenu)
