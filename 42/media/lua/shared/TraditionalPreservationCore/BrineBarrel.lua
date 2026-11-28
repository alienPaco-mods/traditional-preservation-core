-- Traditional Preservation core: the Brine Barrel (Fruits and Vegetables' Kraut Barrel until Core 0.1.83; ROADMAP
-- section 9), a standing barrel of brine with something in it. One batch at a time: what goes in is packed (Pack)
-- and until it is salted and sealed everything comes back out (Unpack). Salt and Compress needs the kind's least
-- count, its salt, a cloth, a plank and a flat stone: it seals the barrel, the kind's work starts (Fermenting), then
-- what is in it waits under its brine (Ready) and is taken out a piece at a time, or goes off (Spoiled). Once the last
-- piece is out the brine stays (Brine) and ages on its own as the kind's fluid (FluidAgeing), until it is drained or
-- fresh pieces are put back under it. The plank and stone stay on from Salt and Compress until Unseal lifts them off
-- once the work is done: pressed, the barrel takes nothing new, gives nothing out and stays where it is. A starter of
-- the kind's own old brine may go in while packing; Draw Starter takes one off a ready barrel. The batch sits in the
-- barrel's movableData, so it goes with a barrel picked up.
--
-- What a barrel holds is registered by the mods: BrineBarrel.kind{...}, the pieces, their clock and what comes out
-- (Fruits and Vegetables' kraut). Core keeps the record and its stages, the press and the seal's kit, the starter and
-- the brine (draw, drain, pour, the room it leaves to put back), and the brine's ageing once it holds only that. A
-- second kind (Dairy's brined cheese) will record its id in the batch (barrel.kind); with one kind every barrel is
-- that kind's. Its menu and window are BrineBarrelUI's, the hand jobs TPBrineBarrel's, the tracking and looks
-- BrineBarrelWorld's.
local Station = require "TraditionalPreservationCore/Station"
local FluidAgeing = require "TraditionalPreservationCore/FluidAgeing"
local Weather = require "TraditionalPreservationCore/Weather"
local Tiles = require "TraditionalPreservationCore/Tiles"

local BrineBarrel = {}

BrineBarrel.KEY = "tpBrineBarrel"   -- the barrel's record in its movableData
BrineBarrel.BOARD = "Base.Plank"    -- the press: back with the stone once the barrel is unsealed
BrineBarrel.STONE = "Base.FlatStone"
BrineBarrel.CLOTHS = { ["Base.RippedSheets"] = true, ["Base.BurlapPiece"] = true, ["Base.CheeseCloth"] = true }
BrineBarrel.EMPTY, BrineBarrel.PACKING, BrineBarrel.FERMENTING = "Empty", "Packing", "Fermenting"
BrineBarrel.READY, BrineBarrel.SPOILED, BrineBarrel.BRINE = "Ready", "Spoiled", "Brine"
BrineBarrel.SPRITES = Tiles.BARREL_SPRITES or {}
BrineBarrel.WEIGHTED = Tiles.BARREL_WEIGHTED

-- The kinds, in the order registered, and by id.
local KINDS, KIND_BY_ID = {}, {}

-- Registers a kind of batch. kind: { id, getLedger() (its weather ledger), capacity (pieces the brine covers at
-- most), least (pieces it seals with at least), perSalt (pieces a use of salt), brine = { fluid, rotten (its mouldy fluid),
-- ageing (its FluidAgeing kind), perPiece (litres a piece makes and a piece put back needs), max (litres), starter
-- (litres) }, takes(item) (true for what it packs), packRefusal(barrel, item) (a word, or nil), pack(barrel, item, now),
-- count(barrel) (pieces for the salt and the least count), packed(barrel) (everything packed, Unpack's count),
-- unpacked(barrel, now) ({ fullType, age } for each piece packed), sealXp(barrel) (Cooking, paid at the seal), seal(barrel,
-- ledger, now) (its fields for the work: its portions, its brine), update(barrel, ledger, place) (while fermenting or
-- ready), status(barrel, ledger, place) (the window's), portionsLeft(barrel, which), take(barrel, which) (a taken
-- record, or nil), output(taken) (its item), isPortion(item) (what it is, or nil), isFresh(item), putBack(barrel,
-- item, ledger) (true if it went back), sealedBrine(barrel) (the litres a barrel sealed before it kept brine had),
-- look(barrel, face) (a sprite over an open barrel, or nil) }.
-- Left for the cheese soak (not built): a kind whose brine is poured in rather than made, taking Brine and clean water
-- in any share, its strength on Salt's bands, tainted brine refused.
function BrineBarrel.kind(kind)
    assert(type(kind) == "table" and kind.id, "BrineBarrel.kind: needs an id")
    assert(not KIND_BY_ID[kind.id], "BrineBarrel.kind: kind " .. tostring(kind.id) .. " is already registered")
    for _, field in ipairs({ "getLedger", "capacity", "least", "perSalt", "brine", "takes", "packRefusal", "pack", "count", "packed",
        "unpacked", "seal", "update", "status", "portionsLeft", "take", "output", "isPortion", "isFresh", "putBack" }) do
        assert(kind[field], "BrineBarrel.kind " .. kind.id .. ": needs " .. field)
    end
    table.insert(KINDS, kind)
    KIND_BY_ID[kind.id] = kind
    return kind
end

function BrineBarrel.kinds()
    return KINDS
end

function BrineBarrel.kindOf(id)
    return KIND_BY_ID[id]
end

-- The kind a barrel's batch is: its own, or the first registered (nil with none).
function BrineBarrel.batchKind(barrel)
    return (barrel and KIND_BY_ID[barrel.kind]) or KINDS[1]
end

-- The kind that packs an item, or nil.
function BrineBarrel.kindFor(item)
    for _, kind in ipairs(KINDS) do
        if kind.takes(item) then return kind end
    end
end

-- The kind a piece taken out of a barrel goes back into, or nil.
function BrineBarrel.kindForPortion(item)
    for _, kind in ipairs(KINDS) do
        if kind.isPortion(item) then return kind end
    end
end

-- Empty, Packing, Fermenting, Ready, Spoiled or Brine.
function BrineBarrel.stage(barrel)
    return barrel.stage or BrineBarrel.EMPTY
end

-- Uses of salt the seal takes: one a kind's perSalt pieces.
function BrineBarrel.saltFor(kind, pieces)
    return math.ceil(pieces / kind.perSalt)
end

function BrineBarrel.saltNeeded(barrel)
    local kind = BrineBarrel.batchKind(barrel)
    return BrineBarrel.saltFor(kind, kind.count(barrel))
end

-- Empties the barrel's record, keeping where it stands (the World's place and square) and whether its plank and stone
-- are on it.
function BrineBarrel.clear(barrel)
    local place, at, press = barrel.place, barrel.at, BrineBarrel.pressed(barrel)
    for key in pairs(barrel) do barrel[key] = nil end
    -- false kept as false: no record reads as a barrel sealed before Unseal, pressed once it holds anything again.
    barrel.place, barrel.at, barrel.press = place, at, press
end

-- Everything packed comes back out at its age now: { { fullType, age } ... }, and a starter as { brine = litres }, the
-- barrel empty again. Only before it is salted and compressed.
function BrineBarrel.unpack(barrel, now)
    if BrineBarrel.stage(barrel) ~= BrineBarrel.PACKING and not barrel.starter then return {} end
    local kind = BrineBarrel.batchKind(barrel)
    local back = kind.unpacked(barrel, now)
    if barrel.starter then table.insert(back, { brine = kind.brine.starter }) end
    BrineBarrel.clear(barrel)
    return back
end

-- Why it can't be salted and compressed ("Sealed", "TooFew", "NoSalt", "NoCloth", "NoBoard", "NoStone"), or nil. have:
-- what the player has in reach { salt = uses, cloth, board, stone = true/false }.
function BrineBarrel.sealRefusal(barrel, have)
    local stage = BrineBarrel.stage(barrel)
    if stage ~= BrineBarrel.PACKING and stage ~= BrineBarrel.EMPTY then return "Sealed" end
    local kind = BrineBarrel.batchKind(barrel)
    local pieces = kind.count(barrel)
    if pieces < kind.least then return "TooFew" end
    if (have.salt or 0) < BrineBarrel.saltFor(kind, pieces) then return "NoSalt" end
    if not have.cloth then return "NoCloth" end
    if not have.board then return "NoBoard" end
    if not have.stone then return "NoStone" end
end

-- Seals a packed barrel and starts its work: the kind's fields first (it reads the starter), then the press on, a
-- starter used, and it ferments.
function BrineBarrel.seal(barrel, ledger, now)
    BrineBarrel.batchKind(barrel).seal(barrel, ledger, now)
    barrel.stage = BrineBarrel.FERMENTING
    barrel.press = true
    barrel.starterUsed, barrel.starter = barrel.starter, nil
end

-- Brings a barrel up to now at place: the kind's work while it ferments and its keeping once ready (by the kind's
-- clock), then the brine on its own once only that is left.
function BrineBarrel.update(barrel, ledger, place)
    local stage = BrineBarrel.stage(barrel)
    BrineBarrel.brineOf(barrel, true)
    local kind = BrineBarrel.batchKind(barrel)
    if not kind then return end
    if stage == BrineBarrel.FERMENTING or stage == BrineBarrel.READY then
        kind.update(barrel, ledger, place)
    elseif stage == BrineBarrel.BRINE then
        local fluidAge = barrel[FluidAgeing.KEY]
        local ageing = kind.brine.ageing
        if fluidAge and FluidAgeing.stage(fluidAge, ageing) ~= "Spoiled" then
            FluidAgeing.advance(fluidAge, ageing, ledger, getGameTime():getWorldAgeHours(), place)
            if FluidAgeing.stage(fluidAge, ageing) == "Spoiled" then barrel.brineSpoiled = true end
        end
    end
end

-- Empties a spoiled barrel (its plank and stone stay on it until it is unsealed). Returns true if it was spoiled.
function BrineBarrel.emptySpoiled(barrel)
    if BrineBarrel.stage(barrel) ~= BrineBarrel.SPOILED then return false end
    BrineBarrel.clear(barrel)
    return true
end

-- The press (user, 2026-11-27): Salt and Compress lays the plank and stone on; they stay until Unseal lifts them off,
-- once the batch is ready (lifting them mid-ferment lets what is in it float out of its brine). Nothing else gives them
-- back. Pressed, the barrel is shut: nothing comes out (a piece, a starter, the brine) or goes in, and it stays where
-- it is. A barrel sealed before this has them on.
function BrineBarrel.pressed(barrel)
    if barrel.press ~= nil then return barrel.press end
    local stage = BrineBarrel.stage(barrel)
    return stage == BrineBarrel.FERMENTING or stage == BrineBarrel.READY or stage == BrineBarrel.SPOILED
end

-- Why it can't be unsealed ("NotPressed", "Fermenting"), or nil.
function BrineBarrel.unsealRefusal(barrel)
    if not BrineBarrel.pressed(barrel) then return "NotPressed" end
    if BrineBarrel.stage(barrel) == BrineBarrel.FERMENTING then return "Fermenting" end
end

-- Lifts the plank and stone off. Returns true if they came off.
function BrineBarrel.unseal(barrel)
    if BrineBarrel.unsealRefusal(barrel) then return false end
    barrel.press = false
    return true
end

-- Brine

-- Litres of brine in the barrel. A barrel sealed before it kept brine has its batch's (the kind's sealedBrine); save
-- writes that down.
function BrineBarrel.brineOf(barrel, save)
    if barrel.brine then return barrel.brine end
    local stage = BrineBarrel.stage(barrel)
    if stage ~= BrineBarrel.FERMENTING and stage ~= BrineBarrel.READY then return 0 end
    local kind = BrineBarrel.batchKind(barrel)
    local brine = kind and kind.sealedBrine and kind.sealedBrine(barrel) or 0
    if save then barrel.brine = brine end
    return brine
