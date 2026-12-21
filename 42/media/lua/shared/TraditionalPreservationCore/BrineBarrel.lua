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
-- (Fruits and Vegetables' kraut, Dairy's brined cheese). Core keeps the record and its stages, the press and the seal's
-- kit, the starter and the brine (draw, drain, pour, the room it leaves to put back), and the brine's ageing once it
-- holds only that. A batch records its kind's id (barrel.kind) from the first thing that goes in (a piece, a starter,
-- brine), so one barrel holds one kind; an empty barrel is no kind's while two are registered, and every barrel is the
-- kind's with one. A kind may have no starter, a seal of cloth and lid board only (press "lid": no stone on a soft
-- cheese), and brine poured in while packing (brine.poured: Brine and clean water in any share, its strength noted)
-- instead of made at the seal. A put-in kind (putIn: Dairy's limed eggs) has no packing or seal at all: its liquid is
-- poured into the empty barrel, its pieces go straight under it (Put Back's path, the kind's own words) and keep from
-- then, and more liquid tops a ready barrel up. A kind with cover (the limed eggs) takes a plank laid on its open barrel
-- at any time (Cover, Uncover): covered it is shut as with its press on, and its liquid meets no air; a kind whose
-- liquid goes flat in the air (brine.airHours) counts the hours it stands uncovered. A kind of plain brine
-- (brine.plain: Dairy's salted eggs) holds Core's Brine at a strength (barrel.brineSalt, as a poured kind's): it never
-- ages, Brine and water of at least brine.least in 10 pour in, it drains as Brine and water at its strength, and salt
-- carried is stirred into it (Stir In Salt) up to saturated. Its menu and window are BrineBarrelUI's, the hand jobs TPBrineBarrel's, the tracking
-- and looks BrineBarrelWorld's.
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
-- look(barrel, face) (a sprite over an open barrel, or nil) }. Optional: brine.starter nil (no starter), brine.poured
-- (brine poured in while packing, Brine and clean water: barrel.brine its litres, barrel.brineSalt its litres of Brine;
-- the seal needs perPiece a piece), brine.reuse (with poured: the kind's own good brine goes back in too, as old
-- brine: { strength(item) (its Brine in 10), note(item, strength) (on a container drained from a barrel), plain(barrel)
-- (optional: true while its brine drains as Brine and water), poured(barrel) (optional: its brine poured in) }; barrel.oldBrine
-- its litres), press "lid" (the seal takes the cloth and board, no stone), legacy (a record from before kinds were
-- recorded is this kind's), press "none" (the seal takes the salt only: no cloth, board or stone, nothing on the
-- barrel), ripensReady (the seal leaves it Ready: the kind ripens each piece on its own clock), packReady (a top-up: a ready barrel with its lid off takes more pieces, brine over them
-- and Salt and Seal again, staying ready; the kind keeps their clocks: occupied(barrel) (every piece in it, ripe or
-- not, packed ones too; portionsLeft is what can be taken), clearPacked(barrel) (Unpack of a top-up)), putIn (no packing
-- or seal: the packing fields may be left out; its own liquid is poured in as Pour In Brine, a ready barrel too), cover
-- (a plank laid on and off at any time), brine.airHours (its liquid goes flat after these hours uncovered), brine.plain
-- (its liquid is Core's Brine at the barrel's strength, never ageing: brine.ageing and brine.rotten left out;
-- brine.least the weakest, Brine in 10, that pours in), putBackRefusal(barrel, item) (a word: why this piece can't go
-- in now, or nil).
local PACKING_FIELDS = { "least", "perSalt", "takes", "packRefusal", "pack", "count", "packed", "unpacked", "seal" }
local function nothing() return 0 end
local PUT_IN_DEFAULTS = { least = 1, perSalt = 1, takes = function() return false end, packRefusal = function() return "Sealed" end,
    pack = function() end, count = nothing, packed = nothing, unpacked = function() return {} end, seal = function() end }

function BrineBarrel.kind(kind)
    assert(type(kind) == "table" and kind.id, "BrineBarrel.kind: needs an id")
    assert(not KIND_BY_ID[kind.id], "BrineBarrel.kind: kind " .. tostring(kind.id) .. " is already registered")
    if kind.putIn then
        for _, field in ipairs(PACKING_FIELDS) do
            if kind[field] == nil then kind[field] = PUT_IN_DEFAULTS[field] end
        end
    end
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

-- The kind a barrel's batch is: its own; an empty barrel's is the one kind when only one is registered, else none; a
-- record from before kinds were recorded is the legacy kind's (else the first registered).
function BrineBarrel.batchKind(barrel)
    if barrel and barrel.kind and KIND_BY_ID[barrel.kind] then return KIND_BY_ID[barrel.kind] end
    if #KINDS <= 1 then return KINDS[1] end
    if not barrel or BrineBarrel.stage(barrel) == BrineBarrel.EMPTY then return nil end
    -- Cleared and filled again by its kind (the last piece out, its brine kept): the kind it was.
    if barrel.wasKind and KIND_BY_ID[barrel.wasKind] then return KIND_BY_ID[barrel.wasKind] end
    for _, kind in ipairs(KINDS) do
        if kind.legacy then return kind end
    end
    return KINDS[1]
end

-- Pieces in the barrel taking brine: the kind's occupied (ripe or not, packed ones too), else what can be taken.
function BrineBarrel.occupied(barrel, kind)
    kind = kind or BrineBarrel.batchKind(barrel)
    if not kind then return 0 end
    return kind.occupied and kind.occupied(barrel) or kind.portionsLeft(barrel)
end

-- True when a ready barrel of a top-up kind (packReady) can take more: ready and its lid off.
function BrineBarrel.topUp(barrel, kind)
    kind = kind or BrineBarrel.batchKind(barrel)
    return kind ~= nil and kind.packReady == true and BrineBarrel.stage(barrel) == BrineBarrel.READY and not BrineBarrel.shut(barrel)
end

-- Why kind can't go into this barrel ("OtherKind": it holds another's), or nil.
function BrineBarrel.kindRefusal(barrel, kind)
    local own = BrineBarrel.stage(barrel) ~= BrineBarrel.EMPTY and BrineBarrel.batchKind(barrel)
    if own and own ~= kind then return "OtherKind" end
    return nil
end

-- The barrel is kind's from now (its first piece, starter or brine).
function BrineBarrel.claim(barrel, kind)
    barrel.kind = kind.id
end

function BrineBarrel.hasStarter(kind)
    return kind ~= nil and kind.brine.starter ~= nil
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
    if not kind then return 0 end
    return BrineBarrel.saltFor(kind, kind.count(barrel))
end

-- Empties the barrel's record, keeping where it stands (the World's place and square), whether its plank and stone
-- (or lid alone) are on it, and the kind it was (wasKind: a kind that fills it again at once, its brine kept or a
-- piece put back, is still that kind; the next thing packed claims it anew).
function BrineBarrel.clear(barrel)
    local was = BrineBarrel.batchKind(barrel)
    local place, at, press, lid, cover = barrel.place, barrel.at, BrineBarrel.pressed(barrel), barrel.lid, barrel.cover
    for key in pairs(barrel) do barrel[key] = nil end
    barrel.cover = cover
    -- false kept as false: no record reads as a barrel sealed before Unseal, pressed once it holds anything again.
    barrel.place, barrel.at, barrel.press = place, at, press
    if press then barrel.lid = lid end
    barrel.wasKind = was and was.id or nil
