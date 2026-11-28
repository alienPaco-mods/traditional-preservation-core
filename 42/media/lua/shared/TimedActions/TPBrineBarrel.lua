-- Traditional Preservation core: the hand jobs at a Brine Barrel (BrineBarrel.lua; Fruits and Vegetables'
-- TPKrautBarrel until 0.1.83). "pack" packs one piece (its kind's), "unpack" takes everything packed back out before
-- it is salted and compressed, "compress" lays the cloth, the board and the stone on it with the salt (sealing it),
-- "take" takes one piece out of a ready barrel, "empty" empties a spoiled one, and "unseal" lifts the board and stone
-- off (they come back only so). The brine (user, 2026-11-27): "starter" pours the kind's starter of its brine from item
-- onto a packing barrel, "draw" draws one off a ready one into item, "drain" fills item from a barrel of brine, "pour"
-- pours item's brine into an empty barrel or one of brine, and "putback" puts a piece taken out (item) back under the
-- brine.
require "TimedActions/ISBaseTimedAction"

TPBrineBarrel = ISBaseTimedAction:derive("TPBrineBarrel")

local BrineBarrel = require "TraditionalPreservationCore/BrineBarrel"
local Action = require "TraditionalPreservationCore/Action"
local Uses = require "TraditionalPreservationCore/Uses"
local FluidAgeing = require "TraditionalPreservationCore/FluidAgeing"
local DURATIONS = { pack = 120, unpack = 150, compress = 250, take = 40, empty = 150, starter = 60, draw = 60, drain = 120,
    pour = 120, putback = 40, unseal = 100 }

-- Brought up to the minute first, so a barrel that has just turned is seen as it is now.
local function barrelNow(self)
    if TraditionalPreservationCoreBrineBarrel then TraditionalPreservationCoreBrineBarrel.refresh(self.station) end
    return BrineBarrel.of(self.station)
end

local function inInventory(self, item)
    return item ~= nil and self.character:getInventory():containsRecursive(item)
end

-- What the character has in reach for salting and compressing, as BrineBarrel.sealRefusal reads it, and the cloth,
-- board and stone.
function TPBrineBarrel.compressKit(character)
    local inventory = character:getInventory()
    local function first(fullTypes)
        for fullType in pairs(fullTypes) do
            local item = inventory:getFirstTypeRecurse(fullType)
            if item then return item end
        end
    end
    local kit = {
        cloth = first(BrineBarrel.CLOTHS),
        board = inventory:getFirstTypeRecurse(BrineBarrel.BOARD),
        stone = inventory:getFirstTypeRecurse(BrineBarrel.STONE),
    }
    kit.salt = Uses.count(character, ItemTag.SALT)
    return kit
end

-- Why this piece can't be packed, or nil: its kind's word.
local function packRefusal(barrel, item)
    local kind = BrineBarrel.kindFor(item)
    if not kind then return "NotForBarrel" end
    return kind.packRefusal(barrel, item)
end
TPBrineBarrel.packRefusal = packRefusal

-- The kind's brine: its fluid, its mouldy fluid and its starter's litres.
local function brineOf(barrel)
    return BrineBarrel.batchKind(barrel).brine
end

function TPBrineBarrel:isValid()
    if not self.station:getSquare() then return false end
    local barrel = BrineBarrel.of(self.station)
    local stage = BrineBarrel.stage(barrel)
    local kind = BrineBarrel.batchKind(barrel)
    if not kind then return false end
    local brine = kind.brine
    if self.mode == "pack" then
        return inInventory(self, self.item) and not self.item:isRotten() and packRefusal(barrel, self.item) == nil
    elseif self.mode == "unpack" then
        return stage == BrineBarrel.PACKING
    elseif self.mode == "compress" then
        -- The kit is looked for once, before the action starts, and again as it ends: not on every tick.
        return self.started or BrineBarrel.sealRefusal(barrel, TPBrineBarrel.compressKit(self.character)) == nil
    elseif self.mode == "take" then
        return stage == BrineBarrel.READY and kind.portionsLeft(barrel, self.which) > 0 and not BrineBarrel.pressed(barrel)
    elseif self.mode == "starter" then
        return inInventory(self, self.item) and BrineBarrel.onlyFluid(self.item, brine.fluid) >= brine.starter - 1e-6
            and BrineBarrel.starterRefusal(barrel) == nil
    elseif self.mode == "draw" then
        return inInventory(self, self.item) and BrineBarrel.roomFor(self.item, brine.fluid) >= brine.starter - 1e-6
            and BrineBarrel.drawRefusal(barrel) == nil
    elseif self.mode == "drain" then
        return inInventory(self, self.item) and stage == BrineBarrel.BRINE and not BrineBarrel.pressed(barrel)
            and BrineBarrel.roomFor(self.item, BrineBarrel.brineFluid(barrel)) > 0
    elseif self.mode == "pour" then
        return inInventory(self, self.item) and BrineBarrel.onlyFluid(self.item, brine.fluid) > 0 and BrineBarrel.pourRefusal(barrel) == nil
    elseif self.mode == "unseal" then
        return BrineBarrel.unsealRefusal(barrel) == nil
    elseif self.mode == "putback" then
        return inInventory(self, self.item) and kind.isPortion(self.item) ~= nil
            and BrineBarrel.putBackRefusal(barrel, kind.isFresh(self.item)) == nil
    end
    return stage == BrineBarrel.SPOILED
end

function TPBrineBarrel:waitToStart()
    self.character:faceThisObject(self.station)
    return self.character:shouldBeTurning()
end

function TPBrineBarrel:start()
    self.started = true
    self:setActionAnim("Loot")
end

-- The board and stone, back when it is unsealed (user, 2026-11-27: Unseal, not the last piece, gives them back).
local function givePress(character)
    Actions.addOrDropItem(character, instanceItem(BrineBarrel.BOARD))
    Actions.addOrDropItem(character, instanceItem(BrineBarrel.STONE))
end

function TPBrineBarrel:complete()
    local barrel = barrelNow(self)
    local character = self.character
    local now = getGameTime():getWorldAgeHours()
    local kind = BrineBarrel.batchKind(barrel)
    local brine = brineOf(barrel)
    if self.mode == "pack" then
        if inInventory(self, self.item) and packRefusal(barrel, self.item) == nil then
            BrineBarrel.kindFor(self.item).pack(barrel, self.item, now)
            Action.removeItem(self.item)
        end
    elseif self.mode == "unpack" then
        for _, piece in ipairs(BrineBarrel.unpack(barrel, now)) do
            if piece.brine then
                -- The starter back into a carried container with room for it; with none, it is poured away.
                local into = TPBrineBarrel.brineContainer(character, piece.brine, brine.fluid)
                if into then BrineBarrel.fillWith(into, brine.fluid, piece.brine, nil, kind) end
            else
                local item = instanceItem(piece.fullType)
                item:setAge(piece.age)
                Actions.addOrDropItem(character, item)
            end
        end
    elseif self.mode == "starter" then
        if BrineBarrel.onlyFluid(self.item, brine.fluid) >= brine.starter - 1e-6 and BrineBarrel.addStarter(barrel) then
            BrineBarrel.takeFluid(self.item, brine.fluid, brine.starter)
        end
    elseif self.mode == "draw" then
        if BrineBarrel.roomFor(self.item, brine.fluid) >= brine.starter - 1e-6 then
            BrineBarrel.fillWith(self.item, brine.fluid, BrineBarrel.drawStarter(barrel), nil, kind)
        end
    elseif self.mode == "drain" then
        local fluid = BrineBarrel.brineFluid(barrel)
        local room = BrineBarrel.roomFor(self.item, fluid)
        if room > 0 then
            local litres, drained, fluidAge = BrineBarrel.drainBrine(barrel, room)
            BrineBarrel.fillWith(self.item, drained or fluid, litres, fluidAge, kind)
        end
    elseif self.mode == "pour" then
        local litres = BrineBarrel.onlyFluid(self.item, brine.fluid)
        local fluidAge = FluidAgeing.sourceFluidAge(self.item, now)
        local took = BrineBarrel.pourBrine(barrel, litres, fluidAge)
        if took > 0 then BrineBarrel.takeFluid(self.item, brine.fluid, took) end
    elseif self.mode == "putback" then
        if kind.putBack(barrel, self.item, kind.getLedger()) then Action.removeItem(self.item) end
    elseif self.mode == "compress" then
        local kit = TPBrineBarrel.compressKit(character)
        if BrineBarrel.sealRefusal(barrel, kit) == nil then
            Uses.take(character, ItemTag.SALT, BrineBarrel.saltNeeded(barrel))
            Action.removeItem(kit.cloth)
            Action.removeItem(kit.board)
            Action.removeItem(kit.stone)
            local xp = kind.sealXp and kind.sealXp(barrel) or 0
            BrineBarrel.seal(barrel, kind.getLedger(), now)
            character:getXp():AddXP(Perks.Cooking, xp)
        end
    elseif self.mode == "take" then
        local taken = kind.take(barrel, self.which)
        if taken then Actions.addOrDropItem(character, kind.output(taken)) end
    elseif self.mode == "unseal" then
        if BrineBarrel.unseal(barrel) then givePress(character) end
    else
        BrineBarrel.emptySpoiled(barrel)
    end
    if TraditionalPreservationCoreBrineBarrel then TraditionalPreservationCoreBrineBarrel.refresh(self.station) end
    return true
end

function TPBrineBarrel:perform()
    ISBaseTimedAction.perform(self)
end

function TPBrineBarrel:getDuration()
    return Action.duration(self.character, DURATIONS[self.mode])
end

-- A carried container with room for litres of fluid (empty, or holding only it), or nil.
function TPBrineBarrel.brineContainer(character, litres, fluid)
    local found
    local items = character:getInventory():getAllEvalRecurse(function(item)
        return BrineBarrel.roomFor(item, fluid) >= litres - 1e-6
    end)
    if items:size() > 0 then found = items:get(0) end
    return found
end

-- item is the piece for "pack", the container for the brine's modes, the piece taken out for "putback"; which is what
-- a "take" takes (the kind's word: Fruits and Vegetables' "cabbage" or "turnip").
function TPBrineBarrel:new(character, station, mode, item, which)
    local o = ISBaseTimedAction.new(self, character)
    o.station = station
    o.mode = mode
    o.item = item
    o.which = which
    o.maxTime = o:getDuration()
    return o
end
