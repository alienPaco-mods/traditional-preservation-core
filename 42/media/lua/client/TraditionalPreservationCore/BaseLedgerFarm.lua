-- Traditional Preservation core: the crops and animals the player sees go into the Base Ledger (BaseLedger holds them).
-- Within BaseLedger.FARM_SIGHT tiles on the player's floor (a field's edge, a pen's fence), each crop plant and each
-- animal is written down with what vanilla's crop info or animal info would show the player at the skill they have
-- then (user, session 96; 42.22 ISFarmingInfo, ISAnimalUI, IsoAnimal):
--   a plant   always its phase word (the plant's name: Seedling, Young, Almost Ready for Harvest, Ready to harvest,
--             Blooming), dead or rotten, the water word and compost; its pests and how bad from Farming 3 (1 with a
--             magnifying glass in hand); from Farming 6 the hours to harvest, to bloom (its seed) and to rot, by the
--             same steps vanilla grows it (nextGrowing, then timeToGrow a phase)
--   an animal always the hunger and thirst words, health (Healthy or Sickly below Animal Care 5), the udder's word
--             (an animal that can be milked),
--             how many young it has; pregnancy as a word from Animal Care 3, with the month it is about due (user:
--             a farmer knows the month; animal info gives no days); its pen with the troughs' feed and water, which
--             the trough window shows at any level
-- Words are vanilla's own, through its functions where it has them. Written over at most every RESIGHT_HOURS, at once
-- when the player's action ends (BaseLedgerLook).
local BaseLedger = require "TraditionalPreservationCore/BaseLedger"

local BaseLedgerFarm = {}

BaseLedgerFarm.DISEASE_FARMING = 3   -- crop info shows pests from this Farming level
BaseLedgerFarm.MAGNIFIER = 2         -- a magnifying glass in hand counts as this many levels, for pests only
BaseLedgerFarm.TIMES_FARMING = 6     -- and the time to the next phase from this one
BaseLedgerFarm.PREGNANT_CARE = 3     -- animal info shows pregnancy from this Animal Care level (skillLvl > 2)
BaseLedgerFarm.PESTS = { { "aphidLvl", "Farming_Aphid" }, { "mildewLvl", "Farming_Mildew" },
    { "fliesLvl", "Farming_Pest_Flies" }, { "slugsLvl", "Farming_Slugs" } }
BaseLedgerFarm.MONTH_DAYS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }

local function list(javaList)
    local out = {}
    for i = 0, javaList and javaList:size() - 1 or -1 do table.insert(out, javaList:get(i)) end
    return out
end

-- A Java collection's items (a hutch's animals), as AnimalReport reads them.
local function collection(javaCollection)
    if not javaCollection then return {} end
    local copy = ArrayList.new()
    copy:addAll(javaCollection)
    return list(copy)
end

local function hasMagnifier(playerObj)
    for _, item in ipairs({ playerObj:getPrimaryHandItem(), playerObj:getSecondaryHandItem() }) do
        if item and ItemTag and item:hasTag(ItemTag.MAGNIFIER) then return true end
    end
    return false
end

-- A pest's degree as crop info words it.
local function degree(level)
    if level < 10 then return getText("Farming_Light") end
    if level < 30 then return getText("Farming_Moderate") end
    return getText("Farming_Heavy")
end

-- The water word crop info gives (ISFarmingInfo.getWaterLvl, outside its cheat).
function BaseLedgerFarm.waterWord(level)
    if level > 80 then return getText("Farming_Well_watered") end
    if level > 60 then return getText("Farming_Fine") end
    if level > 50 then return getText("Farming_Thirsty") end
    if level > 25 then return getText("Farming_Dry") end
    return getText("Farming_Parched")
end

-- The water word's rank, driest 0 to well watered 4, so a plot can name its driest plant.
function BaseLedgerFarm.waterRank(level)
    if level > 80 then return 4 end
    if level > 60 then return 3 end
    if level > 50 then return 2 end
    if level > 25 then return 1 end
    return 0
end