end

-- Everything packed comes back out at its age now: { { fullType, age } ... }, a starter as { brine = litres }, and
-- poured brine as { poured = litres, salt = its litres of Brine }, the barrel empty again. Only before it is salted
-- and compressed.
function BrineBarrel.unpack(barrel, now)
    local kind = BrineBarrel.batchKind(barrel)
    -- A top-up: only what was packed onto the ready cheese comes back; the brine stays over it.
    if BrineBarrel.topUp(barrel, kind) then
        local back = kind.unpacked(barrel, now)
        kind.clearPacked(barrel)
        return back
    end
    if BrineBarrel.stage(barrel) ~= BrineBarrel.PACKING and not barrel.starter then return {} end
    local back = kind.unpacked(barrel, now)
    if barrel.starter then table.insert(back, { brine = kind.brine.starter }) end
    if kind.brine.poured and (barrel.brine or 0) > 0 then
        table.insert(back, { poured = barrel.brine, salt = barrel.brineSalt or 0 })
    end
    BrineBarrel.clear(barrel)
    return back
end

-- Poured brine (a kind with brine.poured)

-- The brine's strength: litres of Brine in 10, as Salt's bands read it (0 with none).
function BrineBarrel.strength(barrel)
    local litres = barrel.brine or 0
    if litres <= 0 then return 0 end
    return (barrel.brineSalt or 0) / litres * 10
