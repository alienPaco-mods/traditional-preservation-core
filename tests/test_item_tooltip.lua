-- Checks the item tooltip's TP lines outside the game: the one wrap of ISToolTipInv.render (lines in for the one draw,
-- the item's own text put back), a same-line adder (Salt's brine), and the keeping lines (KeepingTooltip): fresh,
-- stale, not ageing, where and how fast, the sandbox switch. Run from this folder: luajit tests/test_item_tooltip.lua
local H = dofile((os.getenv("TPCORE") or ".") .. "/tests/harness.lua")
local check = H.check
TPCoreTesting = true
H.useModPaths()
H.installGetText()
H.installEvents()
H.installModData()
H.installClock(0)

local drawn
ISToolTipInv = { render = function(self) drawn = self.item:getTooltip() end }
function instanceof(object, class) return class == "InventoryItem" and type(object) == "table" and object.isItem end
local clock = 0
function getTimestampMs() return clock end

local function item(fullType, own, age)
    local self = { isItem = true, fullType = fullType, tooltip = own, modData = {}, age = age or 0, offAge = 30, offAgeMax = 45 }
    function self:getFullType() return self.fullType end
    function self:getFluidContainer() return nil end
    function self:getTooltip() return self.modData.Tooltip or self.tooltip end
    function self:setTooltip(text) self.tooltip, self.modData.Tooltip = text, text end
    function self:getModData() return self.modData end
    function self:getAge() return self.age end
    function self:getOffAge() return self.offAge end
    function self:getOffAgeMax() return self.offAgeMax end
    function self:getOutermostContainer() return nil end
    function self:getWorldItem() return nil end
    return self
end

local ItemTooltip = require "TraditionalPreservationCore/ItemTooltip"
local PlaceKeeping = require "TraditionalPreservationCore/PlaceKeeping"
local KeepingTooltip = require "TraditionalPreservationCore/KeepingTooltip"

local plain = item("Base.Apple", "Tooltip_Apple")
ISToolTipInv.render({ item = plain })
check("an item no adder speaks for draws as vanilla's", drawn == "Tooltip_Apple" and plain.modData.Tooltip == nil)

ItemTooltip.add(function(it) return it.fullType == "Test.Brine" and "Strong: 8 salt" or nil end, { sameLine = true })
local brine = item("Test.Brine", "Tooltip_Bucket")
ISToolTipInv.render({ item = brine })
check("a same-line adder goes before the item's own text, a space between", drawn == "Strong: 8 salt Tooltip_Bucket")
ItemTooltip.add(function(it) return it.fullType == "Test.Cure" and "Curing (dry): 40%, about 6 days" or nil end)
ISToolTipInv.render({ item = item("Test.Cure") })
check("a % is doubled, as the engine formats the text (a lone one threw in debug mode)", drawn == "Curing (dry): 40%%, about 6 days")
check("the item's own text is put back, nothing left in its modData", brine.tooltip == "Tooltip_Bucket" and brine.modData.Tooltip == nil)

local on = true
local keeper = PlaceKeeping.new({ process = "test", curve = { { 4, 0.4 }, { 15, 1 } }, ledgerKey = "TestKeep",
    modDataKey = "tpKeep", enabled = function() return on end })
local place = "Fridge"
KeepingTooltip.add({ ["Test.Butter"] = true }, function(it) return KeepingTooltip.keeperLines(keeper, it, nil, place) end)

local butter = item("Test.Butter", nil, 10)
ISToolTipInv.render({ item = butter })
check("a kept food: fresh for, rotten in, then where and how fast", drawn == "Fresh for about 50 days here, rotten in about 88 days\n"
    .. "4°C (Fridge), ages 0.40 days a day")
check("its own text under the keeping lines", ItemTooltip.text(item("Test.Butter", "Tooltip_Butter", 10), "Tooltip_Butter")
    :find("a day\nTooltip_Butter$") ~= nil)

