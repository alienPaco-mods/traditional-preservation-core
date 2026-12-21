-- Checks the Brine Barrel as TP Core's station (BrineBarrel, BrineBarrelWorld, BrineBarrelUI's keep-in-place and
-- buttons) with a stand-in kind, no mod's: the registry, the stages, the seal and its refusals in their order, the
-- starter, draw, drain, pour and the room to put back, the press and Unseal, the brine aging on its own once alone, the
-- barrel kept in place while it holds anything, and what the World draws.
-- Run from TraditionalPreservationCore: luajit tests/test_brine_barrel.lua
local H = dofile("tests/harness.lua")
local check, near = H.check, H.near
H.useModPaths()
H.installClock(100)
H.installModData()
H.installEvents()
H.installGetText()
function isClient() return false end
SandboxVars = { FoodRotSpeed = 3 }

local BrineBarrel = require "TraditionalPreservationCore/BrineBarrel"
local FluidAgeing = require "TraditionalPreservationCore/FluidAgeing"
local Weather = require "TraditionalPreservationCore/Weather"
local Tiles = require "TraditionalPreservationCore/Tiles"

-- A stand-in kind: "roots" packed whole, sealed with 2 at least, a salt each 2, 0.5 L of brine a root, 3 L at most
-- and 4 under it; ready when sealed (its clock is the test's), a root's look when open.
local function item(fullType, extra)
    local made = { fullType = fullType, age = 1 }
    function made:getFullType() return self.fullType end
    function made:getAge() return self.age end
    for key, value in pairs(extra or {}) do made[key] = value end
    return made
end
local PROCESS = "rootBrine"
local ageing = FluidAgeing.register({ process = PROCESS, rate = function() return 1 end, turnHours = 10, spoilHours = 10,
    fresh = { RootBrine = "MouldyRootBrine" }, spoiled = { RootBrine = "MouldyRootBrine" },
    getLedger = function() return Weather.newLedger(0, { [PROCESS] = function() return 1 end }) end })
local ledger = Weather.newLedger(0, { [PROCESS] = function() return 1 end })
local updated = 0
local kind = BrineBarrel.kind({
    id = "roots",
    getLedger = function() return ledger end,
    capacity = 4, least = 2, perSalt = 2,
    brine = { fluid = "RootBrine", rotten = "MouldyRootBrine", ageing = ageing, perPiece = 0.5, max = 3, starter = 1 },
    takes = function(thing) return thing.fullType == "Mod.Root" end,
    packRefusal = function(barrel) return #(barrel.roots or {}) >= 4 and "Full" or nil end,
    pack = function(barrel, thing, now)
        barrel.stage, barrel.roots = "Packing", barrel.roots or {}
        table.insert(barrel.roots, { age = thing:getAge(), hour = now })
    end,
    count = function(barrel) return #(barrel.roots or {}) end,
    packed = function(barrel) return #(barrel.roots or {}) end,
    unpacked = function(barrel)
        local back = {}
        for _, root in ipairs(barrel.roots or {}) do table.insert(back, { fullType = "Mod.Root", age = root.age }) end
        return back
    end,
    sealXp = function(barrel) return 5 * #barrel.roots end,
    seal = function(barrel)
        barrel.left, barrel.roots, barrel.brine = #barrel.roots, nil, #barrel.roots * 0.5
        barrel.fast = barrel.starter and true or nil
    end,
    update = function(barrel)
        updated = updated + 1
        if barrel.stage == "Fermenting" then barrel.stage = "Ready" end
    end,
    status = function(barrel, _, place) return { stage = BrineBarrel.stage(barrel), place = place, temperature = 10 } end,
    portionsLeft = function(barrel) return barrel.left or 0 end,
    take = function(barrel)
        if (barrel.left or 0) <= 0 or BrineBarrel.pressed(barrel) then return nil end
        barrel.left = barrel.left - 1
        local taken = { root = true }
        if barrel.left == 0 then
            local brine = BrineBarrel.brineOf(barrel)
            BrineBarrel.clear(barrel)
            BrineBarrel.holdBrine(barrel, brine)
        end
        return taken
    end,
    output = function(taken) return { pickled = taken } end,
    isPortion = function(thing) return thing.fullType == "Mod.PickledRoot" and "root" or nil end,
    isFresh = function(thing) return not thing.stale end,
    putBack = function(barrel) barrel.left = (barrel.left or 0) + 1 return true end,
    sealedBrine = function(barrel) return (barrel.sealedWith or 0) * 0.5 end,
    look = function(barrel, face) return barrel.stage == "Packing" and "roots look " .. face or nil end,
})

check("a kind needs its fields, and an id only once", not pcall(BrineBarrel.kind, { id = "roots" })
    and not pcall(BrineBarrel.kind, { id = "half", capacity = 1 }))
check("the kind is known, and every barrel is its batch", BrineBarrel.kindOf("roots") == kind and BrineBarrel.batchKind({}) == kind
    and BrineBarrel.kindFor(item("Mod.Root")) == kind and BrineBarrel.kindFor(item("Mod.Stone")) == nil
    and BrineBarrel.kindForPortion(item("Mod.PickledRoot")) == kind)

-- Packing and the seal
local barrel = {}
check("an empty barrel", BrineBarrel.stage(barrel) == "Empty" and not BrineBarrel.pressed(barrel))
kind.pack(barrel, item("Mod.Root"), 100)
local kit = { salt = 9, cloth = true, board = true, stone = true }
check("one root is too few", BrineBarrel.sealRefusal(barrel, kit) == "TooFew")
kind.pack(barrel, item("Mod.Root"), 100)
kind.pack(barrel, item("Mod.Root"), 100)
check("salt by the kind's share: 3 roots take 2", BrineBarrel.saltNeeded(barrel) == 2)
check("then salt, a cloth, a board, a stone", BrineBarrel.sealRefusal(barrel, { salt = 1, cloth = true, board = true, stone = true }) == "NoSalt"
    and BrineBarrel.sealRefusal(barrel, { salt = 2, board = true, stone = true }) == "NoCloth"
    and BrineBarrel.sealRefusal(barrel, { salt = 2, cloth = true, stone = true }) == "NoBoard"
    and BrineBarrel.sealRefusal(barrel, { salt = 2, cloth = true, board = true }) == "NoStone"
    and BrineBarrel.sealRefusal(barrel, kit) == nil)

-- Unpack, with a starter
local copy = {}
kind.pack(copy, item("Mod.Root", { age = 3 }), 100)
check("a starter goes in while packing, once", BrineBarrel.addStarter(copy) and BrineBarrel.starterRefusal(copy) == "HasStarter")
local back = BrineBarrel.unpack(copy, 120)
check("unpack: the pieces and the starter back, the barrel empty", #back == 2 and back[1].age == 3 and back[2].brine == 1
    and BrineBarrel.stage(copy) == "Empty")

-- The seal
check("a starter in the barrel to be sealed", BrineBarrel.addStarter(barrel))
BrineBarrel.seal(barrel, ledger, 100)
check("sealed: fermenting, pressed, the kind's fields set (it saw the starter), the starter used",
    BrineBarrel.stage(barrel) == "Fermenting" and BrineBarrel.pressed(barrel) and barrel.left == 3 and barrel.fast == true
    and barrel.starterUsed == true and barrel.starter == nil and near(BrineBarrel.brineOf(barrel), 1.5))
check("sealed: nothing more goes in, nor a starter, nor Unseal while it works", BrineBarrel.sealRefusal(barrel, kit) == "Sealed"
    and BrineBarrel.starterRefusal(barrel) == "Sealed" and BrineBarrel.unsealRefusal(barrel) == "Fermenting"
    and #BrineBarrel.unpack(barrel) == 0)

-- The kind's clock
BrineBarrel.update(barrel, ledger, "Sheltered")
check("brought up to now by the kind's update", updated == 1 and BrineBarrel.stage(barrel) == "Ready")
check("ready but pressed: no draw, no put back", BrineBarrel.drawRefusal(barrel) == "Pressed"
    and BrineBarrel.putBackRefusal(barrel, true) == "Pressed")
check("Unseal lifts the press", BrineBarrel.unseal(barrel) and not BrineBarrel.pressed(barrel) and BrineBarrel.unsealRefusal(barrel) == "NotPressed")

-- The brine
check("covers 3 by its litres, 3 in: no room to put back", BrineBarrel.putBackRoom(barrel) == 0
    and BrineBarrel.putBackRefusal(barrel, true) == "Covered")
check("a starter drawn once", BrineBarrel.drawStarter(barrel) == 1 and near(BrineBarrel.brineOf(barrel), 0.5)
    and BrineBarrel.drawRefusal(barrel) == "Drawn" and BrineBarrel.drawStarter(barrel) == 0)
kind.take(barrel)
kind.take(barrel)
kind.take(barrel)
check("the last piece out: brine alone, aging as the kind's fluid, the press kept off", BrineBarrel.stage(barrel) == "Brine"
    and near(barrel.brine, 0.5) and barrel[FluidAgeing.KEY] ~= nil and barrel.press == false)
check("a barrel of brine takes fresh pieces back as its brine covers", BrineBarrel.putBackRoom(barrel) == 1
    and BrineBarrel.putBackRefusal(barrel, false) == "Stale" and BrineBarrel.putBackRefusal(barrel, true) == nil)
check("more brine poured in, up to the kind's most", near(BrineBarrel.pourBrine(barrel, 5), 2.5) and near(barrel.brine, 3)
    and BrineBarrel.pourRefusal(barrel) == "Full")
local litres, fluid = BrineBarrel.drainBrine(barrel, 1)
check("drained in part: the kind's fluid", near(litres, 1) and fluid == "RootBrine" and BrineBarrel.stage(barrel) == "Brine")
check("brine of a strength drained in part keeps it (Dairy's cheese, session 99)", (function()
    local strong = { stage = "Brine", kind = barrel.kind, brine = 4, brineSalt = 2 }
    BrineBarrel.drainBrine(strong, 1)
    return near(strong.brine, 3) and near(BrineBarrel.strength(strong), 5)
end)())
litres = BrineBarrel.drainBrine(barrel)
check("drained to the last: empty again", near(litres, 2) and BrineBarrel.stage(barrel) == "Empty" and BrineBarrel.pourRefusal(barrel) == nil)
check("a mouldy barrel drains as the mouldy fluid and takes nothing", BrineBarrel.brineFluid({ brineSpoiled = true }) == "MouldyRootBrine"
    and BrineBarrel.pourRefusal({ stage = "Brine", brine = 1, brineSpoiled = true }) == "Mouldy"
    and BrineBarrel.putBackRoom({ stage = "Brine", brine = 1, brineSpoiled = true }) == 0)
check("pour only on an empty barrel or one of brine", BrineBarrel.pourRefusal({ stage = "Packing" }) == "Sealed")
-- Pour Out: mouldy brine only, out with no container, the barrel empty again; not while the cover is on.
local mouldy = { stage = "Brine", kind = barrel.kind, brine = 4.7, brineSpoiled = true, place = "Basement" }
check("good brine can't be poured out", BrineBarrel.pourOutRefusal({ stage = "Brine", kind = barrel.kind, brine = 2 }) == "NotMouldy"
    and BrineBarrel.pourOut({ stage = "Brine", kind = barrel.kind, brine = 2 }) == 0)
check("covered, mouldy brine stays until the cover is off",
    BrineBarrel.pourOutRefusal({ stage = "Brine", kind = barrel.kind, brine = 1, brineSpoiled = true, cover = true }) == "CoverOn")
check("mouldy brine poured out: all of it, the barrel empty and takes brine again", near(BrineBarrel.pourOut(mouldy), 4.7)
    and BrineBarrel.stage(mouldy) == "Empty" and not mouldy.brineSpoiled and BrineBarrel.pourRefusal(mouldy) == nil
    and mouldy.place == "Basement")

-- Older records
check("a barrel sealed before it kept brine has the kind's sealed brine", near(BrineBarrel.brineOf({ stage = "Ready", sealedWith = 4 }), 2))
check("a sealed barrel with no press recorded has it on", BrineBarrel.pressed({ stage = "Spoiled" }) and not BrineBarrel.pressed({ stage = "Brine" }))
local spoiled = { stage = "Spoiled", press = true, place = "Basement", at = "1,2,0" }
check("emptied when spoiled, its place and press kept", BrineBarrel.emptySpoiled(spoiled) and BrineBarrel.stage(spoiled) == "Empty"
    and spoiled.press == true and spoiled.place == "Basement" and spoiled.at == "1,2,0")

-- The world: tracked by its sprites, the cloth, board and stone while pressed, the kind's look when open.
local loaders = {}
MapObjects = { OnLoadWithSprite = function(name, handler) loaders[name] = handler end }
require "TraditionalPreservationCore/BrineBarrelWorld"
local World = TraditionalPreservationCoreBrineBarrel
check("both facings are Core's tiles", Tiles.BARREL_SPRITES[1] == Tiles.PREFIX .. Tiles.BARREL and BrineBarrel.isBarrel(
    { getSprite = function() return { getName = function() return Tiles.BARREL_SPRITES[2] end } end }))
check("pressed: the cloth, board and stone, by facing", World.barrelSprite({ stage = "Fermenting" }, 1) == Tiles.PREFIX .. (Tiles.BARREL_WEIGHTED + 1)
    and World.barrelSprite({ stage = "Empty", press = true }, 0) == Tiles.PREFIX .. Tiles.BARREL_WEIGHTED)
check("open: the kind's look; empty: nothing", World.barrelSprite({ stage = "Packing" }, 1) == "roots look 1"
    and World.barrelSprite({}, 0) == nil)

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
local BrineBarrelUI = require "TraditionalPreservationCore/BrineBarrelUI"
local function barrelObject(record)
    local modData = { movableData = { [BrineBarrel.KEY] = record } }
    return { getSprite = function() return { getName = function() return Tiles.BARREL_SPRITES[1] end } end,
        hasModData = function() return true end, getModData = function() return modData end }
end
local pickUp = function(isoObject) return ISMoveableSpriteProps.canPickUpMoveable({}, nil, nil, isoObject) end
check("an empty barrel picks up", pickUp(barrelObject({})) == true)
check("not while packing, nor with brine in it, nor with its press on", pickUp(barrelObject({ stage = "Packing" })) == false
    and pickUp(barrelObject({ stage = "Brine", brine = 1 })) == false and pickUp(barrelObject({ press = true })) == false)

-- The window's buttons by stage, with no kind's words (Core's)
local buttons = BrineBarrelUI.buttons({ stage = "Packing", roots = { {}, {} } }, { salt = 0 }, function() end)
check("packing: Salt and Compress greyed without salt, then Unpack (2)", #buttons == 2 and buttons[1].enabled == false
    and buttons[2].title == "Unpack (2)")
buttons = BrineBarrelUI.buttons({ stage = "Brine", brine = 2 }, { drainRoom = false }, function() end)
check("brine only: Drain Brine, greyed with no container", #buttons == 1 and buttons[1].enabled == false)
local poured
buttons = BrineBarrelUI.buttons({ stage = "Brine", brine = 4.7, brineSpoiled = true }, { drainRoom = false },
    function(mode) poured = mode end)
check("mouldy brine: Drain Brine greyed with no container, Pour Out the Mouldy Brine there anyway", #buttons == 2
    and buttons[1].enabled == false and buttons[2].enabled == true and buttons[2].title:find("4.7", 1, true) ~= nil)
buttons[2].onClick()
check("Pour Out queues the pour-out", poured == "pourout")
check("no buttons while it works", #BrineBarrelUI.buttons({ stage = "Fermenting" }, {}, function() end) == 0)
check("the starter slot: empty while packing, used once sealed", BrineBarrelUI.starterSlot({ stage = "Packing" }).look == "empty"
    and BrineBarrelUI.starterSlot({ stage = "Fermenting" }).look == "pending")
check("the brine tank: 1.5 of 3 L", near(BrineBarrelUI.brineHolding({ stage = "Ready", brine = 1.5, left = 3 }).share, 0.5))

-- Brine dragged onto the tank pours, as Pour In Brine: the kind's brine only, until the barrel is full
local onlyFluid = BrineBarrel.onlyFluid
BrineBarrel.onlyFluid = function(item, fluid) return item.fluid == fluid and item.litres or 0 end
local jar, bucket, water = { fluid = "RootBrine", litres = 1 }, { fluid = "RootBrine", litres = 5 }, { fluid = "Water", litres = 5 }
local judged = BrineBarrelUI.judgeBrine({ stage = "Brine", brine = 1 }, { water, jar, bucket })
check("dragged brine pours, the water left out", #judged.take == 2 and judged.take[1] == jar and judged.take[2] == bucket)
check("a full barrel takes no more containers", #BrineBarrelUI.judgeBrine({ stage = "Brine", brine = 2 }, { bucket, jar }).take == 1)
check("only the kind's brine", #BrineBarrelUI.judgeBrine({ stage = "Empty" }, { water }).take == 0)
check("nor while it ferments", #BrineBarrelUI.judgeBrine({ stage = "Fermenting" }, { jar }).take == 0)
check("the tank carries the drop", BrineBarrelUI.brineHolding({ stage = "Brine", brine = 1 }, "drop").drop == "drop")
BrineBarrel.onlyFluid = onlyFluid

-- A second kind (as Dairy's brined cheese): brine poured in while packing, no starter, sealed under a lid alone
local curds = BrineBarrel.kind({
    id = "curds", getLedger = function() return ledger end, capacity = 6, least = 2, perSalt = 4, press = "lid",
    brine = { fluid = "CurdBrine", rotten = "MouldyCurdBrine", ageing = ageing, perPiece = 0.25, max = 1.5, poured = true },
    takes = function(thing) return thing.fullType == "Mod.Curd" end,
    packRefusal = function() return nil end,
    pack = function(barrel) barrel.stage, barrel.curds = "Packing", (barrel.curds or 0) + 1 end,
    count = function(barrel) return barrel.curds or 0 end, packed = function(barrel) return barrel.curds or 0 end,
    unpacked = function(barrel) local back = {} for _ = 1, barrel.curds or 0 do table.insert(back, { fullType = "Mod.Curd", age = 0 }) end return back end,
    seal = function(barrel) barrel.left, barrel.curds = barrel.curds, nil end,
    update = function() end, status = function(barrel) return { stage = BrineBarrel.stage(barrel) } end,
    portionsLeft = function(barrel) return barrel.left or 0 end, take = function() return nil end, output = function() end,
    isPortion = function() return nil end, isFresh = function() return true end, putBack = function() return false end,
})
check("two kinds: an empty barrel is neither's, a packed one its own", BrineBarrel.batchKind({}) == nil
    and BrineBarrel.batchKind({ stage = "Packing", kind = "curds" }) == curds and BrineBarrel.batchKind({ stage = "Packing", kind = "roots" }) == kind)
check("a record from before kinds were kept: the first kind's, none being legacy", BrineBarrel.batchKind({ stage = "Ready" }) == kind)
local cheese = {}
check("a kind with no starter takes none", BrineBarrel.starterRefusal(cheese, curds) == "NoStarter" and not BrineBarrel.addStarter(cheese, curds))
BrineBarrel.claim(cheese, curds)
curds.pack(cheese)
curds.pack(cheese)
check("claimed: roots refused, its own brine only", BrineBarrel.kindRefusal(cheese, kind) == "OtherKind"
    and BrineBarrel.mixRefusal(cheese, kind) == "NotPoured" and BrineBarrel.mixRefusal(cheese, curds) == nil)
check("its seal needs brine over the pieces first", BrineBarrel.brineNeeded(cheese) == 0.5
    and BrineBarrel.sealRefusal(cheese, kit) == "NoBrine")
local w, b = BrineBarrel.pourMix(cheese, curds, 0.7, 0.3)
check("Brine and water poured: 1 L, 3 in 10", near(w, 0.7) and near(b, 0.3) and near(cheese.brine, 1) and near(BrineBarrel.strength(cheese), 3))
w, b = BrineBarrel.pourMix(cheese, curds, 1, 1)
check("up to its most, in their share", near(w + b, 0.5) and near(cheese.brine, 1.5) and BrineBarrel.mixRefusal(cheese, curds) == "Full"
    and near(BrineBarrel.strength(cheese), (0.3 + 0.25) / 1.5 * 10))
check("a lid alone: no stone needed", BrineBarrel.sealRefusal(cheese, { salt = 1, cloth = true, board = true }) == nil)
local unpacked = {}
for key, value in pairs(cheese) do unpacked[key] = value end
local backOut = BrineBarrel.unpack(unpacked, 100)
check("unpack gives the pieces and the poured brine back", #backOut == 3 and near(backOut[3].poured, 1.5) and near(backOut[3].salt, 0.55)
    and BrineBarrel.stage(unpacked) == "Empty" and unpacked.kind == nil)
BrineBarrel.seal(cheese, ledger, 100)
check("sealed under the lid", BrineBarrel.pressed(cheese) and cheese.lid == true and BrineBarrel.drawRefusal(cheese) == "NoStarter")
check("the lid's overlay", World.barrelSprite(cheese, 1) == Tiles.PREFIX .. (Tiles.BARREL_LIDDED + 1))
cheese.stage = "Ready"
local off, stone = BrineBarrel.unseal(cheese)
check("lifted: the board back, no stone", off and stone == false and cheese.lid == nil)
check("pour onto an empty barrel claims it", BrineBarrel.pourRefusal({}, curds) == nil and BrineBarrel.pourRefusal({}) == "Sealed")

-- A put-in kind (as Dairy's limed eggs): no packing or seal, its liquid poured in, pieces straight under it, more liquid
-- on a ready barrel. Its liquid ages on its fluid kind's own ledger.
local liquidLedger = Weather.newLedger(0, { [PROCESS] = function() return 1 end })
local liquid = FluidAgeing.register({ process = "eggLiquid", rate = function() return 1 end, turnHours = 1e6, spoilHours = 1e6,
    fresh = { EggLiquid = "FlatEggLiquid" }, spoiled = { EggLiquid = "FlatEggLiquid" },
    getLedger = function() return liquidLedger end })
local eggs = BrineBarrel.kind({
    id = "eggs", putIn = true, cover = true, getLedger = function() return ledger end, capacity = 4,
    brine = { fluid = "EggLiquid", rotten = "FlatEggLiquid", ageing = liquid, perPiece = 0.5, max = 3, airHours = 10 },
    update = function() end, status = function(barrel) return { stage = BrineBarrel.stage(barrel) } end,
    portionsLeft = function(barrel) return barrel.eggs or 0 end, take = function() return nil end, output = function() end,
    isPortion = function(thing) return thing.fullType == "Mod.Egg" and "egg" or nil end, isFresh = function() return true end,
    putBack = function(barrel)
        if BrineBarrel.putBackRefusal(barrel, true) then return false end
        local brine = barrel.brine
        if BrineBarrel.stage(barrel) == "Brine" then
            BrineBarrel.clear(barrel)
            barrel.kind, barrel.stage, barrel.brine = "eggs", "Ready", brine
        end
        barrel.eggs = (barrel.eggs or 0) + 1
        return true
    end,
})
check("a put-in kind registers without packing fields, packs nothing, salts nothing", eggs.count({}) == 0
    and not eggs.takes(item("Mod.Egg")) and BrineBarrel.kindFor(item("Mod.Egg")) == nil
    and BrineBarrel.saltNeeded({ kind = "eggs", stage = "Ready" }) == 0)
local crock = {}
check("its liquid poured into an empty barrel: a barrel of it, aging on the liquid's own ledger",
    near(BrineBarrel.pourBrine(crock, 1, nil, eggs), 1) and BrineBarrel.stage(crock) == "Brine" and crock.kind == "eggs"
    and crock[FluidAgeing.KEY].process == "eggLiquid")
check("pieces go straight in under it, as far as it covers", eggs.putBack(crock) and eggs.putBack(crock)
    and BrineBarrel.stage(crock) == "Ready" and BrineBarrel.putBackRoom(crock) == 0 and BrineBarrel.putBackRefusal(crock, true) == "Covered")
check("more liquid tops a ready barrel up, the pieces kept", BrineBarrel.topsUpBrine(crock) and BrineBarrel.pourRefusal(crock) == nil
    and near(BrineBarrel.pourBrine(crock, 5), 2) and near(crock.brine, 3) and crock.eggs == 2 and BrineBarrel.pourRefusal(crock) == "Full")
check("room for more once covered", BrineBarrel.putBackRoom(crock) == 2)
-- The cover and the air
check("a kind without cover takes none", BrineBarrel.coverRefusal({ stage = "Ready", kind = "curds" }) == "NoCover"
    and BrineBarrel.coverRefusal({}) == "NoCover")
BrineBarrel.airUpdate(crock, nil, 0)
BrineBarrel.airUpdate(crock, nil, 4)
check("uncovered, its liquid counts the hours in the air", near(BrineBarrel.airLeft(crock), 6) and not crock.brineSpoiled)
check("a plank covers it: shut, nothing in or out, no air counted", BrineBarrel.cover(crock, 4) and BrineBarrel.shutBy(crock) == "CoverOn"
    and BrineBarrel.putBackRefusal(crock, true) == "CoverOn" and BrineBarrel.pourRefusal(crock) == "CoverOn"
    and not BrineBarrel.topsUpBrine(crock) and BrineBarrel.coverRefusal(crock) == "CoverOn")
BrineBarrel.airUpdate(crock, nil, 50)
check("covered 46 hours: still 6 left", near(BrineBarrel.airLeft(crock), 6))
check("uncovered again", BrineBarrel.uncover(crock, 50) and not BrineBarrel.shut(crock) and not BrineBarrel.uncover(crock, 50))
BrineBarrel.airUpdate(crock, nil, 57)
check("6 more hours open: flat, noted at the hour it went", crock.brineSpoiled and near(crock.flatAt, 56)
    and BrineBarrel.putBackRefusal(crock, true) == "Mouldy")
local aired = {}
local old = FluidAgeing.newFluidAge(liquid, liquidLedger, 0, "Basement")
old.air = 200
BrineBarrel.pourBrine(aired, 1, old, eggs)
check("liquid poured into an empty barrel brings its air count", near(aired.air, 200))
BrineBarrel.pourBrine(aired, 1, nil, eggs)
check("fresh liquid freshens it by its share", near(aired.air, 100))
local _, _, drainedAge = BrineBarrel.drainBrine(aired, 1)
check("drained, the liquid takes the barrel's count with it, counted on from its new vessel", near(drainedAge.air, 100)
    and drainedAge.airItem == nil and drainedAge.airAt == nil)
local kept = { stage = "Brine", kind = "eggs", brine = 1, cover = true, place = "Basement" }
BrineBarrel.clear(kept)
check("emptied, the plank stays on", kept.cover == true and BrineBarrel.shut(kept))
check("the cover's look: the round board", World.barrelSprite({ stage = "Ready", kind = "eggs", press = false, cover = true }, 1)
    == Tiles.PREFIX .. (Tiles.BARREL_COVERED + 1))
check("a covered barrel stays where it is", pickUp(barrelObject({ cover = true })) == false)
local covButtons = BrineBarrelUI.buttons({ stage = "Brine", kind = "eggs", brine = 1, cover = true }, {}, function() end)
check("covered: Drain greyed, Uncover", covButtons[1].enabled == false and covButtons[#covButtons].title == "Uncover")
covButtons = BrineBarrelUI.buttons({ stage = "Brine", kind = "eggs", brine = 1, press = false }, { plank = false }, function() end)
check("uncovered with no plank: Cover with a Plank greyed", covButtons[#covButtons].title == "Cover with a Plank"
    and covButtons[#covButtons].enabled == false)
check("a kind that packs never tops up a ready barrel", not BrineBarrel.topsUpBrine({ stage = "Ready", kind = "curds" })
    and BrineBarrel.pourRefusal({ stage = "Ready", kind = "curds" }) == "Sealed")

H.done()