-- Hours from now until vanilla's growth step for phase step runs (42.22 SFarmingSystem.growPlant,
-- farming_vegetableconf.grow): a step runs at nextGrowing with the plant's nbOfGrow, does that phase's work, sets the
-- next nextGrowing, and adds 1 to nbOfGrow. The step at harvestLevel gives the vegetable, the one at fullGrown the seed
-- (Blooming) and sets rotTime (timeToGrow / 2 when a kind has none) till the next, which rots it; every other step
-- timeToGrow. Times the sandbox's farming speed (factor); a dry or sick plant's extra hours, and vanilla's small random
-- offset, aren't foreseen. Nil once that step has run.
function BaseLedgerFarm.hoursTo(plant, props, step, hoursElapsed, factor)
    local at = plant.nbOfGrow
    if not at or at > step then return nil end
    local hours = math.max((plant.nextGrowing or 0) - hoursElapsed, 0)
    for phase = at, step - 1 do
        local length = phase == props.fullGrown and (props.rotTime or math.floor(props.timeToGrow / 2)) or props.timeToGrow
        hours = hours + length * factor
    end
    return hours
end

-- A plant's sighting from its farming record (the farming system's lua object: state, typeOfSeed, nbOfGrow, nextGrowing,
-- waterLvl, compost, hasSeed, hasVegetable, the pests' levels), the props of its kind and the player's skill.
function BaseLedgerFarm.plantSighting(plant, props, farming, magnifier, hoursElapsed, factor)
    local sighting = { kind = plant.typeOfSeed, name = getText("Farming_" .. tostring(plant.typeOfSeed)), farming = farming }
    if plant.state == "dead" or plant.state == "rotten" then
        sighting.gone = plant.state
        sighting.phase = getText(plant.state == "dead" and "Farming_Dead" or "Farming_Rotten")
        return sighting
    end
    if plant.hasSeed then
        sighting.phase, sighting.stage = getText("Farming_In_bloom"), "bloom"
    elseif plant.hasVegetable then
        sighting.phase, sighting.stage = getText("Farming_Ready_to_harvest"), "ready"
    elseif plant.nbOfGrow == props.harvestLevel then
        sighting.phase, sighting.stage = getText("Farming_Harvest_Soon"), "soon"
    elseif plant.nbOfGrow and plant.nbOfGrow <= 2 then
        sighting.phase, sighting.stage = getText("Farming_Seedling"), "seedling"
    else
        sighting.phase, sighting.stage = getText("Farming_Young"), "young"
    end
    -- Every crop's harvest step is at or before its bloom, so a blooming plant can always be harvested; grain, hops,
    -- flax, hemp, strawberries and tomatoes get both at one step and skip Ready to harvest (ENGINE_NOTES).
    sighting.harvestable = plant.hasVegetable == true
    sighting.water = BaseLedgerFarm.waterWord(plant.waterLvl or 0)
    sighting.waterRank = BaseLedgerFarm.waterRank(plant.waterLvl or 0)
    sighting.thirsty = (plant.waterLvl or 0) <= 60
    sighting.compost = plant.compost == true
    if farming + (magnifier and BaseLedgerFarm.MAGNIFIER or 0) >= BaseLedgerFarm.DISEASE_FARMING then
        sighting.pests = {}
        for _, pest in ipairs(BaseLedgerFarm.PESTS) do
            local level = plant[pest[1]] or 0
            if level > 0 then table.insert(sighting.pests, getText(pest[2]) .. ": " .. degree(level)) end
        end
    end
    if farming >= BaseLedgerFarm.TIMES_FARMING then
        local harvest = props.harvestLevel and not plant.hasVegetable
            and BaseLedgerFarm.hoursTo(plant, props, props.harvestLevel, hoursElapsed, factor) or nil
        local bloom = props.fullGrown and not plant.hasSeed and BaseLedgerFarm.hoursTo(plant, props, props.fullGrown, hoursElapsed, factor) or nil
        local rot = props.fullGrown and BaseLedgerFarm.hoursTo(plant, props, props.fullGrown + 1, hoursElapsed, factor)
        sighting.times = { harvest = harvest, bloom = bloom, rot = rot }
    end
    return sighting
end

