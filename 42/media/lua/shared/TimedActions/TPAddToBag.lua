-- Traditional Preservation core: tipping one bag of food into another of the same type (BulkBags.addTo).
require "TimedActions/ISBaseTimedAction"

TPAddToBag = ISBaseTimedAction:derive("TPAddToBag")

local BulkBags = require "TraditionalPreservationCore/BulkBags"
local Action = require "TraditionalPreservationCore/Action"

TPAddToBag.TICKS = 40

function TPAddToBag:isValid()
    local inventory = self.character:getInventory()
    return inventory:containsRecursive(self.source) and inventory:containsRecursive(self.target)
        and BulkBags.canAdd(self.source, self.target)
end

function TPAddToBag:start()
    self:setActionAnim(CharacterActionAnims.Craft)
end

function TPAddToBag:complete()
    return BulkBags.addTo(self.source, self.target) > 0
end

function TPAddToBag:perform()
    ISBaseTimedAction.perform(self)
end

function TPAddToBag:getDuration()
    return Action.duration(self.character, TPAddToBag.TICKS)
end

function TPAddToBag:new(character, source, target)
    local o = ISBaseTimedAction.new(self, character)
    o.source = source
    o.target = target
    o.maxTime = o:getDuration()
    return o
end