end

-- The barrel holding only brine (stage Brine): litres of it, aging from now as the kind's fluid (fluidAge, or a fresh
-- one).
function BrineBarrel.holdBrine(barrel, litres, fluidAge)
    local kind = BrineBarrel.batchKind(barrel)
    local ageing = kind.brine.ageing
    barrel.stage, barrel.brine = BrineBarrel.BRINE, litres
    barrel[FluidAgeing.KEY] = fluidAge and FluidAgeing.copy(fluidAge)
        or FluidAgeing.newFluidAge(ageing, kind.getLedger(), getGameTime():getWorldAgeHours(), barrel.place or Weather.DEFAULT_PLACE)
    barrel.brineSpoiled = FluidAgeing.stage(barrel[FluidAgeing.KEY], ageing) == "Spoiled" or nil
end

-- Why a starter can't go in ("Sealed", "Pressed", "HasStarter"), or nil: only while it is empty or packing.
function BrineBarrel.starterRefusal(barrel)
    local stage = BrineBarrel.stage(barrel)
    if stage ~= BrineBarrel.EMPTY and stage ~= BrineBarrel.PACKING then return "Sealed" end
    if BrineBarrel.pressed(barrel) then return "Pressed" end
    if barrel.starter then return "HasStarter" end
end

-- A starter of the kind's starter litres of its brine goes in.
function BrineBarrel.addStarter(barrel)
    if BrineBarrel.starterRefusal(barrel) then return false end
    barrel.stage = BrineBarrel.PACKING
    barrel.starter = true
    return true