end

-- Litres a packing barrel's pieces need poured over them (a top-up: every piece in it).
function BrineBarrel.brineNeeded(barrel)
    local kind = BrineBarrel.batchKind(barrel)
    if not kind or not kind.brine.poured then return 0 end
    if BrineBarrel.topUp(barrel, kind) then return BrineBarrel.occupied(barrel, kind) * kind.brine.perPiece end
    return kind.count(barrel) * kind.brine.perPiece
end

-- Why kind's brine can't be poured in now ("NotPoured", "Sealed", "OtherKind", "Full"), or nil: an empty or packing
-- barrel of a kind whose brine is poured.
function BrineBarrel.mixRefusal(barrel, kind)
    if not kind or not kind.brine.poured then return "NotPoured" end
    local stage = BrineBarrel.stage(barrel)
    if stage ~= BrineBarrel.EMPTY and stage ~= BrineBarrel.PACKING and not BrineBarrel.topUp(barrel, kind) then return "Sealed" end
    if BrineBarrel.kindRefusal(barrel, kind) then return "OtherKind" end
    if (barrel.brine or 0) >= kind.brine.max - 1e-6 then return "Full" end
    return nil
end

-- Pours water and brine litres (clean water and Brine) in, as much as there is room for, in their share; old: the
-- litres of them that are the kind's own old brine (reuse). Returns the litres of water and of Brine taken.
function BrineBarrel.pourMix(barrel, kind, water, brine, old)
    if BrineBarrel.mixRefusal(barrel, kind) then return 0, 0 end
    local total = water + brine
    if total <= 0 then return 0, 0 end
    local took = math.min(total, kind.brine.max - (barrel.brine or 0))
    local share = took / total
    BrineBarrel.claim(barrel, kind)
    if BrineBarrel.stage(barrel) ~= BrineBarrel.READY then barrel.stage = BrineBarrel.PACKING end
    barrel.brine = (barrel.brine or 0) + took
    barrel.brineSalt = (barrel.brineSalt or 0) + brine * share
    if old and old > 0 then barrel.oldBrine = (barrel.oldBrine or 0) + old * share end
    return water * share, brine * share
end

-- Whether a barrel of brine drains as plain Brine and water at its strength rather than its kind's fluid (a reuse kind
-- whose brine hasn't aged yet: reuse.plain(barrel)).
function BrineBarrel.drainsPlain(barrel, kind)
    kind = kind or BrineBarrel.batchKind(barrel)
    if kind and kind.brine.plain then return true end
    return kind ~= nil and kind.brine.reuse ~= nil and kind.brine.reuse.plain ~= nil and kind.brine.reuse.plain(barrel) == true
end

-- The kind's own good brine an item holds to pour back in (reuse): its litres and strength (Brine in 10), or 0.
function BrineBarrel.reusedIn(item, kind)
    if not kind or not kind.brine.poured or not kind.brine.reuse then return 0 end
    local litres = BrineBarrel.onlyFluid(item, kind.brine.fluid)
    if litres <= 0 then return 0 end
    return litres, kind.brine.reuse.strength(item)
