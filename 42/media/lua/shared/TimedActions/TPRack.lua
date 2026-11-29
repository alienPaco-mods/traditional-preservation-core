-- Traditional Preservation core: the hand jobs at a Drying Frame, a Hanging Beam, a Gantry or in the Smokehouse (any of
-- its tiles: the record is on one, Rack.of; Fish & Meat's TPFMRack until 0.1.85). "hang" hangs one carried piece (if
-- the rack still takes it when the hands are done), "take" takes one piece off by its id: what it has become if done,
-- as it was hung if not (its kind's output). One piece an action, so a queue of them shows its progress and stops
-- where the player stops it.
require "TimedActions/ISBaseTimedAction"

TPRack = ISBaseTimedAction:derive("TPRack")

local Rack = require "TraditionalPreservationCore/Rack"
local Action = require "TraditionalPreservationCore/Action"
local Smokehouse = require "TraditionalPreservationCore/Smokehouse"
local DURATIONS = { hang = 40, take = 30 }

local function carried(self)
    return self.item ~= nil and self.character:getInventory():containsRecursive(self.item)
end

-- Why the rack won't take this piece now, or nil.
function TPRack.hangRefusal(station, rack, place, item)
    return Rack.refusal(rack, Rack.hangerOf(station), place, item)
end

local function holds(rack, id)
    for _, piece in ipairs(rack.pieces or {}) do
        if piece.id == id then return true end
    end
    return false
end

function TPRack:isValid()
    if not self.station:getSquare() then return false end
    local rack = Rack.of(self.station)
    if self.mode == "hang" then
        return carried(self) and TPRack.hangRefusal(self.station, rack, Rack.place(self.station), self.item) == nil
    end
    return holds(rack, self.id)
end

function TPRack:waitToStart()
    self.character:faceThisObject(self.station)
    return self.character:shouldBeTurning()
end

-- Vanilla's take-down-curtain reach (ISRemoveSheetAction), hands empty: up to the rack, hanging or taking down.
function TPRack:start()
    self:setActionAnim("RemoveCurtain")
    self:setOverrideHandModels(nil, nil)
end

function TPRack:complete()
    local rack, place = Rack.now(self.station)
    local now = getGameTime():getWorldAgeHours()
    if self.mode == "hang" then
        if carried(self) and TPRack.hangRefusal(self.station, rack, place, self.item) == nil then
            Rack.hang(rack, self.item, place, now)
            Action.removeItem(self.item)
        end
    else
        local piece = Rack.take(rack, self.id)
        if piece then Actions.addOrDropItem(self.character, Rack.output(piece, now)) end
    end
    if Smokehouse.isChamber(self.station) then
        Smokehouse.redraw(self.station)
    elseif TraditionalPreservationCoreRack then
        TraditionalPreservationCoreRack.refresh(self.station)
    end
    return true
end

function TPRack:perform()
    ISBaseTimedAction.perform(self)
end

function TPRack:getDuration()
    return Action.duration(self.character, DURATIONS[self.mode])
end

-- "hang": item is the carried piece; "take": id is the piece's id on this rack.
function TPRack:new(character, station, mode, item, id)
    local o = ISBaseTimedAction.new(self, character)
    o.station = station
    o.mode = mode
    o.item = item
    o.id = id
    o.maxTime = o:getDuration()
    return o
end
