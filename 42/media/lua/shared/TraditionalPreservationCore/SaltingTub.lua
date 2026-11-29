-- Traditional Preservation core: the Salting Tub (Fish & Meat's until Core 0.1.82; ROADMAP section 9), a station any mod
-- packs in salt. One batch at a time, of one kind: the first piece in decides. Pieces go in (Put in the Tub) until a
-- start row salts the lot and lays a board and a stone on it; the cure runs by the tub's place, and the cured pieces
-- wait in the tub until taken out. Until the start everything comes back out (Unpack), aged as it would lying out.
-- The board and stone stay on until Unseal lifts them off, once it is done: a tub with them on takes nothing new and
-- stays where it is. The batch sits in the tub's movableData, so it goes with a tub picked up.
--
-- What a tub cures is registered by the mods: SaltingTub.kind{...} for a kind of batch, with its start rows
-- (methods), and SaltingTub.joins(kindId, {...}) for another mod's item packed in a kind's batch. Core keeps the
-- record, the stages, the kit (salt by Uses, a plank and a flat stone given back by Unseal) and the pieces' room;
-- a kind keeps what it takes, its pieces, its clock and what comes out. Its menu and window are SaltingTubUI's, the
-- hand jobs TPSaltingTub's, the tracking and looks SaltingTubWorld's.
local Station = require "TraditionalPreservationCore/Station"
local FluidAgeing = require "TraditionalPreservationCore/FluidAgeing"
local Tiles = require "TraditionalPreservationCore/Tiles"

local SaltingTub = {}

SaltingTub.KEY = "tpSaltingTub"     -- the tub's record in its movableData
SaltingTub.BOARD = "Base.Plank"     -- the press: board and stone, back when the tub is unsealed
SaltingTub.STONE = "Base.FlatStone"
SaltingTub.SALT_XP = 3              -- Cooking, a piece salted
SaltingTub.EMPTY, SaltingTub.PACKING, SaltingTub.CURING, SaltingTub.DONE = "Empty", "Packing", "Curing", "Done"
SaltingTub.SPRITES = Tiles.TUB_SPRITES or {}
SaltingTub.WEIGHTED = Tiles.TUB_WEIGHTED

-- The kinds, in the order registered, and by id; each method (start row) by its id.
local KINDS, KIND_BY_ID, METHOD_BY_ID = {}, {}, {}

-- Registers a kind of batch. kind: { id (the batch's kind, saved in tub.kind), owner (the mod's name, optional: its
-- kinds' start rows show together on a tub of any of them; the id when not given), capacity = { weight, pieces },
-- pattern (its cells' texture in the window, optional), takes(item) (true for an item of this kind), listed(item)
-- (optional: false keeps a carried item out of the menu's rows), refusal(item) (why it can't go in any tub, a word, or nil),
-- packedWeight(item) (what it weighs in the tub), piece(item, hour) (its record: tubWeight, salt and anything the kind
-- reads; Core adds kind, hour and age), unpacked(piece) (the item again, for Unpack), methods = { { id, cured (the
-- item it gives, for icons), startRefusal(tub) (the kind's own rule, a word or nil), hours(tub) } }, start(tub, method)
-- (the kind's fields for the cure), update(tub, now) (true once done), done(tub, now) (on the hour it is done),
-- status(tub) (the window's place, temperature, progress, hoursLeft, rate, spoiling, spoiled), output(taken, now) (the
-- cured item), look(tub, face) (a sprite name for a packing tub, or nil for Core's empty tub) }. Adds to it: joins.
function SaltingTub.kind(kind)
    assert(type(kind) == "table" and kind.id, "SaltingTub.kind: needs an id")
    assert(not KIND_BY_ID[kind.id], "SaltingTub.kind: kind " .. tostring(kind.id) .. " is already registered")
    for _, field in ipairs({ "takes", "refusal", "packedWeight", "piece", "unpacked", "methods", "start", "update", "output" }) do
        assert(kind[field], "SaltingTub.kind " .. kind.id .. ": needs " .. field)
    end
    assert(kind.capacity and kind.capacity.weight and kind.capacity.pieces, "SaltingTub.kind " .. kind.id .. ": needs capacity")
    for _, method in ipairs(kind.methods) do
        assert(method.id and not METHOD_BY_ID[method.id], "SaltingTub.kind " .. kind.id .. ": a method needs a new id")
        method.kind = kind.id
        METHOD_BY_ID[method.id] = method
    end
    kind.joins = {}
    kind.owner = kind.owner or kind.id
    table.insert(KINDS, kind)
    KIND_BY_ID[kind.id] = kind
    return kind
end

-- Lets another mod's item into a kind's batch (Dairy's stomach in a batch of meat): join { id, takes(item),
-- refusal(item), packedWeight(item), piece(item, hour) (with what the kind's rules read off a piece: its timing),
-- unpacked(piece), output(taken, now), kind (optional: the id of the joining mod's own kind, whose piece record is the
-- same), methods (optional: the start rows it cures under, by id; any other refuses with methodRefusal, a word) }. Its pieces cure with the kind's, by the kind's clock; the longest sets the time. A join that names its own
-- kind lets a batch of that kind still packing become this kind's when one of this kind's pieces goes in: a tub of
-- stomachs takes a steak, and the stomachs join the meat.
function SaltingTub.joins(kindId, join)
    local kind = KIND_BY_ID[kindId]
    assert(kind, "SaltingTub.joins: no kind " .. tostring(kindId))
    assert(join.id and join.takes and join.piece and join.unpacked and join.output and join.packedWeight,
        "SaltingTub.joins " .. tostring(kindId) .. ": needs id, takes, packedWeight, piece, unpacked, output")
    table.insert(kind.joins, join)
end

function SaltingTub.kinds()
    return KINDS
end

function SaltingTub.kindOf(id)
    return KIND_BY_ID[id]
end

function SaltingTub.method(id)
    return METHOD_BY_ID[id]
end

-- Every start row, in order: each kind's methods as registered.
function SaltingTub.methods()
    local methods = {}
    for _, kind in ipairs(KINDS) do
        for _, method in ipairs(kind.methods) do table.insert(methods, method) end
    end
    return methods
end

-- The kind that takes an item and, when it comes in through another mod (SaltingTub.joins), that join; nil if none.
-- kindId (a tub's batch) is asked first, so an item joins the batch already in; then a kind that takes it as its own
-- comes before one it only joins (Dairy's stomach starts its own batch in an empty tub, and joins a tub of meat).
function SaltingTub.kindFor(item, kindId)
    local preferred = kindId and KIND_BY_ID[kindId]
    if preferred then
        if preferred.takes(item) then return preferred end
        for _, join in ipairs(preferred.joins) do
            if join.takes(item) then return preferred, join end
        end
    end
    for _, kind in ipairs(KINDS) do
        if kind.takes(item) then return kind end
    end
    for _, kind in ipairs(KINDS) do
        for _, join in ipairs(kind.joins) do
            if join.takes(item) then return kind, join end
        end
    end
end

-- The join of kind (an id) that takes over a packing batch of kindId (SaltingTub.joins' kind), or nil.
local function takeover(kindId, batchId)
    local kind = KIND_BY_ID[kindId]
    if not kind or not batchId then return nil end
    for _, join in ipairs(kind.joins) do
        if join.kind == batchId then return join end
    end
end

-- Whether a piece of kindId can't go in a batch of batchId (nil: an empty tub): another kind, unless it takes the
-- batch over.
function SaltingTub.mixed(batchId, kindId)
    return batchId ~= nil and batchId ~= kindId and not takeover(kindId, batchId)
end

-- What a piece is to the rules that read it: its kind's own handling, or its join's.
local function handler(kind, piece)
    if piece and piece.joined then
        for _, join in ipairs(kind.joins) do
            if join.id == piece.joined then return join end
        end
    end
    return kind
end

-- Empty, Packing, Curing or Done.
function SaltingTub.stage(tub)
    return tub.stage or SaltingTub.EMPTY
end

function SaltingTub.count(tub)
    return #(tub.pieces or {})
end

function SaltingTub.weight(tub)
    local weight = 0
    for _, piece in ipairs(tub.pieces or {}) do weight = weight + piece.tubWeight end
    return weight
end

function SaltingTub.salt(tub)
    local salt = 0
    for _, piece in ipairs(tub.pieces or {}) do salt = salt + piece.salt end
    return salt
end

-- The kind of batch in a tub, or nil while empty.
function SaltingTub.batchKind(tub)
    return tub.kind and KIND_BY_ID[tub.kind]
end

-- The capacity of a kind (by id, or the tub's), { weight, pieces }; nil with no kind.
function SaltingTub.capacity(tub, kindId)
    local kind = KIND_BY_ID[kindId or tub.kind]
    return kind and kind.capacity
end

-- Whether a piece of weight fits beside weight already in, up to total.
function SaltingTub.hasRoom(total, inTub, weight)
    return inTub + weight <= total
end

-- Why this item can't go in any tub, or nil: "NotForTub" (no kind takes it), or its kind's (or join's) own word.
-- kindId: the tub's batch, as SaltingTub.kindFor.
function SaltingTub.itemRefusal(item, kindId)
    local kind, join = SaltingTub.kindFor(item, kindId)
    if not kind then return "NotForTub" end
    return (join or kind).refusal(item)
end

-- Whether the board and stone are on it: laid on at the start, lifted off by Unseal.
function SaltingTub.pressed(tub)
    if tub.press ~= nil then return tub.press end
    local stage = SaltingTub.stage(tub)
    return stage == SaltingTub.CURING or stage == SaltingTub.DONE
end

-- Why a piece of this kind (an id) and weight can't go in this tub now, or nil: "Busy" (salted, or cured and not all
-- out), "Pressed" (its board and stone still on), "Mixed", "Full".
function SaltingTub.refusal(tub, kindId, weight)
    local stage = SaltingTub.stage(tub)
    if stage ~= SaltingTub.EMPTY and stage ~= SaltingTub.PACKING then return "Busy" end
    if SaltingTub.pressed(tub) then return "Pressed" end
    if SaltingTub.mixed(tub.kind, kindId) then return "Mixed" end
    local capacity = SaltingTub.capacity(tub, kindId)
    if SaltingTub.count(tub) >= capacity.pieces or not SaltingTub.hasRoom(capacity.weight, SaltingTub.weight(tub), weight) then
        return "Full"
    end
    return nil
end

-- Why this item can't go in this tub now, or nil: its own refusal, then the tub's.
function SaltingTub.putRefusal(tub, item)
    local refused = SaltingTub.itemRefusal(item, tub.kind)
    if refused then return refused end
    local kind, join = SaltingTub.kindFor(item, tub.kind)
    return SaltingTub.refusal(tub, kind.id, (join or kind).packedWeight(item))
        or SaltingTub.cureRefusal(tub, { SaltingTub.piece(item, SaltingTub.now(), tub.kind) })
end

-- The hour a piece goes in, as the tub's action reads it.
function SaltingTub.now()
    return getGameTime():getWorldAgeHours()
end

-- An item as the tub keeps it: its kind's (or join's) record, with its kind, the hour it went in and its age.
-- kindId: the tub's batch, as SaltingTub.kindFor.
function SaltingTub.piece(item, hour, kindId)
    local kind, join = SaltingTub.kindFor(item, kindId)
    local piece = (join or kind).piece(item, hour)
    piece.kind, piece.joined, piece.hour, piece.age = kind.id, join and join.id or nil, piece.hour or hour, piece.age or item:getAge()
    return piece
end

function SaltingTub.put(tub, piece)
    local join = tub.kind ~= piece.kind and takeover(piece.kind, tub.kind)
    for _, packed in ipairs(join and tub.pieces or {}) do
        packed.kind, packed.joined = piece.kind, join.id
    end
    tub.stage, tub.kind = SaltingTub.PACKING, piece.kind
    tub.pieces = tub.pieces or {}
    table.insert(tub.pieces, piece)
end

-- A packed piece's age now: what it had, plus the days since it went in at vanilla's pace (Food Spoilage included),
-- so an unsalted tub is no cold store.
function SaltingTub.pieceAge(piece, now)
    if not piece.hour or not now then return piece.age end
    return piece.age + math.max(now - piece.hour, 0) / 24 * FluidAgeing.foodRotSpeed()
end

-- Why it can't be unsealed ("NotPressed", "Curing"), or nil.
function SaltingTub.unsealRefusal(tub)
    if not SaltingTub.pressed(tub) then return "NotPressed" end
    if SaltingTub.stage(tub) == SaltingTub.CURING then return "Curing" end
end

-- Lifts the board and stone off. Returns true if they came off.
function SaltingTub.unseal(tub)
    if SaltingTub.unsealRefusal(tub) then return false end
    tub.press = false
    return true
end

-- Empties the tub's record, keeping whether its board and stone are on it.
local function clear(tub)
    local press = SaltingTub.pressed(tub)
    for key in pairs(tub) do tub[key] = nil end
    -- false kept as false: no record reads as a tub started before Unseal, pressed once it cures again.
    tub.press = press
end

-- Everything packed comes back out, each piece with its age now, the tub empty again. Only before the start.
function SaltingTub.unpack(tub, now)
    if SaltingTub.stage(tub) ~= SaltingTub.PACKING then return {} end
    local back = {}
    for _, piece in ipairs(tub.pieces) do
        piece.age = SaltingTub.pieceAge(piece, now)
        table.insert(back, piece)
    end
    clear(tub)
    return back
end

-- Why a start row can't start, or nil: "Busy", "Empty", "WrongKind", the method's own word, "NoSalt", "NoBoard",
-- "NoStone". methodId: a start row's id; have: what the player has in reach { salt = uses, board, stone }.
-- A start row's own rules on what is packed: its kind's (a leg takes only the long cure), then each joined piece's
-- (a stomach takes Corn the Meat only). A word, or nil.
local function methodRule(tub, method)
    local own = method.startRefusal and method.startRefusal(tub)
    if own then return own end
    local kind = KIND_BY_ID[tub.kind]
    for _, piece in ipairs(tub.pieces or {}) do
        local join = piece.joined and handler(kind, piece)
        if join and join.methods and not join.methods[method.id] then return join.methodRefusal or "WrongKind" end
    end
end

-- "NoCure" when, with these new pieces (records, SaltingTub.piece) in, no start row of the batch could start: a
-- stomach, which takes Corn the Meat only, never goes in with a leg, which takes only the long cure. Else nil.
function SaltingTub.cureRefusal(tub, pieces)
    local last = pieces[#pieces]
    if not last then return nil end
    -- The batch as put would leave it: the last piece's kind, every other kind's piece joined to it (a takeover).
    local batch = { kind = last.kind, pieces = {} }
    local function add(piece)
        local copy = {}
        for key, value in pairs(piece) do copy[key] = value end
        local join = copy.kind ~= last.kind and takeover(last.kind, copy.kind)
        if join then copy.kind, copy.joined = last.kind, join.id end
        table.insert(batch.pieces, copy)
    end
    for _, piece in ipairs(tub.pieces or {}) do add(piece) end
    for _, piece in ipairs(pieces) do add(piece) end
    for _, method in ipairs(KIND_BY_ID[batch.kind].methods) do
        if not methodRule(batch, method) then return nil end
    end
    return "NoCure"
end

function SaltingTub.startRefusal(tub, methodId, have)
    local stage = SaltingTub.stage(tub)
    if stage == SaltingTub.EMPTY then return "Empty" end
    if stage ~= SaltingTub.PACKING then return "Busy" end
    local method = METHOD_BY_ID[methodId]
    if not method or method.kind ~= tub.kind then return "WrongKind" end
    local rule = methodRule(tub, method)
    if rule then return rule end
    if (have.salt or 0) < SaltingTub.salt(tub) then return "NoSalt" end
    if not have.board then return "NoBoard" end
    if not have.stone then return "NoStone" end
    return nil
end

-- Hours a batch takes at full speed by a start row (its method's).
function SaltingTub.hours(tub, methodId)
    return METHOD_BY_ID[methodId].hours(tub)
end

-- Salts and weighs down a packed tub: the cure starts. The pieces' ages stay behind: a cured piece starts fresh
-- (less what the kind takes off it). Anything after methodId goes to the kind's start (a test's ledger).
function SaltingTub.start(tub, methodId, ...)
    tub.stage, tub.method, tub.press = SaltingTub.CURING, methodId, true
    SaltingTub.batchKind(tub).start(tub, METHOD_BY_ID[methodId], ...)
end

-- Brings a curing tub up to now at its place (tub.place, the World's last look), by its kind's clock. Anything after
-- now goes to the kind's update and done (a test's ledger).
function SaltingTub.update(tub, now, ...)
    if SaltingTub.stage(tub) ~= SaltingTub.CURING then return end
    local kind = SaltingTub.batchKind(tub)
    if kind and kind.update(tub, now, ...) then
        tub.stage, tub.doneHour = SaltingTub.DONE, now
        if kind.done then kind.done(tub, now, ...) end
    end
end

-- Takes one cured piece out of a done tub: { piece, method, spoiled, doneHour, last }, or nil. The last one empties it.
function SaltingTub.take(tub)
    if SaltingTub.stage(tub) ~= SaltingTub.DONE or SaltingTub.count(tub) == 0 or SaltingTub.pressed(tub) then return nil end
    local taken = { piece = table.remove(tub.pieces, 1), method = tub.method, kind = tub.kind, spoiled = tub.spoiled or 0,
        doneHour = tub.doneHour }
    if SaltingTub.count(tub) == 0 then
        taken.last = true
        clear(tub)
    end
    return taken
end

-- A taken piece as its cured item (its kind's or join's output).
function SaltingTub.output(taken, now)
    local kind = KIND_BY_ID[taken.kind]
    return handler(kind, taken.piece).output(taken, now)
end

-- An unpacked piece as an item again.
function SaltingTub.unpacked(piece)
    local kind = KIND_BY_ID[piece.kind]
    return handler(kind, piece).unpacked(piece)
end

-- Engine side

-- Whether an object is a Salting Tub (either facing).
local TUB_SPRITES = {}
for index, name in ipairs(SaltingTub.SPRITES) do TUB_SPRITES[name] = index - 1 end

function SaltingTub.isTub(isoObject)
    local sprite = isoObject and isoObject.getSprite and isoObject:getSprite()
    local name = sprite and sprite:getName()
    return name ~= nil and TUB_SPRITES[name] ~= nil
end

-- Its facing (0 S, 1 E), or nil.
function SaltingTub.faceOf(isoObject)
    local sprite = isoObject and isoObject:getSprite()
    return sprite and TUB_SPRITES[sprite:getName()]
end

function SaltingTub.of(station)
    local modData = Station.movableData(station)
    modData[SaltingTub.KEY] = modData[SaltingTub.KEY] or {}
    return modData[SaltingTub.KEY]
end

return SaltingTub