clock = clock + KeepingTooltip.CACHE_MS
local stale = item("Test.Butter", nil, 44)
place = "Fridge"
ISToolTipInv.render({ item = stale })
check("stale: only the time to rotten", drawn == "Stale: rotten in about 3 days here\n4°C (Fridge), ages 0.40 days a day")

place = "Freezer"
ISToolTipInv.render({ item = item("Test.Butter", nil, 10) })
check("a freezer: doesn't age, no reading", drawn == "Doesn't age here\nFreezer, ages 0.00 days a day")

local cached = item("Test.Butter", nil, 10)
place = "Fridge"
ISToolTipInv.render({ item = cached })
local first = drawn
place = "Freezer"
ISToolTipInv.render({ item = cached })
check("a hovered item's lines are kept a moment (drawn every frame)", drawn == first)
clock = clock + KeepingTooltip.CACHE_MS
ISToolTipInv.render({ item = cached })
check("then worked out again", drawn ~= first)

ISToolTipInv.render({ item = item("Test.Butter", nil, 50) })
check("a rotten one has no keeping lines", drawn == nil)

on = false
ISToolTipInv.render({ item = item("Test.Butter", nil, 10) })
check("the keeper off: no lines", drawn == nil)
on = true

SandboxVars = { TraditionalPreservationCore = { KeepingTooltips = false } }
clock = clock + KeepingTooltip.CACHE_MS
ISToolTipInv.render({ item = item("Test.Butter", nil, 10) })
check("the sandbox's Keeping in item tooltips off: no lines", drawn == nil)
SandboxVars = nil

-- A TP food on vanilla's clock (session 92): its days from its age, the second line only in a fridge or freezer.
local function food(fullType, age, offAge, offAgeMax, container)
    local it = item(fullType, nil, age)
    it.isFood, it.offAge, it.offAgeMax = true, offAge, offAgeMax
    function it:isRotten() return self.age >= self.offAgeMax end
    function it:getOutermostContainer() return container end
    return it
end
local plainInstanceof = instanceof
function instanceof(object, class)
    if class == "Food" then return type(object) == "table" and object.isFood == true end
    return plainInstanceof(object, class)
end
local function fridge(kind)
    return { getType = function() return kind end, isPowered = function() return true end, getParent = function() return nil end,
        getVehiclePart = function() return nil end }
end
clock = clock + KeepingTooltip.CACHE_MS
ISToolTipInv.render({ item = food("TraditionalPreservationFishMeat.SmokedBloodSausage", 5, 21, 40) })
check("a smoked sausage five days old: fresh for 16 days, rotten in 35, no place line", drawn ~= nil
    and drawn:find("16", 1, true) ~= nil and drawn:find("35", 1, true) ~= nil and not drawn:find("ages", 1, true), drawn)
clock = clock + KeepingTooltip.CACHE_MS
ISToolTipInv.render({ item = food("TraditionalPreservationFishMeat.SmokedBloodSausage", 25, 21, 40) })
check("past its fresh days: stale, rotten in 15", drawn ~= nil and drawn:find("Stale", 1, true) ~= nil and drawn:find("15", 1, true) ~= nil, drawn)
clock = clock + KeepingTooltip.CACHE_MS
ISToolTipInv.render({ item = food("TraditionalPreservationFishMeat.SmokedBloodSausage", 5, 21, 40, fridge("fridge")) })
check("in a powered fridge: five times as long (0.2 a day), with the fridge's line", drawn ~= nil
    and drawn:find("80", 1, true) ~= nil and drawn:find("ages 0.20", 1, true) ~= nil, drawn)
check("keeping times: hours up to 48, days up to 90, then months and days", KeepingTooltip.days(1.5):find("36", 1, true)
    and KeepingTooltip.days(25.6):find("26", 1, true) and not KeepingTooltip.days(25.6):find("month", 1, true)
    and KeepingTooltip.days(90):find("90", 1, true) and KeepingTooltip.days(120) == "about 4 months"
    and KeepingTooltip.days(182) == "about 6 months, 2 days" and KeepingTooltip.days(151) == "about 5 months, 1 day"
    and KeepingTooltip.days(360) == "about 12 months" and KeepingTooltip.days(364) == "about 12 months, 4 days"
    and KeepingTooltip.days(395) == "about 1 year, 1 month" and KeepingTooltip.days(1095) == "about 3 years"
    and KeepingTooltip.days(2190) == "about 6 years" and KeepingTooltip.days(400) == "about 1 year, 1 month, 5 days",
    KeepingTooltip.days(395))
