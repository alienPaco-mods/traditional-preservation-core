-- Traditional Preservation core: Add to for bags of food that never spoils (user, 2026-12-14). Vanilla's Add to is for
-- drainables only (DrainableComboItem.canConsolidate), and Pasta, Flour or Sugar are food, so part bags pile up. One bag
-- tips into another of the same type, up to a full bag: its uses (vanilla's: hunger x 100) and every food value that
-- vanilla scales with them (Food.multiplyFoodValues) move by the same share, so nothing is gained or lost, and a
-- bag's weight follows its hunger as vanilla's does. Only types that never spoil are listed, so mixing ages gains
-- nothing. Core lists vanilla's Pasta, Flour and Brown Sugar; a mod adds its own (Salt & Lime's Bag of Salt) with
-- BulkBags.add. A bag tipped empty leaves what vanilla would leave it as (its ReplaceOnUse: the Bag of Salt's Paper Bag).
local Action = require "TraditionalPreservationCore/Action"

local BulkBags = {}

local types = {}

function BulkBags.add(fullType)
    types[fullType] = true
end

BulkBags.add("Base.Pasta")
BulkBags.add("Base.Flour2")
BulkBags.add("Base.SugarBrown")

-- The food values vanilla scales with a food's uses (Food.multiplyFoodValues), as { getter, setter }: the mood ones
-- read unmodified, as vanilla scales them.
BulkBags.VALUES = {
    { "getHungChange", "setHungChange" },
    { "getThirstChangeUnmodified", "setThirstChange" },
    { "getUnhappyChangeUnmodified", "setUnhappyChange" },
    { "getBoredomChangeUnmodified", "setBoredomChange" },
    { "getStressChangeUnmodified", "setStressChange" },
    { "getEnduranceChangeUnmodified", "setEndChange" },
    { "getFatigueChange", "setFatigueChange" },
    { "getPainReduction", "setPainReduction" },
    { "getCalories", "setCalories" },
    { "getCarbohydrates", "setCarbohydrates" },
    { "getProteins", "setProteins" },
    { "getLipids", "setLipids" },
}

function BulkBags.takes(item)
    return item ~= nil and types[item:getFullType()] == true
end

-- A full bag's uses, and how many more a bag takes.
function BulkBags.fullUses(item)
    return math.floor(math.abs(item:getBaseHunger()) * 100 + 0.5)
end

function BulkBags.room(item)
    return math.max(BulkBags.fullUses(item) - item:getCurrentUses(), 0)
end

-- Whether source can go into target: two bags of the same listed type, source holding some, target not full.
function BulkBags.canAdd(source, target)
    return source ~= target and BulkBags.takes(source) and target:getFullType() == source:getFullType()
        and source:getCurrentUses() > 0 and BulkBags.room(target) > 0
end

-- Tips source into target, up to a full bag. Returns the uses moved, and the item source was left as when it went
-- empty (its ReplaceOnUse, or nil).
function BulkBags.addTo(source, target)
    if not BulkBags.canAdd(source, target) then return 0 end
    local had = source:getCurrentUses()
    local moved = math.min(had, BulkBags.room(target))
    local share = moved / had
    for _, value in ipairs(BulkBags.VALUES) do
        local get, set = value[1], value[2]
        local part = source[get](source) * share
        target[set](target, target[get](target) + part)
        source[set](source, source[get](source) - part)
    end
    if moved < had then return moved end
    local left = source.getReplaceOnUseFullType and source:getReplaceOnUseFullType()
    local container = source:getContainer()
    Action.removeItem(source)
    if left and left ~= "" and container then return moved, container:AddItem(left) end
    return moved
end

return BulkBags
