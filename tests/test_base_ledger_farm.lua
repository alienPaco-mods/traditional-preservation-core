-- Checks the Base Ledger's crops and animals (BaseLedgerFarm) on stand-ins for the farming system and the animals:
-- what a plant's sighting holds at each Farming level (phase and water always, pests from 3 or 1 with a magnifier,
-- times from 6, by vanilla's growth steps), an animal's at each Animal Care level (pregnancy from 3, with its due
-- month), pens with their troughs and the animals in their hutches, sight on the player's floor only, and what is
-- gone struck out.
-- Run from TraditionalPreservationCore: luajit tests/test_base_ledger_farm.lua
local H = dofile("tests/harness.lua")
local check, near = H.check, H.near
package.path = "42/media/lua/shared/?.lua;42/media/lua/client/?.lua;" .. package.path
H.installClock(100)
H.installModData()
H.installGetText()
H.installEvents()
-- Vanilla's own words (42.22 Translate/EN), which the game has loaded and the harness doesn't.
for key, text in pairs({ Farming_Potatoes = "Potatoes", Farming_Young = "Young", Farming_Seedling = "Seedling",
    Farming_Harvest_Soon = "Almost Ready for Harvest", Farming_Ready_to_harvest = "Ready to harvest", Farming_In_bloom = "Blooming",
    Farming_Dead = "Dead", Farming_Rotten = "Rotten", Farming_Well_watered = "Well watered", Farming_Fine = "Fine",
    Farming_Thirsty = "Thirsty", Farming_Dry = "Dry", Farming_Parched = "Parched", Farming_Aphid = "Aphids",
    Farming_Mildew = "Mildew", Farming_Pest_Flies = "Pest Flies", Farming_Slugs = "Slugs and Snails", Farming_Light = "Light",
    Farming_Moderate = "Moderate", Farming_Heavy = "Heavy", IGUI_No = "No", IGUI_Animal_UdderReady = "Ready for milking",
    IGUI_Animal_UdderUrgent = "Needs to be milked", IGUI_AnimalType_Global_cow = "Cows", IGUI_AnimalType_cow = "Cow" }) do
    H.texts[key] = text
end
function getTextOrNull(key) return H.texts[key] end

local BaseLedger = require "TraditionalPreservationCore/BaseLedger"
local Farm = require "TraditionalPreservationCore/BaseLedgerFarm"

-- Plants
local props = { harvestLevel = 5, fullGrown = 6, timeToGrow = 100 }
local plant = { typeOfSeed = "Potatoes", state = "seeded", nbOfGrow = 3, nextGrowing = 130, waterLvl = 55, compost = true,
    hasSeed = false, hasVegetable = false, aphidLvl = 12, mildewLvl = 0, fliesLvl = 0, slugsLvl = 0 }
local seen = Farm.plantSighting(plant, props, 0, false, 100, 1)
check("Farming 0: the phase word, water and compost; no pests, no times", seen.phase == "Young" and seen.water == "Thirsty"
    and seen.thirsty and seen.compost and seen.pests == nil and seen.times == nil and seen.name == H.texts.Farming_Potatoes)
seen = Farm.plantSighting(plant, props, 1, true, 100, 1)
check("Farming 1 with a magnifying glass: pests and how bad", seen.pests and seen.pests[1] == "Aphids: Moderate" and seen.times == nil)
seen = Farm.plantSighting(plant, props, 6, false, 100, 1)
-- nbOfGrow 3, its step in 30 h: steps 3 and 4 of 100 h each run before the step at 5 (the harvest); 6 blooms, then
-- rotTime (timeToGrow / 2: 50) till the rot.
check("Farming 6: hours to harvest, bloom and rot by vanilla's steps", near(seen.times.harvest, 30 + 200)
    and near(seen.times.bloom, 30 + 300) and near(seen.times.rot, 30 + 300 + 50))
check("the sandbox's farming speed scales the later phases", near(Farm.plantSighting(plant, props, 6, false, 100, 2).times.rot, 30 + 700))
props.rotTime = 248
check("a kind's own rotTime after blooming", near(Farm.plantSighting(plant, props, 6, false, 100, 1).times.rot, 30 + 300 + 248))
props.rotTime = nil
plant.nbOfGrow, plant.hasVegetable = 5, true
check("a plant at its harvest: Ready to harvest, no harvest time", Farm.plantSighting(plant, props, 6, false, 100, 1).phase
    == "Ready to harvest" and Farm.plantSighting(plant, props, 6, false, 100, 1).times.harvest == nil)
plant.nbOfGrow, plant.hasVegetable, plant.hasSeed, plant.nextGrowing = 7, true, true, 100 + 216
seen = Farm.plantSighting(plant, props, 6, false, 100, 1)
check("just bloomed (the step at fullGrown ran, nbOfGrow 7): rots at its nextGrowing, days off, no bloom or harvest time",
    seen.phase == "Blooming" and seen.stage == "bloom" and near(seen.times.rot, 216) and seen.times.bloom == nil
    and seen.times.harvest == nil)
