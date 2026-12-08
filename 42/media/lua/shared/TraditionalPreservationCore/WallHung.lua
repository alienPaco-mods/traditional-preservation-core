-- Traditional Preservation core: a tile hung on a wall (Yeast's Fermenting Shelf) goes above whatever stands on the
-- floor under it: a cask, a vessel, a crate (user, session 93). Vanilla refuses that both ways: building, the entity's
-- needToBeAgainstWall test fails on any other built object on the square and its collision test on anything solid
-- (ISBuildIsoEntity:isValidPerSquare); putting down, a WallObject refuses a BlocksPlacement object not marked IsLow
-- (ISMoveableSpriteProps:canPlaceMoveableInternal). So such a tile's entity drops needToBeAgainstWall and takes
-- OnIsValid = TraditionalPreservationCore.wallHungFits, and its sprites go to Placement.wallHung for putting down:
-- both ask WallHung.fits, the wall it faces away from there and no other wall object hung at its height on that wall.
local Doors = require "TraditionalPreservationCore/Doors"

local WallHung = {}

-- Where a tile facing that way hangs: the square whose edge holds its wall (a step from its own: a tile facing N
-- hangs on the wall south of it, the north edge of the square below) and that edge.
WallHung.WALL = { S = { 0, 0, "N" }, E = { 0, 0, "W" }, N = { 0, 1, "N" }, W = { 1, 0, "W" } }

-- The tile's facing ("S", "E", "N", "W"), from its sprite's Facing property; nil for a sprite without one.
function WallHung.facingOf(spriteName)
    local sprite = spriteName and getSprite(spriteName)
    local props = sprite and sprite:getProperties()
    return props and props:has("Facing") and props:get("Facing") or nil
end

-- A wall on that edge of square, as vanilla's build test reads it: an object with WallNW, or WallN / WallW.
function WallHung.hasWall(square, edge)
    local isoObjects = square and square:getObjects()
    for i = 0, isoObjects and isoObjects:size() - 1 or -1 do
        local props = isoObjects:get(i):getProperties()
        if props and (props:has(IsoPropertyType.WALL_NW)
            or (edge == "N" and props:has(IsoPropertyType.WALL_N)) or (edge == "W" and props:has(IsoPropertyType.WALL_W))) then
            return true
        end
    end
    return false
end

-- Another wall object on square facing that way and hanging where this one would (vanilla's rule for WallObjects:
-- one marked neither high nor low takes the whole wall; a high one takes the high place, which this tile wants).
function WallHung.wallTaken(square, facing)
    local isoObjects = square:getObjects()
    for i = 0, isoObjects:size() - 1 do
        local sprite = isoObjects:get(i):getSprite()
        local props = sprite and sprite:getProperties()
        if props and props:has("MoveType") and props:get("MoveType") == "WallObject"
            and props:has("Facing") and props:get("Facing") == facing and not props:has("IsLow") then
            return true
        end
    end
    return false
end

-- Whether a wall-hung tile (by its sprite name) may go on square: a floor under it, no vehicle in the way, its wall
-- there, that place on the wall free, and TP Core's door rule (Doors.fits). What stands on the floor doesn't count.
function WallHung.fits(square, spriteName)
    local facing = WallHung.facingOf(spriteName)
    local wall = facing and WallHung.WALL[facing]
    if not square or not wall or not square:getFloor() or square:isVehicleIntersecting() then return false end
    local wallSquare = getCell():getGridSquare(square:getX() + wall[1], square:getY() + wall[2], square:getZ())
    if not WallHung.hasWall(wallSquare, wall[3]) or WallHung.wallTaken(square, facing) then return false end
    return Doors.fits(square, spriteName)
end

TraditionalPreservationCore = TraditionalPreservationCore or {}

-- An entity's SpriteConfig OnIsValid for a wall-hung tile (no needToBeAgainstWall): WallHung.fits, with vanilla's
-- collision test off, so it builds above what stands on the floor.
function TraditionalPreservationCore.wallHungFits(params)
    params.testCollisions = false
    local name = params.tileInfo and params.tileInfo:getSpriteName()
    return WallHung.fits(params.square, name)
end

return WallHung
