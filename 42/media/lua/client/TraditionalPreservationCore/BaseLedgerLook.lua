-- Traditional Preservation core: what the player sees goes into the Base Ledger (BaseLedger holds the sightings).
-- Every game minute the tiles within BaseLedger.SIGHT of the player on their floor are looked over: a desk there is
-- noted (or struck out when gone), and within a desk's reach each station is written down as its Info window shows
-- it (StationReport), the food on the floor and the fluid in placed containers (an Amphora, a bucket) with how long
-- each keeps there, and each container passed is listed as one to look in. A container's food is written down when
-- the inventory windows show it (opened, or vanilla's loot reach beside it), and a station's when its right-click
-- menu opens (its Info window opens from there). A generator in sight is written down too
-- (BaseLedgerLook.seeGenerator): its fuel, condition and draw, and a Fuel Barrel's litres on it. What the player
-- changes is noted as left, not as found (user, session 96: two cultures fed still read hungry): when one of their
-- actions ends (a walk aside), the stations and floors in sight are written again at once, whatever RESIGHT_HOURS; and
-- a station's Info window writes it on closing.
local UI = require "TraditionalPreservationCore/UI"
local BaseLedger = require "TraditionalPreservationCore/BaseLedger"
local StationReport = require "TraditionalPreservationCore/StationReport"
local InfoWindow = require "TraditionalPreservationCore/InfoWindow"
local BaseLedgerFarm = require "TraditionalPreservationCore/BaseLedgerFarm"
local KeepingTooltip = require "TraditionalPreservationCore/KeepingTooltip"
local FluidAgeing = require "TraditionalPreservationCore/FluidAgeing"
local Container = require "TraditionalPreservationCore/Container"
local Tiles = require "TraditionalPreservationCore/Tiles"

local BaseLedgerLook = {}

BaseLedgerLook.BASEMENT = "Basement"   -- the place the storage forecast reads (Weather.PLACES)

local DESKS = {}
for _, name in ipairs(Tiles.LEDGERS) do DESKS[name] = true end

local function isDesk(isoObject)
    local sprite = isoObject:getSprite()
    return sprite ~= nil and DESKS[sprite:getName()] == true
end

local function roomOf(square)
    local room = square and square:getRoom()
    return room and room:getName() or nil
end

local function now()
    return getGameTime():getWorldAgeHours()
end

-- Packed boxes counted as the food they hold (a mod's, BaseLedgerLook.countPacked): box full type -> { fullType, count }.
local PACKED = {}

-- A packed box of count of a food that never spoils (Salt's Box of Salt Bags: 5 Bag of Salt) is noted as that many of
-- it, from a stand-in: a sealed box's food is new, so only food that keeps for good belongs here.
function BaseLedgerLook.countPacked(boxFullType, foodFullType, count)
    PACKED[boxFullType] = { fullType = foodFullType, count = count }
end

local standIns = {}
local function standIn(fullType)
    standIns[fullType] = standIns[fullType] or instanceItem(fullType)
    return standIns[fullType]
end

-- Food, a packed box of it, and a fluid that goes off (milk, kefir, wort: not water or fuel).
local function isKept(item)
    if instanceof(item, "Food") or PACKED[item:getFullType()] then return true end
    local fluid = Container.of(item)   -- a bucket on the floor: its world item's
    return fluid ~= nil and not fluid:isEmpty() and FluidAgeing.fluidKindIn(fluid) ~= nil
end

-- What a list of items holds as the ledger's food rows, one a name: how many, the kcal, and when the soonest of them
-- goes stale and rots where it is (KeepingTooltip.forecastOf: TP's keeping by place, a fluid's, else vanilla's clock),
-- in world hours. A food that doesn't age where it is (frozen, a freezer) is notAgeing; one that never spoils
-- (fats) keepsForever. baseStaleDays and baseRottenDays: its days left at its own script pace from its age, wherever
-- it is (as TPC.inventory's 1x), and basementStaleDays and basementRottenDays its keeper's days in a basement
-- (KeepingTooltip.forecastAt; nil for food on vanilla's clock, which a basement doesn't slow), for the window's
-- storage forecast.
function BaseLedgerLook.foodsIn(items)
    local rows, order, hours = {}, {}, now()
    local rotSpeed = FluidAgeing.foodRotSpeed()
    for _, item in ipairs(items) do
        local name = item:getDisplayName()
        local food = instanceof(item, "Food")
        local row = rows[name]
        if not row then
            row = { name = name, count = 0, kcal = 0 }
            rows[name] = row
            table.insert(order, row)
        end
        row.count = row.count + 1
        if food then row.kcal = row.kcal + item:getCalories() end
        local forecast = not (food and item:isRotten()) and KeepingTooltip.forecastOf(item) or nil
        if food and item:isRotten() then
            row.rotten = true
        elseif not forecast then
            if food then row.keepsForever = true end
        else
            row.place = row.place or forecast.place
            if forecast.stale == nil or forecast.staleNow then row.staleNow = true end
            if forecast.stale == math.huge and forecast.rotten == math.huge then row.notAgeing = true end
            if forecast.stale and forecast.stale < math.huge then
                row.staleAt = math.min(row.staleAt or math.huge, hours + forecast.stale * 24)
            end
            if forecast.rotten and forecast.rotten < math.huge then
                row.rottenAt = math.min(row.rottenAt or math.huge, hours + forecast.rotten * 24)
            end
        end
        local basement = forecast and not forecast.staleNow and KeepingTooltip.forecastAt(item, BaseLedgerLook.BASEMENT) or nil
        if basement and basement.rotten then
            if basement.stale and basement.stale < math.huge then
                row.basementStaleDays = math.min(row.basementStaleDays or math.huge, basement.stale)
            end
            if basement.rotten < math.huge then
                row.basementRottenDays = math.min(row.basementRottenDays or math.huge, basement.rotten)
            end
        end
        if food and rotSpeed > 0 and not item:isRotten() then
            local age = item:getAge()
            if age < item:getOffAge() then
                row.baseStaleDays = math.min(row.baseStaleDays or math.huge, (item:getOffAge() - age) / rotSpeed)
            end
            row.baseRottenDays = math.min(row.baseRottenDays or math.huge, math.max(item:getOffAgeMax() - age, 0) / rotSpeed)
        end
    end
    return order
end

-- Every item of a container that keeps or goes off, bags inside included; a packed box as the food it holds.
local function keptItems(container, into)
    local items = container:getAllEvalRecurse(isKept)
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        local packed = PACKED[item:getFullType()]
        if packed then
            local food = standIn(packed.fullType)
            for _ = 1, food and packed.count or 0 do table.insert(into, food) end
        else
            table.insert(into, item)
        end
    end
    return into
end

local holderName = UI.holderName

-- A container's name as the loot window gives it: the name a player gave it (vanilla's Rename), else its type's title
-- ("Crate", "Fridge"), else its object's. Returns the name and true when the player named it.
function BaseLedgerLook.containerName(container, isoObject)
    local custom = container and container.getCustomName and container:getCustomName()
    if custom and custom ~= "" then return custom, true end
    local title = container and container.getType and getTextOrNull("IGUI_ContainerTitle_" .. tostring(container:getType()))
    if not title and container and container.getDisplayType then
        title = getTextOrNull("IGUI_ContainerTitle_" .. tostring(container:getDisplayType()))
    end
    return title or holderName(isoObject), false
end

-- A station written down as its window shows it now.
function BaseLedgerLook.seeStation(playerObj, station, class)
    local square = station:getSquare()
    if not square then return end
    local lines, window = StationReport.linesOf(class, playerObj, station)
    local holds = window and window.reportHolds
    BaseLedger.seeStation(square:getX(), square:getY(), square:getZ(), {
        title = window and window.title or class.Type, room = roomOf(square), icon = window and window.reportIcon or nil,
        band = window and window.reportBand or nil, lines = lines, times = window and window.reportTimes or nil,
        note = holds and holds[1] or nil })
end

-- A generator written down: on or off, its tank, condition and fuel an hour, and the fluid container on it (a Fuel
-- Barrel's, which keeps the tank topped up), read through vanilla's FluidContainer so no barrel mod is needed.
function BaseLedgerLook.seeGenerator(generator)
    local square = generator:getSquare()
    if not square then return end
    local ok, container = pcall(Container.of, generator)
    local barrel = ok and container and { litres = container:getAmount(), capacity = container:getCapacity() } or nil
    BaseLedger.seeGenerator(square:getX(), square:getY(), square:getZ(), {
        on = generator:isActivated(), fuel = generator:getFuel(), maxFuel = generator:getMaxFuel(),
        condition = generator:getCondition(), perHour = generator:getTotalPowerUsing(), barrel = barrel })
end

-- What stands on a square's floor: the food on it, and the fluid in a placed container (not a station's). One store,
-- or nil when there is none.
local function placedOn(square)
    local items, fluids = {}, {}
    local onFloor = square:getWorldObjects()
    for i = 0, onFloor:size() - 1 do
        local item = onFloor:get(i):getItem()
        if item and isKept(item) then table.insert(items, item) end
        if item and instanceof(item, "InventoryContainer") then keptItems(item:getInventory(), items) end
    end
    local isoObjects = square:getObjects()
    for i = 0, isoObjects:size() - 1 do
        local isoObject = isoObjects:get(i)
        if not instanceof(isoObject, "IsoWorldInventoryObject") and not StationReport.stationOf(isoObject) then
            local ok, container = pcall(Container.of, isoObject)
            local forecast = ok and container and FluidAgeing.fluidKindIn(container) and KeepingTooltip.fluidForecastOf(isoObject)
            if forecast then
                local fluid = container:getPrimaryFluid()
                table.insert(fluids, { name = string.format("%s, %.1f L (%s)", fluid and fluid:getTranslatedName() or "Fluid",
                    container:getAmount(), holderName(isoObject)), count = 1, kcal = 0, place = forecast.place,
                    staleNow = forecast.staleNow or nil,
                    staleAt = forecast.stale and forecast.stale < math.huge and now() + forecast.stale * 24 or nil,
                    rottenAt = forecast.rotten and forecast.rotten < math.huge and now() + forecast.rotten * 24 or nil,
                    notAgeing = forecast.stale == math.huge and forecast.rotten == math.huge or nil })
            end
        end
    end
    if #items == 0 and #fluids == 0 then return nil end
    local foods = BaseLedgerLook.foodsIn(items)
    for _, fluid in ipairs(fluids) do table.insert(foods, fluid) end
    return foods
end

-- The look round a player: desks, stations, what is placed and the containers passed; within a desk's reach also the
-- crops and animals (BaseLedgerFarm). fresh: write the stations and
-- floors in sight now, however lately they were (an action of the player's just ended).
-- Composters aren't stores: one written down before they were left out is struck out wherever its square is loaded,
-- not only within sight (the containers on its tile; food left on its floor stays).
local function strikeOutComposters(cell)
    local stores = BaseLedger.kept().stores
    for tile, sighting in pairs(stores) do
        local square = tile == BaseLedger.tile(sighting.x, sighting.y, sighting.z) and cell:getGridSquare(sighting.x, sighting.y, sighting.z)
        local objects = square and square:getObjects()
        for i = 0, objects and objects:size() - 1 or -1 do
            if instanceof(objects:get(i), "IsoCompost") then
                stores[tile] = nil
                break
            end
        end
    end
end

function BaseLedgerLook.lookAround(playerObj, fresh)
    local square = playerObj:getSquare()
    if not square then return end
    local cell, radius = getCell(), BaseLedger.SIGHT
    local x, y, z = square:getX(), square:getY(), square:getZ()
    local desks, found, squares = {}, {}, {}
    for dx = -radius, radius do
        for dy = -radius, radius do
            local there = cell:getGridSquare(x + dx, y + dy, z)
            local isoObjects = there and there:getObjects()
            if there then table.insert(squares, there) end
            for i = 0, isoObjects and isoObjects:size() - 1 or -1 do
                local isoObject = isoObjects:get(i)
                if isDesk(isoObject) then
                    desks[BaseLedger.tile(x + dx, y + dy, z)] = { x = x + dx, y = y + dy }
                else
                    table.insert(found, { square = there, isoObject = isoObject })
                end
            end
        end
    end
    -- The desks first: one built, or picked up, this minute counts at once.
    for tile, desk in pairs(BaseLedger.kept().desks) do
        if desk.z == z and math.abs(desk.x - x) <= radius and math.abs(desk.y - y) <= radius and not desks[tile] then
            BaseLedger.removeDesk(desk.x, desk.y, desk.z)
        end
    end
    for _, desk in pairs(desks) do BaseLedger.addDesk(desk.x, desk.y, z) end
    if not BaseLedger.deskReaching(x, y) then return end
    local farmed, failure = pcall(BaseLedgerFarm.lookAround, playerObj, x, y, z, fresh)
    if not farmed then print("Base Ledger: couldn't look at the crops and animals: " .. tostring(failure)) end
    local stations, stores, generators = {}, {}, {}
    for _, one in ipairs(found) do
        local station, class = StationReport.stationOf(one.isoObject)
        local stationSquare = station and station:getSquare()
        if instanceof(one.isoObject, "IsoGenerator") then
            local there = one.square
            local tx, ty = there:getX(), there:getY()
            generators[BaseLedger.tile(tx, ty, z)] = true
            if fresh or BaseLedger.generatorDue(tx, ty, z) then BaseLedgerLook.seeGenerator(one.isoObject) end
        elseif stationSquare then
            local sx, sy, sz = stationSquare:getX(), stationSquare:getY(), stationSquare:getZ()
            local tile = BaseLedger.tile(sx, sy, sz)
            if not stations[tile] then
                stations[tile] = true
                if fresh or BaseLedger.stationDue(sx, sy, sz) then BaseLedgerLook.seeStation(playerObj, station, class) end
            end
        elseif not station and one.isoObject:getContainerCount() > 0 and not instanceof(one.isoObject, "IsoCompost") then
            local there = one.square
            stores[BaseLedger.tile(there:getX(), there:getY(), z)] = true
            local name, named = BaseLedgerLook.containerName(one.isoObject.getContainer and one.isoObject:getContainer(), one.isoObject)
            BaseLedger.findStore(there:getX(), there:getY(), z, name, roomOf(there), named)
        end
    end
    for _, there in ipairs(squares) do
        local foods = placedOn(there)
        if foods then
            local tx, ty = there:getX(), there:getY()
            stores[BaseLedger.tile(tx, ty, z, BaseLedger.STORE_PLACED)] = true
            if fresh or BaseLedger.storeDue(tx, ty, z, BaseLedger.STORE_PLACED) then
                BaseLedger.seeStore(tx, ty, z, BaseLedger.STORE_PLACED, { name = "Floor", room = roomOf(there), foods = foods })
            end
        end
    end
    BaseLedger.strikeOut(x, y, z, radius, stations, stores, generators)
    strikeOutComposters(cell)
end

-- A world container the inventory windows show: on a placed object (a crate, a fridge, a counter), not a station, a
-- vehicle, a bag, the floor or a composter (what rots in it isn't stores).
local function placedHolder(container)
    local parent = container and container:getParent()
    if not parent or not instanceof(parent, "IsoObject") or instanceof(parent, "IsoGameCharacter")
        or instanceof(parent, "IsoWorldInventoryObject") or instanceof(parent, "BaseVehicle") then return nil end
    if not parent:getSquare() or StationReport.stationOf(parent) or instanceof(parent, "IsoCompost") then return nil end
    return parent
end

-- The containers the inventory windows show, written down by their tile: every container on the tile together (a
-- fridge's two, a counter's).
function BaseLedgerLook.lookIn(containers)
    local byTile, order = {}, {}
    for _, container in ipairs(containers) do
        local holder = placedHolder(container)
        local square = holder and holder:getSquare()
        if square and BaseLedger.deskReaching(square:getX(), square:getY()) then
            local tile = BaseLedger.tile(square:getX(), square:getY(), square:getZ())
            local seen = byTile[tile]
            if not seen then
                local name, named = BaseLedgerLook.containerName(container, holder)
                seen = { square = square, name = name, named = named or nil, items = {} }
                byTile[tile] = seen
                table.insert(order, seen)
            end
            keptItems(container, seen.items)
        end
    end
    for _, seen in ipairs(order) do
        local square = seen.square
        BaseLedger.seeStore(square:getX(), square:getY(), square:getZ(), nil,
            { name = seen.name, named = seen.named, room = roomOf(square), foods = BaseLedgerLook.foodsIn(seen.items) })
    end
end

local function onLootRefresh(page, reason)
    if reason ~= "end" or page.onCharacter then return end
    local containers = {}
    for _, button in ipairs(page.backpacks or {}) do
        if button.inventory then table.insert(containers, button.inventory) end
    end
    local ok, failure = pcall(BaseLedgerLook.lookIn, containers)
    if not ok then print("Base Ledger: couldn't note the containers: " .. tostring(failure)) end
end

local function onWorldMenu(playerIndex, _, worldobjects, test)
    if test then return end
    local playerObj = getSpecificPlayer(playerIndex)
    local done = {}
    for _, isoObject in ipairs(worldobjects or {}) do
        local station, class = StationReport.stationOf(isoObject)
        local square = station and station:getSquare()
        if square and not done[station] and BaseLedger.deskReaching(square:getX(), square:getY()) then
            done[station] = true
            pcall(BaseLedgerLook.seeStation, playerObj, station, class)
        end
    end
end

-- An action of the player's ended: what it changed round them is written down at once. Walks change nothing.
BaseLedgerLook.WALKS = { ISWalkToTimedAction = true, ISPathFindAction = true }
local lastAction = false

function BaseLedgerLook.actionWatch(playerObj)
    local queues = ISTimedActionQueue and ISTimedActionQueue.queues
    local queue = queues and queues[playerObj]
    local current = queue and queue.current or false
    if current == lastAction then return end
    local ended = lastAction
    lastAction = current
    if not ended or BaseLedgerLook.WALKS[ended.Type] then return end
    local ok, failure = pcall(BaseLedgerLook.lookAround, playerObj, true)
    if not ok then print("Base Ledger: couldn't look round after an action: " .. tostring(failure)) end
end

local function onPlayerUpdate(playerObj)
    if playerObj ~= getPlayer() or playerObj:isDead() then return end
    BaseLedgerLook.actionWatch(playerObj)
end

-- A station's Info window closing: the station is written as the player left it.
function BaseLedgerLook.windowClosed(window)
    local station = window.station
    local square = station and station:getSquare()
    if not square or not BaseLedger.deskReaching(square:getX(), square:getY()) then return end
    local found, class = StationReport.stationOf(station)
    if found then BaseLedgerLook.seeStation(window.playerObj, found, class) end
end

local function everyMinute()
    local playerObj = getPlayer()
    if not playerObj or playerObj:isDead() then return end
    local ok, failure = pcall(BaseLedgerLook.lookAround, playerObj)
    if not ok then print("Base Ledger: couldn't look round: " .. tostring(failure)) end
end

if Events then
    Events.EveryOneMinute.Add(everyMinute)
    Events.OnRefreshInventoryWindowContainers.Add(onLootRefresh)
    Events.OnFillWorldObjectContextMenu.Add(onWorldMenu)
    Events.OnPlayerUpdate.Add(onPlayerUpdate)
end
InfoWindow.onClose(BaseLedgerLook.windowClosed)

return BaseLedgerLook