end

-- Whether a kind's seal takes a stone (not with a lid alone, nor with no press: press "none").
function BrineBarrel.needsStone(kind)
    return kind == nil or (kind.press ~= "lid" and kind.press ~= "none")
end

-- Whether a kind's seal lays a cloth and a board on (not press "none": salt only, the barrel left open under its
-- brine; Dairy's cheese, user session 89: no lid needed).
function BrineBarrel.needsPress(kind)
    return kind == nil or kind.press ~= "none"
end

-- Why it can't be salted and sealed ("Sealed", "TooFew", "NoBrine", "NoSalt", "NoCloth", "NoBoard", "NoStone"), or
-- nil. have: what the player has in reach { salt = uses, cloth, board, stone = true/false }.
function BrineBarrel.sealRefusal(barrel, have)
    local stage = BrineBarrel.stage(barrel)
    local kind = BrineBarrel.batchKind(barrel)
    local topUp = BrineBarrel.topUp(barrel, kind)
    if stage ~= BrineBarrel.PACKING and stage ~= BrineBarrel.EMPTY and not topUp then return "Sealed" end
    if not kind then return "TooFew" end
    local pieces = kind.count(barrel)
    -- A top-up seals with a piece or more; a new batch with the kind's least.
    if pieces < (topUp and 1 or kind.least) then return "TooFew" end
    if kind.brine.poured and (barrel.brine or 0) < BrineBarrel.brineNeeded(barrel) - 1e-6 then return "NoBrine" end
    if (have.salt or 0) < BrineBarrel.saltFor(kind, pieces) then return "NoSalt" end
    if not BrineBarrel.needsPress(kind) then return nil end
    if not have.cloth then return "NoCloth" end
    if not have.board then return "NoBoard" end
    if not have.stone and BrineBarrel.needsStone(kind) then return "NoStone" end
end

-- Seals a packed barrel and starts its work: the kind's fields first (it reads the starter and any poured brine),
-- then the press on (a lid alone for a "lid" kind), a starter used, and it ferments.
function BrineBarrel.seal(barrel, ledger, now)
    local kind = BrineBarrel.batchKind(barrel)
    local topUp = BrineBarrel.topUp(barrel, kind)
    kind.seal(barrel, ledger, now)
    -- A top-up stays ready, and a kind that ripens piece by piece (ripensReady) is ready from the seal: the kind
    -- ripens its pieces among the ripe ones.
    barrel.stage = (topUp or kind.ripensReady) and BrineBarrel.READY or BrineBarrel.FERMENTING
    barrel.press = BrineBarrel.needsPress(kind)
    barrel.lid = (barrel.press and not BrineBarrel.needsStone(kind)) or nil
    barrel.starterUsed, barrel.starter = barrel.starter, nil
end

-- Brings a barrel up to now at place: the kind's work while it ferments and its keeping once ready (by the kind's
-- clock), then the brine on its own once only that is left.
function BrineBarrel.update(barrel, ledger, place)
    local stage = BrineBarrel.stage(barrel)
    BrineBarrel.brineOf(barrel, true)
    local kind = BrineBarrel.batchKind(barrel)
    if not kind then return end
    BrineBarrel.airUpdate(barrel, kind, getGameTime():getWorldAgeHours())
    if stage == BrineBarrel.FERMENTING or stage == BrineBarrel.READY then
        kind.update(barrel, ledger, place)
    elseif stage == BrineBarrel.BRINE then
        local fluidAge = barrel[FluidAgeing.KEY]
        local ageing = kind.brine.ageing
        if fluidAge and FluidAgeing.stage(fluidAge, ageing) ~= "Spoiled" then
            FluidAgeing.advance(fluidAge, ageing, BrineBarrel.brineLedger(kind), getGameTime():getWorldAgeHours(), place)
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

