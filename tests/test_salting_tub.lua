-- Checks the Salting Tub as TP Core's station (SaltingTub, SaltingTubWorld, SaltingTubUI's keep-in-place) with a
-- stand-in kind, no mod's: the registry, the stages, put / unpack / start / take / unseal, the refusals in their order,
-- another mod's item joining a kind, the tub kept in place while it holds anything, and what the World draws.
-- Run from TraditionalPreservationCore: luajit tests/test_salting_tub.lua
local H = dofile("tests/harness.lua")
local check, near = H.check, H.near
H.useModPaths()
H.installClock(100)
H.installModData()
H.installEvents()
H.installGetText()
function isClient() return false end
SandboxVars = { FoodRotSpeed = 3 }

local SaltingTub = require "TraditionalPreservationCore/SaltingTub"
local Tiles = require "TraditionalPreservationCore/Tiles"

-- A stand-in kind: "roots" packed whole, a piece's weight its own, 2 salt a piece; one start row of 10 hours a piece's
-- timing, its own rule refusing a piece marked tough; done when the clock passes the hours.
local function item(fullType, weight, extra)
    local made = { fullType = fullType, weight = weight, age = 1 }
    function made:getFullType() return self.fullType end
    function made:getAge() return self.age end
    for key, value in pairs(extra or {}) do made[key] = value end
    return made
