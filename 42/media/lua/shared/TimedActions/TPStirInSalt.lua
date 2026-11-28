-- Traditional Preservation core: stirring carried salt into a container of clean water to make Brine (Brine.stirIn),
-- a litre (litres 1) or all it can (litres nil).
require "TimedActions/ISBaseTimedAction"

TPStirInSalt = ISBaseTimedAction:derive("TPStirInSalt")

local Brine = require "TraditionalPreservationCore/Brine"
local Action = require "TraditionalPreservationCore/Action"

TPStirInSalt.TICKS_PER_LITRE = 30
TPStirInSalt.MOST_TICKS = 300

function TPStirInSalt:isValid()
    return self.character:getInventory():containsRecursive(self.item) and Brine.stirRefusal(self.item, self.character) == nil
end

function TPStirInSalt:start()
    self:setActionAnim(CharacterActionAnims.Craft)
end

function TPStirInSalt:complete()
    return Brine.stirIn(self.item, self.character, self.litres) > 0
end

function TPStirInSalt:perform()
    ISBaseTimedAction.perform(self)
end

-- A little stirring a litre, no longer past a few.
function TPStirInSalt:getDuration()
    local water = Brine.waterAndBrine(self.item:getFluidContainer()) or 0
    local litres = math.max(1, self.litres or math.floor(water))
    return Action.duration(self.character, math.min(TPStirInSalt.TICKS_PER_LITRE * litres, TPStirInSalt.MOST_TICKS))
end

-- litres: 1 for One, nil for All.
function TPStirInSalt:new(character, item, litres)
    local o = ISBaseTimedAction.new(self, character)
    o.item = item
    o.litres = litres
    o.maxTime = o:getDuration()
    return o
end
