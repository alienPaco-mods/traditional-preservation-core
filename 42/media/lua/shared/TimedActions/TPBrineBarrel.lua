-- Traditional Preservation core: the hand jobs at a Brine Barrel (BrineBarrel.lua; Fruits and Vegetables'
-- TPKrautBarrel until 0.1.83). "pack" packs one piece (its kind's), "unpack" takes everything packed back out before
-- it is salted and compressed, "compress" lays the cloth, the board and the stone on it with the salt (sealing it),
-- "take" takes one piece out of a ready barrel, "empty" empties a spoiled one, "pourout" pours mouldy brine out onto the
-- floor, and "unseal" lifts the board and stone
-- off (they come back only so). The brine (user, 2026-11-27): "starter" pours the kind's starter of its brine from item
-- onto a packing barrel, "draw" draws one off a ready one into item, "drain" fills item from a barrel of brine, "pour"
-- pours item's brine into an empty barrel or one of brine, and "putback" puts a piece taken out (item) back under the
-- brine. A kind with poured brine (Dairy's cheese): "mix" pours item's Brine and clean water over a packing barrel;
-- Unpack gives that back too. "cover" lays a carried plank on a barrel of a kind with cover, "uncover" gives it back.
-- A kind of plain brine (Dairy's salted eggs): "pour" takes Brine and water at least its least strength, and "salt"
-- stirs carried salt into the barrel's brine, up to saturated.
-- which names the kind for "starter", "pour" and "mix" on a barrel no kind has claimed.
require "TimedActions/ISBaseTimedAction"

TPBrineBarrel = ISBaseTimedAction:derive("TPBrineBarrel")

local BrineBarrel = require "TraditionalPreservationCore/BrineBarrel"
local Action = require "TraditionalPreservationCore/Action"
local Uses = require "TraditionalPreservationCore/Uses"
local FluidAgeing = require "TraditionalPreservationCore/FluidAgeing"
local Brine = require "TraditionalPreservationCore/Brine"
local DURATIONS = { pack = 120, unpack = 150, compress = 250, take = 40, empty = 150, pourout = 80, starter = 60, draw = 60, drain = 120,
    pour = 120, putback = 40, unseal = 100, mix = 120, cover = 40, uncover = 40, salt = 150 }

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

-- Why this piece can't be packed, or nil: another kind's barrel, else its kind's word.
local function packRefusal(barrel, item)
    local kind = BrineBarrel.kindFor(item)
    if not kind then return "NotForBarrel" end
    return BrineBarrel.kindRefusal(barrel, kind) or kind.packRefusal(barrel, item)
end
TPBrineBarrel.packRefusal = packRefusal

-- Litres of clean water and of Brine in an item holding only those, or nil.
-- Litres of clean water and of Brine in an item holding only those, or nil; with kind, the kind's own old brine counts
-- too (reuse), as the water and Brine its strength makes it, its litres the third value.
function TPBrineBarrel.mixIn(item, kind)
    local container = item and item.getFluidContainer and item:getFluidContainer()
    local water, brine = Brine.waterAndBrine(container)
    if water then return water, brine, 0 end
    local litres, strength = BrineBarrel.reusedIn(item, kind)
    if litres > 0 then return litres * (1 - strength / 10), litres * strength / 10, litres end
    return nil
end

-- Room in item for a barrel's brine as it drains: its kind's fluid, or Brine and water for brine that drains plain
-- (an empty container or one of Brine and water only).
function TPBrineBarrel.drainRoom(item, barrel)
    if not BrineBarrel.drainsPlain(barrel) then return BrineBarrel.roomFor(item, BrineBarrel.brineFluid(barrel)) end
    local container = item and item.getFluidContainer and item:getFluidContainer()
    if not container then return 0 end
    if not container:isEmpty() and not TPBrineBarrel.mixIn(item) then return 0 end
    return math.max(container:getCapacity() - container:getAmount(), 0)
end

-- The kind the action works for: the barrel's, or for a barrel no kind has claimed yet the one named (which).
local function kindOf(self, barrel)
    return BrineBarrel.batchKind(barrel) or (self.which and BrineBarrel.kindOf(self.which))
end

function TPBrineBarrel:isValid()
    if not self.station:getSquare() then return false end
    local barrel = BrineBarrel.of(self.station)
    local stage = BrineBarrel.stage(barrel)
    if self.mode == "pack" then
        return inInventory(self, self.item) and not self.item:isRotten() and packRefusal(barrel, self.item) == nil
    elseif self.mode == "unseal" then
        return BrineBarrel.unsealRefusal(barrel) == nil
    elseif self.mode == "cover" then
        return BrineBarrel.coverRefusal(barrel) == nil and self.character:getInventory():getFirstTypeRecurse(BrineBarrel.BOARD) ~= nil
    elseif self.mode == "uncover" then
        return barrel.cover == true
    elseif self.mode == "empty" then
        return stage == BrineBarrel.SPOILED
    elseif self.mode == "pourout" then
        return BrineBarrel.pourOutRefusal(barrel) == nil
    elseif self.mode == "salt" then
        return BrineBarrel.saltRefusal(barrel, Uses.count(self.character, ItemTag.SALT)) == nil
    end
    local kind = kindOf(self, barrel)
    if not kind then return false end
    local brine = kind.brine
    if self.mode == "mix" then
        local water, salt = TPBrineBarrel.mixIn(self.item, kind)
        return inInventory(self, self.item) and water ~= nil and water + salt > 0 and BrineBarrel.mixRefusal(barrel, kind) == nil
    elseif self.mode == "unpack" then
        return stage == BrineBarrel.PACKING or (BrineBarrel.topUp(barrel, kind) and kind.count(barrel) > 0)
    elseif self.mode == "compress" then
        -- The kit is looked for once, before the action starts, and again as it ends: not on every tick.
        return self.started or BrineBarrel.sealRefusal(barrel, TPBrineBarrel.compressKit(self.character)) == nil
    elseif self.mode == "take" then
        return stage == BrineBarrel.READY and kind.portionsLeft(barrel, self.which) > 0 and not BrineBarrel.shut(barrel)
    elseif self.mode == "starter" then
        return inInventory(self, self.item) and BrineBarrel.starterRefusal(barrel, kind) == nil
            and BrineBarrel.onlyFluid(self.item, brine.fluid) >= brine.starter - 1e-6
    elseif self.mode == "draw" then
        return inInventory(self, self.item) and BrineBarrel.drawRefusal(barrel) == nil
            and BrineBarrel.roomFor(self.item, brine.fluid) >= brine.starter - 1e-6
    elseif self.mode == "drain" then
        return inInventory(self, self.item) and stage == BrineBarrel.BRINE and not BrineBarrel.shut(barrel)
            and TPBrineBarrel.drainRoom(self.item, barrel) > 0
    elseif self.mode == "pour" then
        return inInventory(self, self.item) and BrineBarrel.pourable(self.item, kind) > 0 and BrineBarrel.pourRefusal(barrel, kind) == nil
    elseif self.mode == "putback" then
        return inInventory(self, self.item) and kind.isPortion(self.item) ~= nil
            and BrineBarrel.putBackRefusal(barrel, kind.isFresh(self.item)) == nil
            and (not kind.putBackRefusal or kind.putBackRefusal(barrel, self.item) == nil)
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

-- The board and stone, back when it is unsealed (user, 2026-11-27: Unseal, not the last piece, gives them back); a
-- lid alone gives the board.
local function givePress(character, stone)
    Actions.addOrDropItem(character, instanceItem(BrineBarrel.BOARD))
    if stone then Actions.addOrDropItem(character, instanceItem(BrineBarrel.STONE)) end
end

-- Poured brine back out at Unpack: into carried containers that are empty or hold only water and Brine, one after
-- another, in its share; what has no room is poured away.
local function giveMixBack(character, litres, salt)
    local share = litres > 0 and salt / litres or 0
    local items = character:getInventory():getAllEvalRecurse(function(item)
        local container = item.getFluidContainer and item:getFluidContainer()
        return container ~= nil and (container:isEmpty() or TPBrineBarrel.mixIn(item) ~= nil)
    end)
    for index = 0, items:size() - 1 do
        if litres <= 1e-6 then return end
        local container = items:get(index):getFluidContainer()
        local into = math.min(litres, container:getCapacity() - container:getAmount())
        if into > 0 then
            if share > 0 then container:addFluid(Brine.FLUID, into * share) end
            if share < 1 then container:addFluid(Brine.WATER, into * (1 - share)) end
            litres = litres - into
        end
    end
end

function TPBrineBarrel:complete()
    local barrel = barrelNow(self)
    local character = self.character
    local now = getGameTime():getWorldAgeHours()
    if self.mode == "pack" then
        if inInventory(self, self.item) and packRefusal(barrel, self.item) == nil then
            local kind = BrineBarrel.kindFor(self.item)
            BrineBarrel.claim(barrel, kind)
            kind.pack(barrel, self.item, now)
            Action.removeItem(self.item)
        end
        if TraditionalPreservationCoreBrineBarrel then TraditionalPreservationCoreBrineBarrel.refresh(self.station) end
        return true
    end
    if self.mode == "cover" or self.mode == "uncover" then
        local plank = self.character:getInventory():getFirstTypeRecurse(BrineBarrel.BOARD)
        if self.mode == "cover" and plank and BrineBarrel.cover(barrel, now) then
            Action.removeItem(plank)
        elseif self.mode == "uncover" and BrineBarrel.uncover(barrel, now) then
            Actions.addOrDropItem(character, instanceItem(BrineBarrel.BOARD))
        end
        if TraditionalPreservationCoreBrineBarrel then TraditionalPreservationCoreBrineBarrel.refresh(self.station) end
        return true
    end
    if self.mode == "salt" then
        local took = BrineBarrel.stirInSalt(barrel, Uses.count(character, ItemTag.SALT))
        if took > 0 then Uses.take(character, ItemTag.SALT, took) end
        if TraditionalPreservationCoreBrineBarrel then TraditionalPreservationCoreBrineBarrel.refresh(self.station) end
        return true
    end
    if self.mode == "pourout" then
        BrineBarrel.pourOut(barrel)
        if TraditionalPreservationCoreBrineBarrel then TraditionalPreservationCoreBrineBarrel.refresh(self.station) end
        return true
    end
    if self.mode == "unseal" then
        local off, stone = BrineBarrel.unseal(barrel)
        if off then givePress(character, stone) end
        if TraditionalPreservationCoreBrineBarrel then TraditionalPreservationCoreBrineBarrel.refresh(self.station) end
        return true
    end
    local kind = kindOf(self, barrel)
    if not kind then
        BrineBarrel.emptySpoiled(barrel)
        return true
    end
    local brine = kind.brine
    if self.mode == "mix" then
        local water, salt, old = TPBrineBarrel.mixIn(self.item, kind)
        if water then
            local tookWater, tookSalt = BrineBarrel.pourMix(barrel, kind, water, salt, old)
            local container = self.item:getFluidContainer()
            if old > 0 then
                -- The kind's own old brine: its litres out, as one fluid.
                BrineBarrel.takeFluid(self.item, brine.fluid, tookWater + tookSalt)
                FluidAgeing.clearIfEmpty(self.item)
            else
                if tookWater > 0 then container:adjustSpecificFluidAmount(Fluid.Get(Brine.WATER), water - tookWater) end
                if tookSalt > 0 then container:adjustSpecificFluidAmount(Fluid.Get(Brine.FLUID), salt - tookSalt) end
            end
        end
    elseif self.mode == "unpack" then
        for _, piece in ipairs(BrineBarrel.unpack(barrel, now)) do
            if piece.poured then
                giveMixBack(character, piece.poured, piece.salt)
            elseif piece.brine then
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
        if BrineBarrel.starterRefusal(barrel, kind) == nil and BrineBarrel.onlyFluid(self.item, brine.fluid) >= brine.starter - 1e-6
            and BrineBarrel.addStarter(barrel, kind) then
            BrineBarrel.takeFluid(self.item, brine.fluid, brine.starter)
        end
    elseif self.mode == "draw" then
        if BrineBarrel.drawRefusal(barrel) == nil and BrineBarrel.roomFor(self.item, brine.fluid) >= brine.starter - 1e-6 then
            BrineBarrel.fillWith(self.item, brine.fluid, BrineBarrel.drawStarter(barrel), nil, kind)
        end
    elseif self.mode == "drain" and BrineBarrel.drainsPlain(barrel, kind) then
        -- Not yet the kind's brine: Brine and water at its strength.
        local room = TPBrineBarrel.drainRoom(self.item, barrel)
        if room > 0 then
            local strength = BrineBarrel.strength(barrel)
            local litres = BrineBarrel.drainBrine(barrel, room)
            local container = self.item:getFluidContainer()
            if litres * strength > 0 then container:addFluid(Brine.FLUID, litres * strength / 10) end
            if strength < 10 then container:addFluid(Brine.WATER, litres * (1 - strength / 10)) end
        end
    elseif self.mode == "drain" then
        local fluid = BrineBarrel.brineFluid(barrel)
        local room = BrineBarrel.roomFor(self.item, fluid)
        if room > 0 then
            local strength = BrineBarrel.strength(barrel)
            local litres, drained, fluidAge = BrineBarrel.drainBrine(barrel, room)
            BrineBarrel.fillWith(self.item, drained or fluid, litres, fluidAge, kind)
            -- Its strength goes with it, for pouring back (reuse).
            if brine.reuse and drained == brine.fluid then brine.reuse.note(self.item, strength) end
        end
    elseif self.mode == "pour" and brine.plain then
        -- Plain brine: Brine and water out of the container in their share, the barrel's strength from both.
        local litres, strength = BrineBarrel.pourable(self.item, kind)
        if litres > 0 then
            local took = BrineBarrel.pourPlain(barrel, litres, strength, kind)
            if took > 0 then
                local container = self.item:getFluidContainer()
                local water, salt = Brine.waterAndBrine(container)
                local left = (litres - took) / litres
                container:adjustSpecificFluidAmount(Fluid.Get(Brine.WATER), water * left)
                container:adjustSpecificFluidAmount(Fluid.Get(Brine.FLUID), salt * left)
                self.item:sendSyncEntity(nil)
            end
        end
    elseif self.mode == "pour" then
        local litres = BrineBarrel.onlyFluid(self.item, brine.fluid)
        local fluidAge = FluidAgeing.sourceFluidAge(self.item, now)
        local strength = brine.reuse and brine.reuse.strength(self.item)
        local took = BrineBarrel.pourBrine(barrel, litres, fluidAge, kind)
        if took > 0 then
            BrineBarrel.takeFluid(self.item, brine.fluid, took)
            -- A kind that reads its brine's strength keeps the salt it brought; its brine is old brine now.
            if strength then barrel.brineSalt = (barrel.brineSalt or 0) + took * strength / 10 end
            if brine.reuse and brine.reuse.poured then brine.reuse.poured(barrel) end
        end
    elseif self.mode == "putback" then
        if kind.putBack(barrel, self.item, kind.getLedger()) then Action.removeItem(self.item) end
    elseif self.mode == "compress" then
        local kit = TPBrineBarrel.compressKit(character)
        if BrineBarrel.sealRefusal(barrel, kit) == nil then
            Uses.take(character, ItemTag.SALT, BrineBarrel.saltNeeded(barrel))
            if BrineBarrel.needsPress(kind) then
                Action.removeItem(kit.cloth)
                Action.removeItem(kit.board)
            end
            if BrineBarrel.needsStone(kind) then Action.removeItem(kit.stone) end
            local xp = kind.sealXp and kind.sealXp(barrel) or 0
            BrineBarrel.seal(barrel, kind.getLedger(), now)
            character:getXp():AddXP(Perks.Cooking, xp)
        end
    elseif self.mode == "take" then
        local taken = kind.take(barrel, self.which)
        if taken then Actions.addOrDropItem(character, kind.output(taken)) end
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
-- a "take" takes (the kind's word: Fruits and Vegetables' "cabbage" or "turnip"), and for "starter", "pour" and "mix"
-- the kind's id where the barrel has none yet.
function TPBrineBarrel:new(character, station, mode, item, which)
    local o = ISBaseTimedAction.new(self, character)
    o.station = station
    o.mode = mode
    o.item = item
    o.which = which
    o.maxTime = o:getDuration()
    return o
end