-- Why nothing goes in or comes out now: "Pressed" (the press is on), "CoverOn" (a plank covers it), or nil.
function BrineBarrel.shutBy(barrel)
    if BrineBarrel.pressed(barrel) then return "Pressed" end
    if barrel.cover then return "CoverOn" end
    return nil
end

function BrineBarrel.shut(barrel)
    return BrineBarrel.shutBy(barrel) ~= nil
end

-- The cover (user, 2026-12-14): a plank laid on an open barrel of a kind with cover, at any time, and back off.

-- Why it can't be covered ("NoCover": not its kind's, or nothing in it; "CoverOn"; "Pressed"), or nil.
function BrineBarrel.coverRefusal(barrel)
    local kind = BrineBarrel.batchKind(barrel)
    if not kind or not kind.cover or BrineBarrel.stage(barrel) == BrineBarrel.EMPTY then return "NoCover" end
    return BrineBarrel.shutBy(barrel)
end

-- Lays the plank on (true if it went on), or lifts it off (true if it came off). The air is counted up to now first.
function BrineBarrel.cover(barrel, now)
    if BrineBarrel.coverRefusal(barrel) then return false end
    BrineBarrel.airUpdate(barrel, nil, now)
    barrel.cover = true
    return true
end

function BrineBarrel.uncover(barrel, now)
    if not barrel.cover then return false end
    BrineBarrel.airUpdate(barrel, nil, now)
    barrel.cover = nil
    return true
end

-- Air (a kind's brine.airHours: Core's Limewater goes flat in the open): an uncovered barrel counts the hours its
-- liquid stands open by the clock (barrel.air, last counted at airAt), a covered one none; at airHours it is flat
-- (brineSpoiled, drained as the kind's rotten fluid; flatAt the hour it was).
function BrineBarrel.airUpdate(barrel, kind, now)
    kind = kind or BrineBarrel.batchKind(barrel)
    local hours = kind and kind.brine.airHours
    if not hours then return end
    local stage = BrineBarrel.stage(barrel)
    if (stage == BrineBarrel.READY or stage == BrineBarrel.BRINE) and not barrel.brineSpoiled and not barrel.cover then
        local before = barrel.air or 0
        barrel.air = before + math.max(now - (barrel.airAt or now), 0)
        if barrel.air >= hours then barrel.brineSpoiled, barrel.flatAt = true, (barrel.airAt or now) + hours - before end
    end
    barrel.airAt = now
end

-- Hours of open air left before the liquid is flat, or nil for a kind whose liquid never goes flat.
function BrineBarrel.airLeft(barrel, kind)
    kind = kind or BrineBarrel.batchKind(barrel)
    local hours = kind and kind.brine.airHours
    if not hours then return nil end
    return math.max(hours - (barrel.air or 0), 0)
end

-- Lifts the plank and stone (or the lid alone) off. Returns true if they came off, and whether the stone did too.
function BrineBarrel.unseal(barrel)
    if BrineBarrel.unsealRefusal(barrel) then return false end
    local stone = not barrel.lid
    barrel.press, barrel.lid = false, nil
    return true, stone
end

-- Brine

-- The ledger a kind's brine ages on: its fluid kind's own (Core's Limewater for Dairy's eggs), else the kind's.
function BrineBarrel.brineLedger(kind)
    local ageing = kind.brine.ageing
    return ageing.getLedger and ageing.getLedger() or kind.getLedger()
end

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
    local kind = BrineBarrel.batchKind(barrel) or KIND_BY_ID[barrel.wasKind]
    BrineBarrel.claim(barrel, kind)
    local ageing = kind.brine.ageing
    barrel.stage, barrel.brine = BrineBarrel.BRINE, litres
    -- Plain brine never ages.
    if not ageing then return end
    barrel[FluidAgeing.KEY] = fluidAge and FluidAgeing.copy(fluidAge)
        or FluidAgeing.newFluidAge(ageing, BrineBarrel.brineLedger(kind), getGameTime():getWorldAgeHours(), barrel.place or Weather.DEFAULT_PLACE)
    barrel.brineSpoiled = FluidAgeing.stage(barrel[FluidAgeing.KEY], ageing) == "Spoiled" or nil
end

-- Why a starter of kind's (the barrel's when nil) can't go in ("Sealed", "Pressed", "HasStarter", "OtherKind",
-- "NoStarter"), or nil: only while it is empty or packing.
function BrineBarrel.starterRefusal(barrel, kind)
    local stage = BrineBarrel.stage(barrel)
    if stage ~= BrineBarrel.EMPTY and stage ~= BrineBarrel.PACKING then return "Sealed" end
    if BrineBarrel.pressed(barrel) then return "Pressed" end
    if barrel.starter then return "HasStarter" end
    kind = kind or BrineBarrel.batchKind(barrel)
    if kind and BrineBarrel.kindRefusal(barrel, kind) then return "OtherKind" end
    if kind and not BrineBarrel.hasStarter(kind) then return "NoStarter" end