check("dead and rotten say so", Farm.plantSighting({ typeOfSeed = "Potatoes", state = "rotten" }, props, 0, false, 0, 1).phase == "Rotten")
check("water words as crop info", Farm.waterWord(90) == "Well watered" and Farm.waterWord(70) == "Fine" and Farm.waterWord(10) == "Parched")

-- Pregnancy's due month
check("due month on the calendar: 147 days from 1 March is July", Farm.dueMonth(2, 0, 147) == 6)
check("days left within the month stay in it", Farm.dueMonth(0, 10, 5) == 0 and Farm.dueMonth(11, 30, 1) == 0)

-- Animals
ISAnimalUI = {}
function ISAnimalUI.getUdderText(self) return self.animal.udder end
function ISAnimalUI.getPregnantText(self) return self.skillLvl > 4 and "Almost Ready" or "Gestating" end
local function animal(id, x, y, more)
    local a = { id = id, x = x, y = y, z = 0, female = true, baby = false, hunger = 0.1, thirst = 0.4, health = 1, udder = nil,
        pregnant = false, time = 100, period = 280, babies = 0, group = "cow", type = "cow" }
    for k, v in pairs(more or {}) do a[k] = v end
    return setmetatable(a, { __index = {
        getAnimalID = function(s) return s.id end, getX = function(s) return s.x + 0.5 end, getY = function(s) return s.y + 0.5 end,
        getZ = function(s) return s.z end, getFullName = function(s) return "Daisy" end, isFemale = function(s) return s.female end,
        isBaby = function(s) return s.baby end, getHunger = function(s) return s.hunger end, getThirst = function(s) return s.thirst end,
        getHealth = function(s) return s.health end, getAppearanceText = function(s) return "Well Fed, Thirsty" end,
        getHealthText = function(s, _, care) return "Healthy" end, getAnimalType = function(s) return s.type end,
        getAdef = function(s) return { getGroup = function() return s.group end } end,
        getBabies = function(s) return { size = function() return s.babies end } end,
        hasUdder = function(s) return s.udder ~= nil end, canBeMilked = function(s) return s.group ~= "pig" end,
        getBabyType = function() return "calf" end,
        getEggsPerDay = function() return 0 end, getDZone = function(s) return s.zone end,
        getData = function(s) return { isPregnant = function() return s.pregnant end, getPregnancyTime = function() return s.time end,
            getPregnantPeriod = function() return s.period end } end } })
end
local cow = animal(1, 5, 5, { udder = H.texts.IGUI_Animal_UdderReady, pregnant = true })
local low = Farm.animalSighting(cow, 2, 2, 0)
check("Animal Care 2: looks, health, the udder word; no pregnancy", low.looks == "Well Fed, Thirsty" and low.thirsty
    and not low.hungry and low.health == "Healthy" and low.milkReady and low.pregnant == nil and low.dueMonth == nil)
local sow = animal(9, 5, 5, { group = "pig", type = "sow", udder = H.texts.IGUI_Animal_UdderReady })
check("a sow's udder isn't read: pigs can't be milked", Farm.animalSighting(sow, 5, 2, 0).udder == nil
    and not Farm.animalSighting(sow, 5, 2, 0).milkReady)
check("its kind and type by vanilla's words", low.kind == H.texts.IGUI_AnimalType_Global_cow and low.type == H.texts.IGUI_AnimalType_cow)
local skilled = Farm.animalSighting(cow, 3, 2, 0)
check("Animal Care 3: pregnancy as a word, and its month (180 days from 1 March: August)", skilled.pregnant == "Gestating"
    and skilled.dueMonth == 7)

-- The look: a desk's reach, sight on the floor, pens, hutches, struck out.
Perks = { Farming = "Farming", Husbandry = "Husbandry" }
local skills = { Farming = 6, Husbandry = 3 }
local playerObj = { getPerkLevel = function(_, perk) return skills[perk] end, getPrimaryHandItem = function() end,
    getSecondaryHandItem = function() end }
getGameTime = function() return { getWorldAgeHours = function() return H.hours end, getMonth = function() return 2 end,
    getDay = function() return 0 end } end
farming_vegetableconf = { props = { Potatoes = props } }
local plants = {
    { typeOfSeed = "Potatoes", state = "seeded", nbOfGrow = 3, nextGrowing = 130, waterLvl = 90, x = 3, y = 3, z = 0 },
    { typeOfSeed = "Potatoes", state = "seeded", nbOfGrow = 3, nextGrowing = 130, waterLvl = 90, x = 30, y = 3, z = 0 },
    { typeOfSeed = "Potatoes", state = "harvested", x = 4, y = 3, z = 0 },
    { typeOfSeed = "Potatoes", state = "seeded", nbOfGrow = 3, nextGrowing = 130, waterLvl = 90, x = 3, y = 3, z = 1 },
}
-- The client's system: Java objects by index with their place, lua objects read through getLuaObjectAt (which
-- brings them up to date); a plant not yet brought up to date has no fields of its own.
local refreshed = {}
CFarmingSystem = { instance = { hoursElapsed = 100,
    system = { getObjectCount = function() return #plants end, getObjectByIndex = function(_, i)
        local one = plants[i + 1]
        return { getX = function() return one.x end, getY = function() return one.y end, getZ = function() return one.z end }
    end },
    getLuaObjectAt = function(_, x, y, z)
        for _, one in ipairs(plants) do
            if one.x == x and one.y == y and one.z == z then
                refreshed[one] = true
                return one
            end
        end
    end } }