-- The month a pregnancy is about due, days from now on the game's calendar (month 0 to 11).
function BaseLedgerFarm.dueMonth(month, day, days)
    local left = days + day
    while left >= BaseLedgerFarm.MONTH_DAYS[month + 1] do
        left = left - BaseLedgerFarm.MONTH_DAYS[month + 1]
        month = (month + 1) % 12
    end
    return month
end

-- The pen an animal stands in: every zone joined to its zone, the one most north-west of them standing for it.
local function penOf(animal)
    local zone = animal:getDZone()
    if not zone and DesignationZoneAnimal then zone = DesignationZoneAnimal.getZoneF(animal:getX(), animal:getY(), animal:getZ()) end
    if not zone then return nil end
    local first = zone
    for _, part in ipairs(list(DesignationZoneAnimal.getAllDZones(nil, zone, nil))) do
        if part:getX() < first:getX() or part:getX() == first:getX() and part:getY() < first:getY() then first = part end
    end
    return first
end

local function penKey(pen)
    return string.format("%s,%d,%d", tostring(pen:getName()), pen:getX(), pen:getY())
end

-- The pen's sighting: its name and corner, the box round every zone joined to it (x1, y1 to x2, y2: a pen counts in a
-- desk's reach when any part of it is, user session 96), its troughs' feed and water.
local function penSighting(pen)
    local feed, water, troughs = 0, 0, 0
    for _, trough in ipairs(list(pen:getTroughsConnected())) do
        troughs = troughs + 1
        feed = feed + trough:getCurrentFeedAmount()
        water = water + trough:getWater()
    end
    local x1, y1, x2, y2 = pen:getX(), pen:getY(), pen:getX(), pen:getY()
    for _, part in ipairs(list(DesignationZoneAnimal.getAllDZones(nil, pen, nil))) do
        x1, y1 = math.min(x1, part:getX()), math.min(y1, part:getY())
        x2, y2 = math.max(x2, part:getX() + part:getW() - 1), math.max(y2, part:getY() + part:getH() - 1)
    end
    return { name = pen:getName(), x = pen:getX(), y = pen:getY(), z = pen:getZ(), x1 = x1, y1 = y1, x2 = x2, y2 = y2,
        troughs = troughs, feed = feed, water = water }
end

