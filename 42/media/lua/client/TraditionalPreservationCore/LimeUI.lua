-- Traditional Preservation core: Stir In Slaked Lime on a carried container of clean water (Lime), saying how many
-- limes it takes for all the water, greyed with the reason when it can't be done; and Stir Up the Lime on one whose
-- lime has settled and been topped up with clean water, saying how many times more. The action is TPStirInLime.
require "TimedActions/TPStirInLime"
local Lime = require "TraditionalPreservationCore/Lime"
local UI = require "TraditionalPreservationCore/UI"

local LIME_ICON = "Item_Quicklime"

local function onStir(playerObj, item, stirUp)
    ISInventoryPaneContextMenu.transferIfNeeded(playerObj, item)
    ISTimedActionQueue.add(TPStirInLime:new(playerObj, item, stirUp))
end

local function holdsWater(item)
    local water = item.getFluidContainer and Lime.waterOnly(item:getFluidContainer())
    return water ~= nil and water > 0
end

local function fillLimeMenu(playerNum, context, items)
    local item = UI.firstSelected(items, holdsWater)
    if not item then return end
    local playerObj = getSpecificPlayer(playerNum)
    local water = Lime.waterOnly(item:getFluidContainer())
    local subMenu = UI.itemSubMenu(context, item)
    if Lime.sedimentOf(item) > 0 then
        local option = subMenu:addOption(getText("ContextMenu_TraditionalPreservationCore_StirUpLime"), playerObj, onStir, item, true)
        option.iconTexture = getTexture(LIME_ICON)
        local refusal = Lime.stirUpRefusal(item)
        if refusal then return UI.disable(option, getText(refusal)) end
        UI.tooltip(option, UI.say("IGUI_TraditionalPreservationCore_LimeStirUpHelp", tostring(Lime.sedimentOf(item) - 1)))
        return
    end
    local limes = Lime.limesCarried(playerObj)
    local option = subMenu:addOption(getText("ContextMenu_TraditionalPreservationCore_StirInLime"), playerObj, onStir, item, false)
    option.iconTexture = getTexture(LIME_ICON)
    local refusal = Lime.stirRefusalFor(water, limes)
    local needed, litres = tostring(Lime.limesFor(water)), string.format("%.1f", water)
    if refusal then return UI.disable(option, UI.say(refusal, needed, litres, tostring(limes))) end
    UI.tooltip(option, UI.say("IGUI_TraditionalPreservationCore_LimeHelp", needed, litres))
end

Events.OnFillInventoryObjectContextMenu.Add(fillLimeMenu)