local trough = { getCurrentFeedAmount = function() return 2.5 end, getWater = function() return 40 end }
local inHutch = animal(3, 50, 50, { type = "hen", group = "chicken", female = true })
local zone = { getName = function() return "Barn" end, getX = function() return 0 end, getY = function() return 0 end,
    getW = function() return 12 end, getH = function() return 8 end,
    getZ = function() return 0 end, getTroughsConnected = function() return H.list({ trough }) end,
    getHutchsConnected = function() return H.list({ { getAnimalInside = function() return { values = function() return { hutch = true } end } end,
        getMaxNestBox = function() return 1 end, getAnimalInNestBox = function() return nil end } }) end }
DesignationZoneAnimal = { getAllDZones = function() return H.list({ zone }) end }
ArrayList = { new = function()
    local items = {}
    local copy = H.list(items)
    copy.addAll = function(_, from) if from.hutch then table.insert(items, inHutch) end end
    return copy
end }
cow.zone = zone
local far = animal(2, 40, 40)
local animals = { cow, far }
getCell = function() return { getAnimals = function() return H.list(animals) end } end
Farm.lookAround(playerObj, 0, 0, 0)
local kept = BaseLedger.kept()
check("a plant in sight noted with its times (Farming 6)", kept.plants["3,3,0"] and kept.plants["3,3,0"].times.harvest ~= nil)
check("a plant in sight is brought up to date before it is read; one out of sight isn't touched", refreshed[plants[1]]
    and not refreshed[plants[2]])
check("out of sight, harvested, or on another floor: not noted", kept.plants["30,3,0"] == nil and kept.plants["4,3,0"] == nil
    and kept.plants["3,3,1"] == nil)
check("the cow noted by its ID, with its pen", kept.animals["1"] and kept.animals["1"].pen == "Barn,0,0"
    and kept.animals["1"].pregnant == "Gestating")
check("the pen: its troughs' feed and water", kept.pens["Barn,0,0"] and kept.pens["Barn,0,0"].troughs == 1
    and kept.pens["Barn,0,0"].feed == 2.5 and kept.pens["Barn,0,0"].water == 40)
check("the pen's box round its zones", kept.pens["Barn,0,0"].x1 == 0 and kept.pens["Barn,0,0"].x2 == 11
    and kept.pens["Barn,0,0"].y2 == 7)
check("an animal in the pen's hutch counts as seen", kept.animals["3"] ~= nil and kept.animals["3"].pen == "Barn,0,0")
check("an animal far off isn't noted", kept.animals["2"] == nil)
H.setHours(100.05)
skills.Husbandry = 5
Farm.lookAround(playerObj, 0, 0, 0)
check("written over at most every 10 minutes", kept.animals["1"].pregnant == "Gestating")
Farm.lookAround(playerObj, 0, 0, 0, true)
check("at once when an action ended", kept.animals["1"].pregnant == "Almost Ready")
cow.zone = nil
DesignationZoneAnimal.getZoneF = function() return nil end
Farm.lookAround(playerObj, 0, 0, 0, true)
check("no pen found this time keeps the pen it had", kept.animals["1"].pen == "Barn,0,0")
cow.zone = zone
plants[1].state = "harvested"
cow.x = 30
H.setHours(101)
Farm.lookAround(playerObj, 0, 0, 0)
check("a plant harvested is struck out", kept.plants["3,3,0"] == nil)
check("an animal gone from sight is struck out", kept.animals["1"] == nil)

-- Single player: the server's farming system, read as it is (its records are the plants'), its hours.
local serverPlant = { typeOfSeed = "Potatoes", state = "seeded", nbOfGrow = 7, nextGrowing = 1000 + 216, waterLvl = 90,
    hasSeed = true, hasVegetable = true }
SFarmingSystem = { instance = { hoursElapsed = 1000, system = { getObjectCount = function() return 1 end,
    getObjectByIndex = function() return { getX = function() return 2 end, getY = function() return 2 end,
        getZ = function() return 0 end, getModData = function() return serverPlant end } end } } }
H.setHours(200)
Farm.lookAround(playerObj, 0, 0, 0, true)
check("the server's system read where there is one: its plant and its hours", kept.plants["2,2,0"]
    and kept.plants["2,2,0"].phase == "Blooming" and near(kept.plants["2,2,0"].times.rot, 216))
SFarmingSystem = nil

H.done()