-- An animal's sighting, as its animal info would show it at the player's Animal Care (care).
function BaseLedgerFarm.animalSighting(animal, care, month, day)
    local data = animal:getData()
    local adef = animal:getAdef()
    local group = adef and adef:getGroup()
    local hunger, thirst = animal:getHunger(), animal:getThirst()
    local sighting = { x = math.floor(animal:getX()), y = math.floor(animal:getY()), z = math.floor(animal:getZ()),
        name = animal:getFullName(), kind = group and getTextOrNull("IGUI_AnimalType_Global_" .. group) or group or "?",
        type = getTextOrNull("IGUI_AnimalType_" .. animal:getAnimalType()) or animal:getAnimalType(),
        female = animal:isFemale(), young = animal:isBaby(), care = care,
        looks = animal:getAppearanceText(false), health = animal:getHealthText(false, care),
        hungry = hunger >= 0.3, thirsty = thirst >= 0.3, sick = animal:getHealth() < 0.7 or care >= 5 and animal:getHealth() <= 0.8 }
    local babies = animal:getBabies()
    if babies and babies:size() > 0 then sighting.young_count = babies:size() end
    -- Animal info has an Udder line only for an animal that can be milked (its definition's canBeMilked): a sow or a
    -- doe rabbit nursing has an udder but isn't milked (user, session 96).
    if animal:canBeMilked() and animal:hasUdder() and animal:isFemale() and not animal:isBaby() and ISAnimalUI then
        local ok, word = pcall(ISAnimalUI.getUdderText, { animal = animal, skillLvl = care })
        if ok then
            sighting.udder = word
            sighting.milkReady = word == getText("IGUI_Animal_UdderReady") or word == getText("IGUI_Animal_UdderUrgent")
        end
    end
    if care >= BaseLedgerFarm.PREGNANT_CARE and animal:getBabyType() and animal:isFemale() and animal:getEggsPerDay() <= 0
        and data:isPregnant() and ISAnimalUI then
        local ok, word = pcall(ISAnimalUI.getPregnantText, { animal = animal, skillLvl = care })
        if ok and word ~= getText("IGUI_No") then
            sighting.pregnant = word
            local daysLeft = math.max(data:getPregnantPeriod() - data:getPregnancyTime(), 0)
            sighting.dueMonth = BaseLedgerFarm.dueMonth(month, day, daysLeft)
        end
    end
    return sighting
end

-- The farm look round the player (called by BaseLedgerLook within a desk's reach): plants and animals within
-- FARM_SIGHT on their floor, each pen once; what is gone struck out. fresh: write them now however lately they were.
function BaseLedgerFarm.lookAround(playerObj, x, y, z, fresh)
    local radius = BaseLedger.FARM_SIGHT
    local plantTiles, animalIds = {}, {}
    local farming = playerObj:getPerkLevel(Perks.Farming)
    -- The server's farming system where there is one (single player: the plants as they grow, TPC.crops' source);
    -- else the client's, whose records are brought up to date from the plant in the world first (getLuaObjectAt:
    -- updateFromIsoObject), as crop info does (session 96: one Rye of five noted, a blooming field "rotting in 4h").
    local server = SFarmingSystem and SFarmingSystem.instance
    local system = server or CFarmingSystem and CFarmingSystem.instance
    if system and system.system and farming_vegetableconf then
        local magnifier = hasMagnifier(playerObj)
        local factor = calcNextTimeFactor and calcNextTimeFactor() or 1
        local hours = system.hoursElapsed or 0
        for index = 0, system.system:getObjectCount() - 1 do
            local globalObject = system.system:getObjectByIndex(index)
            local px, py, pz = globalObject:getX(), globalObject:getY(), globalObject:getZ()
            local inSight = pz == z and math.abs(px - x) <= radius and math.abs(py - y) <= radius
            local plant = inSight and (server and globalObject:getModData() or system:getLuaObjectAt(px, py, pz)) or nil
            local props = plant and farming_vegetableconf.props[plant.typeOfSeed]
            if props and plant.state ~= "harvested" and plant.state ~= "destroyed" and plant.state ~= "plow" then
                local tile = BaseLedger.tile(px, py, pz)
                plantTiles[tile] = true
                if BaseLedger.plantDue(px, py, pz, fresh) then
                    BaseLedger.seePlant(px, py, pz,
                        BaseLedgerFarm.plantSighting(plant, props, farming, magnifier, hours, factor))
                end
            end
        end
    end
    local care = playerObj:getPerkLevel(Perks.Husbandry)
    local gameTime = getGameTime()
    local pens = {}
    local function see(animal, pen)
        local id = tostring(animal:getAnimalID())
        animalIds[id] = true
        if BaseLedger.animalDue(id, fresh) then
            local sighting = BaseLedgerFarm.animalSighting(animal, care, gameTime:getMonth(), gameTime:getDay())
            -- An animal just loaded hasn't found its pen yet, nor have pens at the loaded edge (session 96: a Ranch
            -- of rabbits read "Outside a pen"): no pen now keeps the one it had.
            local before = BaseLedger.kept().animals[id]
            sighting.pen = pen and penKey(pen) or before and before.pen or nil
            BaseLedger.seeAnimal(id, sighting)
        end
    end
    for _, animal in ipairs(list(getCell():getAnimals())) do
        if math.floor(animal:getZ()) == z and math.abs(animal:getX() - x) <= radius and math.abs(animal:getY() - y) <= radius then
            local pen = penOf(animal)
            if pen then pens[penKey(pen)] = pen end
            see(animal, pen)
        end
    end
    -- A pen in sight: its troughs, and the animals in its hutches (out of sight, but in the pen).
    for key, pen in pairs(pens) do
        BaseLedger.seePen(key, penSighting(pen))
        for _, hutch in ipairs(list(pen:getHutchsConnected())) do
            for _, animal in ipairs(collection(hutch:getAnimalInside():values())) do see(animal, pen) end
        end
    end
    BaseLedger.strikeOutFarm(x, y, z, radius, plantTiles, animalIds)
end

return BaseLedgerFarm
