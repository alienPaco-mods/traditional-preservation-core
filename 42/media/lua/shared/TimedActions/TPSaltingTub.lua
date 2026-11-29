-- Traditional Preservation core: the hand jobs at a Salting Tub (SaltingTub.lua; Fish & Meat's TPFMSaltingTub until
-- 0.1.82). "put" lays one piece in, "unpack" takes everything back out before it is salted, "start" salts the batch
-- and lays the board and stone on it for one of its kind's start rows (method: a row's id), "take" takes one cured
-- piece out, and "unseal" lifts the board and stone off and gives them back.
require "TimedActions/ISBaseTimedAction"

TPSaltingTub = ISBaseTimedAction:derive("TPSaltingTub")

local SaltingTub = require "TraditionalPreservationCore/SaltingTub"
local Action = require "TraditionalPreservationCore/Action"
local Uses = require "TraditionalPreservationCore/Uses"
local DURATIONS = { put = 50, unpack = 150, start = 250, take = 40, unseal = 100 }

-- Brought up to the minute first, so a tub that has just finished is seen as it is now.
local function tubNow(self)
    if TraditionalPreservationCoreSaltingTub then return TraditionalPreservationCoreSaltingTub.updateTub(self.station) end
    return SaltingTub.of(self.station)
end

local function inInventory(self, item)
    return item ~= nil and self.character:getInventory():containsRecursive(item)
end

-- What the character has on them for a start, as SaltingTub.startRefusal reads it: the salt's uses, the board and the
-- stone.
function TPSaltingTub.startKit(character)
    local inventory = character:getInventory()
    return { salt = Uses.count(character, ItemTag.SALT), board = inventory:getFirstTypeRecurse(SaltingTub.BOARD),
        stone = inventory:getFirstTypeRecurse(SaltingTub.STONE) }
end

-- Why this piece can't go in this tub, or nil.
TPSaltingTub.putRefusal = SaltingTub.putRefusal

function TPSaltingTub:isValid()
    if not self.station:getSquare() then return false end
    local tub = SaltingTub.of(self.station)
    local stage = SaltingTub.stage(tub)
    if self.mode == "put" then
        return inInventory(self, self.item) and SaltingTub.putRefusal(tub, self.item) == nil
    elseif self.mode == "unpack" then
        return stage == SaltingTub.PACKING
    elseif self.mode == "start" then
        -- The kit is looked for once, before the action starts, and again as it ends: not on every tick.
        return self.started or SaltingTub.startRefusal(tub, self.method, TPSaltingTub.startKit(self.character)) == nil
    elseif self.mode == "unseal" then
        return SaltingTub.unsealRefusal(tub) == nil
    end
    return stage == SaltingTub.DONE and not SaltingTub.pressed(tub)
end

function TPSaltingTub:waitToStart()
    self.character:faceThisObject(self.station)
    return self.character:shouldBeTurning()
end

function TPSaltingTub:start()
    self.started = true
    self:setActionAnim("Loot")
end

local function give(character, fullType)
    Actions.addOrDropItem(character, instanceItem(fullType))
end

function TPSaltingTub:complete()
    local tub = tubNow(self)
    local character = self.character
    local now = getGameTime():getWorldAgeHours()
    if self.mode == "put" then
        if inInventory(self, self.item) and SaltingTub.putRefusal(tub, self.item) == nil then
            SaltingTub.put(tub, SaltingTub.piece(self.item, now, tub.kind))
            Action.removeItem(self.item)
        end
    elseif self.mode == "unpack" then
        for _, piece in ipairs(SaltingTub.unpack(tub, now)) do
            Actions.addOrDropItem(character, SaltingTub.unpacked(piece))
        end
    elseif self.mode == "start" then
        local kit = TPSaltingTub.startKit(character)
        if SaltingTub.startRefusal(tub, self.method, kit) == nil then
            Uses.take(character, ItemTag.SALT, SaltingTub.salt(tub))
            Action.removeItem(kit.board)
            Action.removeItem(kit.stone)
            Action.addXp(character, { "Cooking", SaltingTub.SALT_XP * SaltingTub.count(tub) })
            SaltingTub.start(tub, self.method)
        end
    elseif self.mode == "unseal" then
        if SaltingTub.unseal(tub) then
            give(character, SaltingTub.BOARD)
            give(character, SaltingTub.STONE)
        end
    else
        local taken = SaltingTub.take(tub)
        if taken then Actions.addOrDropItem(character, SaltingTub.output(taken, now)) end
    end
    if TraditionalPreservationCoreSaltingTub then TraditionalPreservationCoreSaltingTub.refresh(self.station) end
    return true
end

function TPSaltingTub:perform()
    ISBaseTimedAction.perform(self)
end

function TPSaltingTub:getDuration()
    return Action.duration(self.character, DURATIONS[self.mode])
end

-- item is the piece for "put"; method the start row's id for "start".
function TPSaltingTub:new(character, station, mode, item, method)
    local o = ISBaseTimedAction.new(self, character)
    o.station = station
    o.mode = mode
    o.item = item
    o.method = method
    o.maxTime = o:getDuration()
    return o
end
