-- Traditional Preservation core: stirring slaked lime into a container of clean water (Lime.stirIn), or stirring up
-- the lime settled in it with fresh water (Lime.stirUp, stirUp true).
require "TimedActions/ISBaseTimedAction"

TPStirInLime = ISBaseTimedAction:derive("TPStirInLime")

local Lime = require "TraditionalPreservationCore/Lime"
local Action = require "TraditionalPreservationCore/Action"

TPStirInLime.TICKS_PER_LITRE = 30
TPStirInLime.MOST_TICKS = 300

function TPStirInLime:isValid()
    if not self.character:getInventory():containsRecursive(self.item) then return false end
    if self.stirUp then return Lime.stirUpRefusal(self.item) == nil end
    return Lime.stirRefusal(self.item, self.character) == nil
end

function TPStirInLime:start()
    self:setActionAnim(CharacterActionAnims.Craft)
end

function TPStirInLime:complete()
    if self.stirUp then return Lime.stirUp(self.item) > 0 end
    return Lime.stirIn(self.item, self.character) > 0
end

function TPStirInLime:perform()
    ISBaseTimedAction.perform(self)
end

function TPStirInLime:getDuration()
    local water = Lime.waterOnly(self.item:getFluidContainer()) or 0
    return Action.duration(self.character, math.min(TPStirInLime.TICKS_PER_LITRE * math.max(1, math.floor(water)), TPStirInLime.MOST_TICKS))
end

function TPStirInLime:new(character, item, stirUp)
    local o = ISBaseTimedAction.new(self, character)
    o.item = item
    o.stirUp = stirUp
    o.maxTime = o:getDuration()
    return o
end