end

-- Why a starter can't be drawn ("NotReady", "Pressed", "Drawn", "NoBrine"), or nil: a ready barrel with pieces in it,
-- once.
function BrineBarrel.drawRefusal(barrel)
    if BrineBarrel.stage(barrel) ~= BrineBarrel.READY then return "NotReady" end
    if BrineBarrel.pressed(barrel) then return "Pressed" end
    if barrel.starterDrawn then return "Drawn" end
    if BrineBarrel.brineOf(barrel) < BrineBarrel.batchKind(barrel).brine.starter then return "NoBrine" end
end

-- Draws a starter's litres of brine off a ready barrel. Returns the litres, or 0.
function BrineBarrel.drawStarter(barrel)
    if BrineBarrel.drawRefusal(barrel) then return 0 end
    local starter = BrineBarrel.batchKind(barrel).brine.starter
    barrel.brine = BrineBarrel.brineOf(barrel) - starter
    barrel.starterDrawn = true
    return starter
end

-- The fluid a barrel's brine drains as: the kind's, or its mouldy one.
function BrineBarrel.brineFluid(barrel)
    local brine = BrineBarrel.batchKind(barrel).brine
    return barrel.brineSpoiled and brine.rotten or brine.fluid
end

-- Drains up to litres (all when nil) of a barrel holding only brine: returns the litres, their fluid (good or
-- mouldy) and their fluidAge. Emptied, the barrel is empty again.
function BrineBarrel.drainBrine(barrel, litres)
    if BrineBarrel.stage(barrel) ~= BrineBarrel.BRINE or BrineBarrel.pressed(barrel) then return 0 end
    local took = math.min(litres or barrel.brine, barrel.brine)
    local fluid = BrineBarrel.brineFluid(barrel)
    local fluidAge = barrel[FluidAgeing.KEY] and FluidAgeing.copy(barrel[FluidAgeing.KEY])
    barrel.brine = barrel.brine - took
    if barrel.brine <= 1e-6 then BrineBarrel.clear(barrel) end
    return took, fluid, fluidAge
