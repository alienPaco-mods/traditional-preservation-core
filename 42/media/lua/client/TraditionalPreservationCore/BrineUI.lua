-- Traditional Preservation core: Stir In Salt on a carried container of clean water (Brine). In the container's own
-- submenu (with vanilla's recipes for it), a row with One (a litre) and All (as many litres as the water and the salt
-- carried allow), each saying the salt it takes; greyed, with the reason, when it can't be done. The action is
-- TPStirInSalt.
require "TimedActions/TPStirInSalt"
local Brine = require "TraditionalPreservationCore/Brine"
local UI = require "TraditionalPreservationCore/UI"
local Uses = require "TraditionalPreservationCore/Uses"

local SALT_ICON = "Item_Salt"

local function onStir(playerObj, item, litres)
    ISInventoryPaneContextMenu.transferIfNeeded(playerObj, item)
    ISTimedActionQueue.add(TPStirInSalt:new(playerObj, item, litres))
end

-- A container holding some clean water (and maybe Brine already), nothing else.
local function holdsWater(item)
    local water = item.getFluidContainer and Brine.waterAndBrine(item:getFluidContainer())
    return water ~= nil and water > 0
end

local function fillStirMenu(playerNum, context, items)
    local item = UI.firstSelected(items, holdsWater)
    if not item then return end
    local playerObj = getSpecificPlayer(playerNum)
    local water = Brine.waterAndBrine(item:getFluidContainer())
    local uses = Uses.count(playerObj, ItemTag.SALT)
    local parent = UI.itemSubMenu(context, item):addOption(getText("ContextMenu_TraditionalPreservationCore_StirInSalt"))
    parent.iconTexture = getTexture(SALT_ICON)
    local refusal = Brine.refusalFor(water, uses)
    if refusal then
        return UI.disable(parent, UI.say(refusal, tostring(Brine.SALT_USES_PER_LITRE), tostring(uses)))
    end
    UI.tooltip(parent, UI.say("IGUI_TraditionalPreservationCore_BrineHelp", tostring(Brine.SALT_USES_PER_LITRE)))
    local subMenu = context:getNew(context)
    context:addSubMenu(parent, subMenu)
    local all = Brine.stirLitres(water, uses)
    local rows = { { 1, getText("ContextMenu_TraditionalPreservationCore_PiecesOne") } }
    if all > 1 then table.insert(rows, { nil, UI.say("ContextMenu_TraditionalPreservationCore_PiecesAll", tostring(all)) }) end
    for _, row in ipairs(rows) do
        local litres = row[1] or all
        local option = subMenu:addOption(row[2], playerObj, onStir, item, row[1])
        option.iconTexture = getTexture(SALT_ICON)
        UI.tooltip(option, UI.say("IGUI_TraditionalPreservationCore_BrineTakes", tostring(litres),
            tostring(litres * Brine.SALT_USES_PER_LITRE), tostring(uses)))
    end
end

Events.OnFillInventoryObjectContextMenu.Add(fillStirMenu)
