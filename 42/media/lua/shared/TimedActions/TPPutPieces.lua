-- Traditional Preservation core: putting pieces from the inventory into something as a fluid, as many as fit, the
-- oldest first (Fish & Meat's Put Fat in the Cauldron, Dairy's Put Butter in the Cauldron and in a Pot; PiecesUI makes
-- the rows). Where they go is the destination's say, so one action serves every one:
--   into = { here(character): it is still there to put into, room(asFluid): how many fit now,
--            put(asFluid, hoursLeft, now, shares): puts that many (hoursLeft and share per piece), returns how many went in,
--            station: the station or fire to face, or nil; item: the vessel, for a carried one; after(): optional }
-- Cauldron.piecesInto(fire) and ItemFluid.piecesInto(item) make them.
-- asFluid: { fluid, pieceMl, hoursLeft = function(item) the hours until it would go off, share = optional function(item)
-- 0 to 1: a part piece's share of pieceMl (Dairy's butter partly used, or churned small); a whole piece without it,
-- most = optional function(character): how many may go in at most now (Fruits and Vegetables' beets, by the water
-- carried), after = optional function(character, count): takes what count pieces need besides (their water) }.
require "TimedActions/ISBaseTimedAction"

TPPutPieces = ISBaseTimedAction:derive("TPPutPieces")

local Action = require "TraditionalPreservationCore/Action"

local TICKS_A_PIECE = 15

-- The pieces still on the player and not rotten.
local function piecesHere(self)
    local inventory, here = self.character:getInventory(), {}
    for _, item in ipairs(self.pieces) do
        if inventory:containsRecursive(item) and not item:isRotten() then table.insert(here, item) end
    end
    return here
end

function TPPutPieces:isValid()
    return self.into.here(self.character) and #piecesHere(self) > 0 and self.into.room(self.asFluid) > 0
        and (not self.asFluid.most or self.asFluid.most(self.character) > 0)
end

function TPPutPieces:waitToStart()
    if not self.into.station then return false end
    self.character:faceThisObject(self.into.station)
    return self.character:shouldBeTurning()
end

function TPPutPieces:start()
    self:setActionAnim("Loot")
end

function TPPutPieces:complete()
    local pieces, hoursLeft, shares = piecesHere(self), {}, {}
    local most = self.asFluid.most and self.asFluid.most(self.character)
    while most and #pieces > most do table.remove(pieces) end
    for index, item in ipairs(pieces) do
        hoursLeft[index] = self.asFluid.hoursLeft(item)
        shares[index] = self.asFluid.share and self.asFluid.share(item) or 1
    end
    local count = self.into.put(self.asFluid, hoursLeft, getGameTime():getWorldAgeHours(), shares)
    for index = 1, count do Action.removeItem(pieces[index]) end
    if count > 0 and self.asFluid.after then self.asFluid.after(self.character, count) end
    if self.into.after then self.into.after() end
    return count > 0
end

function TPPutPieces:perform()
    ISBaseTimedAction.perform(self)
end

function TPPutPieces:getDuration()
    return Action.duration(self.character, TICKS_A_PIECE * #self.pieces)
end

function TPPutPieces:new(character, into, asFluid, pieces)
    local o = ISBaseTimedAction.new(self, character)
    o.into = into
    o.asFluid = asFluid
    o.pieces = pieces
    o.maxTime = o:getDuration()
    return o
end