end

-- A starter of the kind's starter litres of its brine goes in (kind: the barrel's when nil).
function BrineBarrel.addStarter(barrel, kind)
    kind = kind or BrineBarrel.batchKind(barrel)
    if not kind or BrineBarrel.starterRefusal(barrel, kind) then return false end
    BrineBarrel.claim(barrel, kind)
    barrel.stage = BrineBarrel.PACKING
    barrel.starter = true
    return true
end

-- Why a starter can't be drawn ("NotReady", "Pressed", "Drawn", "NoBrine"), or nil: a ready barrel with pieces in it,
-- once.
function BrineBarrel.drawRefusal(barrel)
    if not BrineBarrel.hasStarter(BrineBarrel.batchKind(barrel)) then return "NoStarter" end
    if BrineBarrel.stage(barrel) ~= BrineBarrel.READY then return "NotReady" end
    if BrineBarrel.shut(barrel) then return BrineBarrel.shutBy(barrel) end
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
    if BrineBarrel.stage(barrel) ~= BrineBarrel.BRINE or BrineBarrel.shut(barrel) then return 0 end
    local took = math.min(litres or barrel.brine, barrel.brine)
    local fluid = BrineBarrel.brineFluid(barrel)
    local fluidAge = barrel[FluidAgeing.KEY] and FluidAgeing.copy(barrel[FluidAgeing.KEY])
    -- The air it stood in goes with it (Lime's open-vessel clock), counted on from its new vessel.
    if fluidAge and barrel.air then fluidAge.air, fluidAge.airAt, fluidAge.airItem = barrel.air, nil, nil end
    -- Brine of a strength keeps it: its salt goes out in the share drained.
    if barrel.brineSalt and barrel.brine > 0 then barrel.brineSalt = barrel.brineSalt * (barrel.brine - took) / barrel.brine end
    barrel.brine = barrel.brine - took
    if barrel.brine <= 1e-6 then BrineBarrel.clear(barrel) end
    return took, fluid, fluidAge
end

-- Pour Out (user, 2026-12-21): mouldy brine, and only that, goes out onto the floor with no container to drain it
-- into. Why a barrel's brine can't be poured out ("NotMouldy", or what shuts the barrel), or nil.
function BrineBarrel.pourOutRefusal(barrel)
    if BrineBarrel.stage(barrel) ~= BrineBarrel.BRINE or not barrel.brineSpoiled then return "NotMouldy" end
    return BrineBarrel.shutBy(barrel)
end

-- Pours a barrel's mouldy brine out; emptied, the barrel is empty again. Returns the litres, or 0.
function BrineBarrel.pourOut(barrel)
    if BrineBarrel.pourOutRefusal(barrel) then return 0 end
    return (BrineBarrel.drainBrine(barrel))
end

-- True for a ready barrel of a put-in kind with nothing laid on it: more of its liquid tops it up.
function BrineBarrel.topsUpBrine(barrel, kind)
    kind = kind or BrineBarrel.batchKind(barrel)
    return kind ~= nil and kind.putIn == true and BrineBarrel.stage(barrel) == BrineBarrel.READY and not BrineBarrel.shut(barrel)
end

-- Why kind's (the barrel's when nil) brine can't be poured in ("Sealed", "Mouldy", "Full", "OtherKind"), or nil: an
-- empty barrel or one of brine, or a put-in kind's ready one.
function BrineBarrel.pourRefusal(barrel, kind)
    local stage = BrineBarrel.stage(barrel)
    kind = kind or BrineBarrel.batchKind(barrel)
    if barrel.cover then return "CoverOn" end
    if stage ~= BrineBarrel.EMPTY and stage ~= BrineBarrel.BRINE and not BrineBarrel.topsUpBrine(barrel, kind) then return "Sealed" end
    if not kind then return "Sealed" end
    if BrineBarrel.kindRefusal(barrel, kind) then return "OtherKind" end
    if barrel.brineSpoiled then return "Mouldy" end
    if BrineBarrel.brineOf(barrel) >= kind.brine.max - 1e-6 then return "Full" end
