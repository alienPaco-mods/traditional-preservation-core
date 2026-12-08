-- Checks a wall-hung tile (WallHung.lua): it goes on a wall above a cask or a crate, as vanilla's tests wouldn't let
-- it, but needs its wall, a free place on it and the door rule. Run from TraditionalPreservationCore: luajit tests/test_wall_hung.lua
local H = dofile("tests/harness.lua")
local check = H.check
package.path = "42/media/lua/shared/?.lua;" .. package.path
IsoFlagType = { collideN = "collideN", WallN = "WallN", WallNW = "WallNW", collideW = "collideW", WallW = "WallW",
    solid = "solid", solidtrans = "solidtrans" }
IsoPropertyType = { WALL_N = "WallN", WALL_W = "WallW", WALL_NW = "WallNW" }

-- Sprites by name, each its properties; a property set as true has no value.
local sprites = {}
local function sprite(name, props)
    local s = { name = name, props = props }
    function s:getName() return self.name end
    function s:getProperties()
        local p = self.props
        return { has = function(_, key) return p[key] ~= nil end, get = function(_, key) return p[key] end }
    end
    sprites[name] = s
    return name
end
function getSprite(name) return sprites[name] end

-- A tiny map: squares by "x,y", each with the sprites standing on it.
local grid = {}
local function square(x, y, names, more)
    local s = { x = x, y = y, names = names or {}, floor = not (more and more.noFloor), vehicle = more and more.vehicle }
    function s:getX() return self.x end
    function s:getY() return self.y end
    function s:getZ() return 0 end
    function s:getFloor() return self.floor end
    function s:isVehicleIntersecting() return self.vehicle == true end
    function s:getProperties() return { has = function() return false end } end
    function s:getObjects()
        local objects = {}
        for i, name in ipairs(self.names) do
            local spr = sprites[name]
            objects[i] = { getSprite = function() return spr end, getProperties = function() return spr:getProperties() end }
        end
        return { size = function() return #objects end, get = function(_, i) return objects[i + 1] end }
    end
    grid[x .. "," .. y] = s
    return s
end
function getCell() return { getGridSquare = function(_, x, y) return grid[x .. "," .. y] end } end

local WallHung = require "TraditionalPreservationCore/WallHung"

local shelfS = sprite("shelf_S", { Facing = "S", MoveType = "WallObject", IsHigh = true })
local shelfE = sprite("shelf_E", { Facing = "E", MoveType = "WallObject", IsHigh = true })
local shelfN = sprite("shelf_N", { Facing = "N", MoveType = "WallObject", IsHigh = true })
local wallN = sprite("wall_n", { WallN = true })
local wallW = sprite("wall_w", { WallW = true })
local corner = sprite("wall_nw", { WallNW = true })
local cask = sprite("cask", { BlocksPlacement = true, solidtrans = true })
local mirror = sprite("mirror_S", { Facing = "S", MoveType = "WallObject" })
local lowShelf = sprite("low_S", { Facing = "S", MoveType = "WallObject", IsLow = true })
local highShelf = sprite("high_S", { Facing = "S", MoveType = "WallObject", IsHigh = true })

check("its facing comes from the sprite", WallHung.facingOf(shelfS) == "S" and WallHung.facingOf(cask) == nil
    and WallHung.facingOf(nil) == nil)
check("on a north wall facing S: it fits", WallHung.fits(square(0, 0, { wallN }), shelfS))
check("above a cask (user, session 93): it fits", WallHung.fits(square(1, 0, { wallN, cask }), shelfS))
check("no wall: refused", not WallHung.fits(square(2, 0, { cask }), shelfS))
check("a wall on the other edge: refused", not WallHung.fits(square(3, 0, { wallW }), shelfS)
    and WallHung.fits(grid["3,0"], shelfE))
check("a corner holds both", WallHung.fits(square(4, 0, { corner }), shelfS) and WallHung.fits(grid["4,0"], shelfE))
square(5, 1, { wallN })
check("facing N it hangs on the wall south of it, the square below's north edge", WallHung.fits(square(5, 0), shelfN)
    and not WallHung.fits(square(6, 0, { wallN }), shelfN))
check("another shelf already high on that wall: refused", not WallHung.fits(square(7, 0, { wallN, highShelf }), shelfS))
check("a wall object marked neither high nor low takes the whole wall", not WallHung.fits(square(8, 0, { wallN, mirror }), shelfS))
check("a low one leaves room above it", WallHung.fits(square(9, 0, { wallN, lowShelf }), shelfS))
check("a high one on another wall of the square doesn't count", WallHung.fits(square(10, 0, { corner, highShelf }), shelfE))
check("no floor, or a vehicle in the way: refused", not WallHung.fits(square(11, 0, { wallN }, { noFloor = true }), shelfS)
    and not WallHung.fits(square(12, 0, { wallN }, { vehicle = true }), shelfS))
check("no square, or a sprite with no facing: refused", not WallHung.fits(nil, shelfS)
    and not WallHung.fits(square(13, 0, { wallN }), cask))

-- The build menu's check: vanilla's collision test switched off, the same rule.
local function params(sq, name) return { square = sq, testCollisions = true, tileInfo = { getSpriteName = function() return name end } } end
local over = params(grid["1,0"], shelfS)
check("the build ghost goes above the cask, with vanilla's collision test off",
    TraditionalPreservationCore.wallHungFits(over) and over.testCollisions == false)
check("and is refused where the rule refuses", not TraditionalPreservationCore.wallHungFits(params(grid["2,0"], shelfS)))

H.done()