end

-- Why brine can't be poured in ("Sealed", "Mouldy", "Full"), or nil: an empty barrel or one of brine.
function BrineBarrel.pourRefusal(barrel)
    local stage = BrineBarrel.stage(barrel)
    if stage ~= BrineBarrel.EMPTY and stage ~= BrineBarrel.BRINE then return "Sealed" end
    if barrel.brineSpoiled then return "Mouldy" end
    if BrineBarrel.brineOf(barrel) >= BrineBarrel.batchKind(barrel).brine.max - 1e-6 then return "Full" end
end

-- Pours up to litres of the kind's good brine of fluidAge in. Returns the litres taken.
function BrineBarrel.pourBrine(barrel, litres, fluidAge)
    if BrineBarrel.pourRefusal(barrel) then return 0 end
    local had = BrineBarrel.brineOf(barrel)
    local took = math.min(litres, BrineBarrel.batchKind(barrel).brine.max - had)
    if BrineBarrel.stage(barrel) == BrineBarrel.EMPTY then
        BrineBarrel.holdBrine(barrel, took, fluidAge)
    else
        barrel.brine = had + took
        if fluidAge then FluidAgeing.receive(barrel, fluidAge, true, barrel.place) end
    end
    return took
end

-- Pieces that can be put back: what the brine covers (perPiece each), the kind's capacity at most, less what is in
-- (0 where none go).
function BrineBarrel.putBackRoom(barrel)
    local stage = BrineBarrel.stage(barrel)
    if (stage ~= BrineBarrel.BRINE and stage ~= BrineBarrel.READY) or barrel.brineSpoiled then return 0 end
    local kind = BrineBarrel.batchKind(barrel)
    local covered = math.min(math.floor(BrineBarrel.brineOf(barrel) / kind.brine.perPiece + 1e-6), kind.capacity)
    return math.max(covered - kind.portionsLeft(barrel), 0)