end

-- Pours up to litres of kind's (the barrel's when nil) good brine of fluidAge in. Returns the litres taken.
function BrineBarrel.pourBrine(barrel, litres, fluidAge, kind)
    kind = kind or BrineBarrel.batchKind(barrel)
    if BrineBarrel.pourRefusal(barrel, kind) then return 0 end
    local had = BrineBarrel.brineOf(barrel)
    local took = math.min(litres, kind.brine.max - had)
    -- The air count by shares: fresh liquid freshens what stood in the air, liquid that stood in it brings its own.
    local inAir = fluidAge and fluidAge.air or 0
    if (barrel.air or inAir > 0) and had + took > 0 then barrel.air = ((barrel.air or 0) * had + inAir * took) / (had + took) end
    if BrineBarrel.stage(barrel) == BrineBarrel.EMPTY then
        BrineBarrel.claim(barrel, kind)
        BrineBarrel.holdBrine(barrel, took, fluidAge)
    elseif BrineBarrel.stage(barrel) == BrineBarrel.READY then
        -- A put-in kind's top-up: what is in it keeps on its own clock; the liquid only covers more.
        barrel.brine = had + took
    else
        barrel.brine = had + took
        if fluidAge then FluidAgeing.receive(barrel, fluidAge, true, barrel.place) end
    end
    return took
end

-- Plain brine (a kind with brine.plain)

-- The litres and strength (Brine in 10) of what an item holds to pour into kind's barrel: the kind's own fluid (its
-- strength nil), or for a plain kind Brine and clean water at least brine.least strong. 0 for anything else.
function BrineBarrel.pourable(item, kind)
    if not kind.brine.plain then return BrineBarrel.onlyFluid(item, kind.brine.fluid) end
    local container = item and item.getFluidContainer and item:getFluidContainer()
    local water, salt = require("TraditionalPreservationCore/Brine").waterAndBrine(container)
    if not water or water + salt <= 0 then return 0 end
    local strength = salt / (water + salt) * 10
    if strength < (kind.brine.least or 0) - 1e-6 then return 0, strength end
    return water + salt, strength
end

-- Pours up to litres of Brine and water at strength (Brine in 10) into kind's barrel of plain brine. Returns the
-- litres taken.
function BrineBarrel.pourPlain(barrel, litres, strength, kind)
    kind = kind or BrineBarrel.batchKind(barrel)
    local took = BrineBarrel.pourBrine(barrel, litres, nil, kind)
    if took > 0 then barrel.brineSalt = (barrel.brineSalt or 0) + took * strength / 10 end
    return took
end

-- Salt's uses that bring a barrel of plain brine to saturated (Brine's SALT_USES_PER_LITRE a litre of water turned).
function BrineBarrel.saltRoom(barrel)
    local litres = BrineBarrel.brineOf(barrel)
    local water = math.max(litres - (barrel.brineSalt or 0), 0)
    return math.max(math.ceil(water * require("TraditionalPreservationCore/Brine").SALT_USES_PER_LITRE - 1e-6), 0)