local numbers = KeepingTooltip.forecastOf(food("TraditionalPreservationFishMeat.SmokedBloodSausage", 5, 21, 40))
check("forecastOf gives the numbers behind the lines: stale in 16 days, rotten in 35", numbers ~= nil
    and math.abs(numbers.stale - 16) < 1e-6 and math.abs(numbers.rotten - 35) < 1e-6)
local stale = KeepingTooltip.forecastOf(food("TraditionalPreservationFishMeat.SmokedBloodSausage", 25, 21, 40))
check("once stale, no stale days, rotten in 15", stale.stale == nil and math.abs(stale.rotten - 15) < 1e-6)
check("any food, not only TP's, on vanilla's clock", KeepingTooltip.forecastOf(food("Base.Bread", 1, 3, 6)) ~= nil)
check("nothing for rotten food", KeepingTooltip.forecastOf(food("Base.Bread", 7, 3, 6)) == nil)
clock = clock + KeepingTooltip.CACHE_MS
ISToolTipInv.render({ item = food("TraditionalPreservationFishMeat.SmokedBloodSausage", 5, 21, 40, fridge("freezer")) })
check("in a powered freezer: it doesn't age", drawn ~= nil and drawn:find("Doesn't age", 1, true) ~= nil, drawn)
clock = clock + KeepingTooltip.CACHE_MS
ISToolTipInv.render({ item = food("Base.Apple", 1, 5, 10) })
check("a vanilla food: no lines (vanilla's own clock is vanilla's)", drawn == nil, drawn)

-- A TP item's text wraps at its name's width, within MIN_W to MAX_W (a font here: 6 px a character, Small and its own
-- the same height), so a long description no longer makes the box as wide as the screen.
UIFont = { Small = "small" }
function getTextManager() return { getFontHeight = function() return 14 end } end
ItemTooltip.measure = function(_, s) return #s * 6 end
local described = item("TraditionalPreservationFishMeat.CuredMeat", string.rep("salted and dried ", 40))
function described:getDisplayName() return "Beef (Country Cured)" end
ISToolTipInv.render({ item = described, tooltip = { getFont = function() return "small" end } })
local widest, lines = 0, 0
for line in (drawn .. "\n"):gmatch("(.-)\n") do widest, lines = math.max(widest, #line * 6), lines + 1 end
check("a long description wraps: no line past MAX_W, several lines", widest <= ItemTooltip.MAX_W and lines > 5, drawn)
check("a short name wraps at MIN_W", ItemTooltip.wrapWidth("small", "Beef") == ItemTooltip.MIN_W)
check("the item's own text is put back unwrapped", described.tooltip == string.rep("salted and dried ", 40))
ISToolTipInv.render({ item = item("Base.Apple", string.rep("long vanilla text ", 40)), tooltip = { getFont = function() return "small" end } })
check("a vanilla item's text is left as it is", not drawn:find("\n"))

-- A station's list gives its stand-in the piece's state in place of the keeping lines (KeepingTooltip.override).
clock = clock + KeepingTooltip.CACHE_MS
local standIn = food("TraditionalPreservationFishMeat.SmokedBloodSausage", 5, 21, 40)
KeepingTooltip.override(standIn, { "Not spoiling while it hangs." })
ISToolTipInv.render({ item = standIn })
check("an overridden stand-in shows the piece's lines, not its own clock", drawn == "Not spoiling while it hangs.", drawn)
KeepingTooltip.override(standIn, nil)
ISToolTipInv.render({ item = standIn })
check("and nil gives its own keeping back", drawn ~= nil and drawn:find("Fresh for", 1, true) ~= nil, drawn)

H.done()