end
local clock = 0
local kind = SaltingTub.kind({
    id = "roots",
    capacity = { weight = 5, pieces = 3 },
    pattern = "roots pattern",
    takes = function(thing) return thing.fullType == "Mod.Root" end,
    refusal = function(thing) return thing.rotten and "Spoilt" or nil end,
    packedWeight = function(thing) return thing.weight end,
    piece = function(thing) return { tubWeight = thing.weight, salt = 2, timing = thing.weight, tough = thing.tough } end,
    unpacked = function(piece) return { back = piece } end,
    methods = { { id = "brine", cured = "Mod.CuredRoot", startRefusal = function(tub)
        for _, piece in ipairs(tub.pieces) do if piece.tough then return "TooTough" end end
    end, hours = function(tub) return 10 * #tub.pieces end } },
    start = function(tub, method) tub.needs, tub.started = method.hours(tub), clock end,
    update = function(tub) return clock - tub.started >= tub.needs end,
    done = function(tub) tub.spoiled = 0.25 end,
    output = function(taken) return { cured = taken.piece } end,
    look = function(_, face) return "roots look " .. face end,
})

check("a kind needs its fields, and an id only once", not pcall(SaltingTub.kind, { id = "roots" })
    and not pcall(SaltingTub.kind, { id = "half", capacity = { weight = 1, pieces = 1 } }))
check("the kind and its start row are known", SaltingTub.kindOf("roots") == kind and SaltingTub.method("brine").kind == "roots"
    and #SaltingTub.methods() == 1)

-- Put in
local tub = {}
local root = item("Mod.Root", 2)
check("an empty tub takes a root", SaltingTub.stage(tub) == "Empty" and SaltingTub.putRefusal(tub, root) == nil)
check("what no kind takes is refused", SaltingTub.itemRefusal(item("Mod.Stone", 1)) == "NotForTub")
check("a kind's own refusal", SaltingTub.itemRefusal(item("Mod.Root", 1, { rotten = true })) == "Spoilt")
SaltingTub.put(tub, SaltingTub.piece(root, 100))
check("in: the batch is roots, packing, the piece kept with its hour and age", SaltingTub.stage(tub) == "Packing"
    and tub.kind == "roots" and tub.pieces[1].hour == 100 and tub.pieces[1].age == 1 and SaltingTub.weight(tub) == 2)
SaltingTub.put(tub, SaltingTub.piece(item("Mod.Root", 2), 100))
check("room by weight: a third of 2 would pass 5", SaltingTub.refusal(tub, "roots", 2) == "Full" and SaltingTub.refusal(tub, "roots", 1) == nil)
check("another kind's piece is Mixed", SaltingTub.refusal(tub, "other", 1) == "Mixed")

-- Another mod's item in the kind's batch
SaltingTub.joins("roots", { id = "bulb", takes = function(thing) return thing.fullType == "Other.Bulb" end,
    refusal = function() return nil end, packedWeight = function(thing) return thing.weight end,
    piece = function(thing) return { tubWeight = thing.weight, salt = 1, timing = 3 } end,
    unpacked = function(piece) return { bulbBack = piece } end, output = function(taken) return { curedBulb = taken.piece } end })
local bulb = item("Other.Bulb", 1)
check("a joined item belongs to its kind's batch", SaltingTub.kindFor(bulb) == kind and SaltingTub.putRefusal(tub, bulb) == nil)
SaltingTub.put(tub, SaltingTub.piece(bulb, 100))
check("it goes in as the kind's, its join noted", tub.pieces[3].kind == "roots" and tub.pieces[3].joined == "bulb"
    and SaltingTub.salt(tub) == 5 and SaltingTub.count(tub) == 3)
check("three pieces fill it by count", SaltingTub.refusal(tub, "roots", 0.1) == "Full")

-- Unpack
local copy = { stage = "Packing", kind = "roots", pieces = { { tubWeight = 1, salt = 2, age = 2, hour = 100, kind = "roots" } } }
local back = SaltingTub.unpack(copy, 124)
check("unpack gives the pieces back a day older, at the sandbox's pace", #back == 1 and near(back[1].age, 3)
    and SaltingTub.stage(copy) == "Empty" and SaltingTub.unpacked(back[1]).back == back[1])

-- Start
local kit = { salt = 5, board = true, stone = true }
check("start: Empty, then Busy", SaltingTub.startRefusal({}, "brine", kit) == "Empty"
    and SaltingTub.startRefusal({ stage = "Curing" }, "brine", kit) == "Busy")
check("a row of another kind is WrongKind", SaltingTub.startRefusal({ stage = "Packing", kind = "other", pieces = {} }, "brine", kit) == "WrongKind")
check("the row's own rule comes before the kit", SaltingTub.startRefusal({ stage = "Packing", kind = "roots", pieces = { { tough = true, salt = 9 } } },
    "brine", {}) == "TooTough")
check("then salt, the board, the stone", SaltingTub.startRefusal(tub, "brine", { salt = 4, board = true, stone = true }) == "NoSalt"
    and SaltingTub.startRefusal(tub, "brine", { salt = 5, stone = true }) == "NoBoard"
    and SaltingTub.startRefusal(tub, "brine", { salt = 5, board = true }) == "NoStone"
    and SaltingTub.startRefusal(tub, "brine", kit) == nil)
check("its hours are the row's", SaltingTub.hours(tub, "brine") == 30)
SaltingTub.start(tub, "brine")
check("started: curing, pressed, the kind's fields set", SaltingTub.stage(tub) == "Curing" and SaltingTub.pressed(tub)
    and tub.method == "brine" and tub.needs == 30)
check("nothing goes in while it cures", SaltingTub.putRefusal(tub, item("Mod.Root", 0.1)) == "Busy")
check("not unsealed while it cures", SaltingTub.unsealRefusal(tub) == "Curing")

-- The clock is the kind's
clock = 29
SaltingTub.update(tub, 129)
check("not done before its hours", SaltingTub.stage(tub) == "Curing")
clock = 30
SaltingTub.update(tub, 130)
check("done on the hour, the kind's done run", SaltingTub.stage(tub) == "Done" and tub.doneHour == 130 and tub.spoiled == 0.25)

-- Take out
check("pressed: nothing comes out", SaltingTub.take(tub) == nil)
check("unsealed once done", SaltingTub.unseal(tub) and not SaltingTub.pressed(tub))
local taken = SaltingTub.take(tub)
check("a piece out, with the batch's method, spoil and hour", taken.method == "brine" and taken.spoiled == 0.25
    and taken.doneHour == 130 and SaltingTub.output(taken, 131).cured == taken.piece)
SaltingTub.take(tub)
taken = SaltingTub.take(tub)
check("a joined piece comes out as its join makes it; the last empties the tub, left unsealed", taken.last
    and SaltingTub.output(taken, 131).curedBulb == taken.piece and SaltingTub.stage(tub) == "Empty" and tub.press == false)
check("a tub emptied with its press on takes nothing new", SaltingTub.refusal({ press = true }, "roots", 1) == "Pressed")
check("a tub started before the press was recorded has it on", SaltingTub.pressed({ stage = "Done" }))

-- A second mod's kind takes as its own an item it also joins to the first's (Dairy's stomach: its own batch, or in
-- a batch of meat): an empty tub starts the item's own kind, a tub of the first kind takes it as a join.
SaltingTub.kind({ id = "bulbs", capacity = { weight = 5, pieces = 3 }, takes = function(thing) return thing.fullType == "Other.Bulb" end,
    refusal = function() return nil end, packedWeight = function(thing) return thing.weight end,
    piece = function(thing) return { tubWeight = thing.weight, salt = 1 } end, unpacked = function(piece) return piece end,
    methods = { { id = "pickle", cured = "Other.Pickled", hours = function() return 1 end } }, start = function() end,
    update = function() return true end, output = function(taken) return taken.piece end })
local ownKind = SaltingTub.kindFor(bulb)
local inRoots, asJoin = SaltingTub.kindFor(bulb, "roots")
check("its own kind before a join, the tub's batch first", ownKind.id == "bulbs" and inRoots == kind and asJoin.id == "bulb")
local rootsTub = {}
SaltingTub.put(rootsTub, SaltingTub.piece(item("Mod.Root", 1), 100))
check("a tub of roots takes the bulb as a join", SaltingTub.putRefusal(rootsTub, bulb) == nil
    and SaltingTub.piece(bulb, 100, rootsTub.kind).joined == "bulb")
local bulbTub = {}
SaltingTub.put(bulbTub, SaltingTub.piece(bulb, 100))
check("an empty tub starts a batch of bulbs", bulbTub.kind == "bulbs" and bulbTub.pieces[1].joined == nil
    and SaltingTub.putRefusal(bulbTub, item("Mod.Root", 1)) == "Mixed")

-- A join that names its own kind: a packing batch of that kind becomes the joined kind's when one of its pieces goes in.
SaltingTub.kind({ id = "herbs", capacity = { weight = 5, pieces = 3 }, takes = function(thing) return thing.fullType == "Other.Herb" end,
    refusal = function() return nil end, packedWeight = function(thing) return thing.weight end,
    piece = function(thing) return { tubWeight = thing.weight, salt = 1 } end, unpacked = function(piece) return piece end,
    methods = { { id = "dryHerbs", cured = "Other.Dried", hours = function() return 1 end } }, start = function() end,
    update = function() return true end, output = function(taken) return taken.piece end })
SaltingTub.joins("roots", { id = "herb", kind = "herbs", takes = function(thing) return thing.fullType == "Other.Herb" end,
    refusal = function() return nil end, packedWeight = function(thing) return thing.weight end,
    piece = function(thing) return { tubWeight = thing.weight, salt = 1 } end, unpacked = function(piece) return piece end,
    output = function(taken) return taken.piece end })
local herbTub = {}
SaltingTub.put(herbTub, SaltingTub.piece(item("Other.Herb", 1), 100))
check("a tub of herbs takes a root: the join names its kind", herbTub.kind == "herbs"
    and SaltingTub.putRefusal(herbTub, item("Mod.Root", 1)) == nil)
SaltingTub.put(herbTub, SaltingTub.piece(item("Mod.Root", 1), 101, herbTub.kind))
check("and becomes a batch of roots, the herb joined", herbTub.kind == "roots" and herbTub.pieces[1].kind == "roots"
    and herbTub.pieces[1].joined == "herb" and herbTub.pieces[2].joined == nil)
check("a kind with no such join is still Mixed", SaltingTub.putRefusal(bulbTub, item("Other.Herb", 1)) == "Mixed")
check("kinds keep their mod: the owner defaults to the id", SaltingTub.kindOf("herbs").owner == "herbs")
check("a piece no start row could take with the batch is NoCure", SaltingTub.cureRefusal({ kind = "roots", pieces = {} },
    { { kind = "roots" } }) == nil)
check("the drag asks the same rule", not SaltingTub.mixed("herbs", "roots") and SaltingTub.mixed("roots", "herbs")
    and SaltingTub.mixed("bulbs", "herbs") and not SaltingTub.mixed(nil, "herbs"))

-- The world: tracked by its sprites, the board and stone while it cures or holds cured pieces, the kind's look
-- while packing, nothing when empty.
local loaders = {}
MapObjects = { OnLoadWithSprite = function(name, handler) loaders[name] = handler end }
require "TraditionalPreservationCore/SaltingTubWorld"
local World = TraditionalPreservationCoreSaltingTub
check("both facings are Core's tiles", Tiles.TUB_SPRITES[1] == Tiles.PREFIX .. Tiles.TUB and SaltingTub.isTub(
    { getSprite = function() return { getName = function() return Tiles.TUB_SPRITES[2] end } end }))
check("curing or cured: the board and stones, by facing", World.tubSprite({ stage = "Curing" }, 1) == Tiles.PREFIX .. (Tiles.TUB_WEIGHTED + 1)
    and World.tubSprite({ stage = "Done" }, 0) == Tiles.PREFIX .. Tiles.TUB_WEIGHTED)
check("packing: the kind's look; empty: nothing", World.tubSprite({ stage = "Packing", kind = "roots" }, 1) == "roots look 1"
    and World.tubSprite({}, 0) == nil)

-- Kept in place while it holds anything
ISMoveableSpriteProps = {}
function ISMoveableSpriteProps:canPlaceMoveable() return true end
function ISMoveableSpriteProps:canPickUpMoveable() return true end
function ISMoveableSpriteProps:getInfoPanelFlagsPerTile() end
H.installMenus()
-- TP's modules load for real, vanilla's are left out.
local realRequire = require
require = function(name)
    if name:find("^TraditionalPreservation") or name:find("^TimedActions/TP") then return realRequire(name) end
end
ISBaseTimedAction = H.class("ISBaseTimedAction")
local SaltingTubUI = require "TraditionalPreservationCore/SaltingTubUI"
-- The Working bar gives the time left while it cures, spoiling or not (user, session 93); none while paused.
check("the bar says the time left", SaltingTubUI.barText({ progress = 0.51, rate = 1, hoursLeft = 30 }) == "51%, 100% speed, 30 hours left"
    and #H.textWarnings == 0)
check("paused, only progress and speed", SaltingTubUI.barText({ progress = 0.51, rate = 0 }) == "51%, 0% speed")
local function tubObject(record)
    local modData = { movableData = { [SaltingTub.KEY] = record } }
    return { getSprite = function() return { getName = function() return Tiles.TUB_SPRITES[1] end } end,
        hasModData = function() return true end, getModData = function() return modData end }
end
local pickUp = function(isoObject) return ISMoveableSpriteProps.canPickUpMoveable({}, nil, nil, isoObject) end
check("an empty tub picks up", pickUp(tubObject({})) == true)
check("not with pieces waiting", pickUp(tubObject({ pieces = { {} } })) == false)
check("nor curing or cured, nor with its press on", pickUp(tubObject({ stage = "Curing", pieces = {} })) == false
    and pickUp(tubObject({ stage = "Done", pieces = { {} } })) == false and pickUp(tubObject({ press = true })) == false)

H.done()