end

-- Why salt can't be stirred in ("NotPlain", "NoBrine", "Pressed", "CoverOn", "Saturated", "SaltToStir"), or nil. uses: the
-- salt's uses carried (nil: not asked).
function BrineBarrel.saltRefusal(barrel, uses)
    local kind = BrineBarrel.batchKind(barrel)
    if not kind or not kind.brine.plain then return "NotPlain" end
    local stage = BrineBarrel.stage(barrel)
    if (stage ~= BrineBarrel.READY and stage ~= BrineBarrel.BRINE) or BrineBarrel.brineOf(barrel) <= 0 then return "NoBrine" end
    local shut = BrineBarrel.shutBy(barrel)
    if shut then return shut end
    if BrineBarrel.saltRoom(barrel) <= 0 then return "Saturated" end
    if uses and uses < 1 then return "SaltToStir" end
end

-- Stirs up to uses of salt into a barrel of plain brine, no more than saturates it. Returns the uses taken.
function BrineBarrel.stirInSalt(barrel, uses)
    if BrineBarrel.saltRefusal(barrel, uses) then return 0 end
    local took = math.min(math.floor(uses + 1e-6), BrineBarrel.saltRoom(barrel))
    local perLitre = require("TraditionalPreservationCore/Brine").SALT_USES_PER_LITRE
    barrel.brineSalt = math.min((barrel.brineSalt or 0) + took / perLitre, BrineBarrel.brineOf(barrel))
    return took
end

-- Pieces that can be put back: what the brine covers (perPiece each), the kind's capacity at most, less what is in
-- (0 where none go).
-- True for a packing barrel of a poured kind that holds brine and nothing packed yet: as a barrel of brine, it takes
-- pieces taken out back (old brine poured into an empty barrel).
function BrineBarrel.brineOnlyPacking(barrel, kind)
    kind = kind or BrineBarrel.batchKind(barrel)
    return kind ~= nil and kind.brine.poured == true and BrineBarrel.stage(barrel) == BrineBarrel.PACKING
        and (barrel.brine or 0) > 0 and kind.count(barrel) == 0
end

-- Whether pieces can go back: a barrel of brine, a ready one, or a poured kind's packing barrel of brine only.
local function takesBack(barrel)
    local stage = BrineBarrel.stage(barrel)
    return stage == BrineBarrel.BRINE or stage == BrineBarrel.READY or BrineBarrel.brineOnlyPacking(barrel)
end

function BrineBarrel.putBackRoom(barrel)
    if not takesBack(barrel) or barrel.brineSpoiled then return 0 end
    local kind = BrineBarrel.batchKind(barrel)
    local covered = math.min(math.floor(BrineBarrel.brineOf(barrel) / kind.brine.perPiece + 1e-6), kind.capacity)
    return math.max(covered - BrineBarrel.occupied(barrel, kind), 0)
end

-- Why a piece can't be put back ("NoBrine", "Pressed", "Mouldy", "Covered", "Stale"), or nil. fresh: it hasn't gone
-- stale.
function BrineBarrel.putBackRefusal(barrel, fresh)
    if not takesBack(barrel) then return "NoBrine" end
    if BrineBarrel.shut(barrel) then return BrineBarrel.shutBy(barrel) end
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
    fluidAge = fluidAge or FluidAgeing.newFluidAge(kind.brine.ageing, BrineBarrel.brineLedger(kind), now, place or Weather.DEFAULT_PLACE)
    FluidAgeing.receive(item:getModData(), fluidAge, hadSome, place)
end

-- Takes litres out of a container of one fluid.
function BrineBarrel.takeFluid(item, fluid, litres)
    local container = item:getFluidContainer()
    container:adjustSpecificFluidAmount(Fluid.Get(fluid), math.max(container:getAmount() - litres, 0))
end

return BrineBarrel