end

-- Why a piece can't be put back ("NoBrine", "Pressed", "Mouldy", "Covered", "Stale"), or nil. fresh: it hasn't gone
-- stale.
function BrineBarrel.putBackRefusal(barrel, fresh)
    local stage = BrineBarrel.stage(barrel)
    if stage ~= BrineBarrel.BRINE and stage ~= BrineBarrel.READY then return "NoBrine" end
    if BrineBarrel.pressed(barrel) then return "Pressed" end
    if barrel.brineSpoiled then return "Mouldy" end
    if BrineBarrel.putBackRoom(barrel) <= 0 then return "Covered" end
    if not fresh then return "Stale" end
end

-- Engine side

-- Whether an object is a Brine Barrel (either facing).
local BARREL_SPRITES = {}
for index, name in ipairs(BrineBarrel.SPRITES) do BARREL_SPRITES[name] = index - 1 end

function BrineBarrel.isBarrel(isoObject)
    local sprite = isoObject and isoObject.getSprite and isoObject:getSprite()
    local name = sprite and sprite:getName()
    return name ~= nil and BARREL_SPRITES[name] ~= nil
end

-- Its facing (0 S, 1 E), or nil.
function BrineBarrel.faceOf(isoObject)
    local sprite = isoObject and isoObject:getSprite()
    return sprite and BARREL_SPRITES[sprite:getName()]
end

function BrineBarrel.of(station)
    local modData = Station.movableData(station)
    modData[BrineBarrel.KEY] = modData[BrineBarrel.KEY] or {}
    return modData[BrineBarrel.KEY]
end

-- Litres of fluid in a container holding only that fluid (0 for anything else, or none).
function BrineBarrel.onlyFluid(item, fluid)
    local container = item and item.getFluidContainer and item:getFluidContainer()
    if not container or container:isEmpty() then return 0 end
    local name, litres = require("TraditionalPreservationCore/ItemFluid").oneFluid(container)
    return name == fluid and litres or 0
end

-- Room for fluid in a container: empty, or holding only that fluid (0 otherwise).
function BrineBarrel.roomFor(item, fluid)
    local container = item and item.getFluidContainer and item:getFluidContainer()
    if not container then return 0 end
    if not container:isEmpty() and BrineBarrel.onlyFluid(item, fluid) <= 0 then return 0 end
    return math.max(container:getCapacity() - container:getAmount(), 0)
end

-- Pours litres of fluid of fluidAge (a fresh one of the kind's brine when nil) into a container, its age going with
-- it (FluidAgeing: the age is the fluid's, and travels on with it when it is poured on).
function BrineBarrel.fillWith(item, fluid, litres, fluidAge, kind)
    if litres <= 0 then return end
    local container = item:getFluidContainer()
    local hadSome = not container:isEmpty()
    container:addFluid(fluid, litres)
    local now = getGameTime():getWorldAgeHours()
    local place = FluidAgeing.placeOfItem(item)
    kind = kind or KINDS[1]
    fluidAge = fluidAge or FluidAgeing.newFluidAge(kind.brine.ageing, kind.getLedger(), now, place or Weather.DEFAULT_PLACE)
    FluidAgeing.receive(item:getModData(), fluidAge, hadSome, place)
end

-- Takes litres out of a container of one fluid.
function BrineBarrel.takeFluid(item, fluid, litres)
    local container = item:getFluidContainer()
    container:adjustSpecificFluidAmount(Fluid.Get(fluid), math.max(container:getAmount() - litres, 0))
end

return BrineBarrel
