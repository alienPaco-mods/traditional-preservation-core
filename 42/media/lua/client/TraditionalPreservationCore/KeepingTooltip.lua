-- Traditional Preservation core: how long a food kept by place keeps where it is, in its inventory and loot
-- tooltip (ItemTooltip.lua): "Fresh for about 12 days here, rotten in about 20" and "13°C (Basement), ages 0.45 days
-- a day", with a mod's own lines after (a storage's factor, a cure's progress). Read-only: the age is as at the item's
-- last look (PlaceKeepingUI looks at a container as the inventory windows show it). Sandbox "Keeping in item
-- tooltips" (TP Core, on) hides it for a harder game. A mod adds the types it keeps and the lines for one:
--     KeepingTooltip.add(M.BUTTER_DAYS, function(item) return KeepingTooltip.keeperLines(M.BUTTER_KEEPER, item) end)
-- lines(item) returns a list of finished lines, or nil for none. A container of a fluid that goes off (FluidAgeing)
-- gets the same lines from its fluid, with no adding: KeepingTooltip.fluidLines; any other TP food, on vanilla's
-- clock, its days from its age: KeepingTooltip.clockLines.
local FluidAgeing = require "TraditionalPreservationCore/FluidAgeing"
local Container = require "TraditionalPreservationCore/Container"
local ItemTooltip = require "TraditionalPreservationCore/ItemTooltip"
local UI = require "TraditionalPreservationCore/UI"

local KeepingTooltip = {}

KeepingTooltip.CACHE_MS = 500   -- a hovered item's lines are worked out again at most this often (real time)

local say = UI.say
local byType = {}

function KeepingTooltip.add(types, lines)
    for fullType in pairs(types) do byType[fullType] = lines end
end

function KeepingTooltip.shown()
    local options = SandboxVars and SandboxVars.TraditionalPreservationCore
    return not options or options.KeepingTooltips ~= false
end

-- A keeping time in a tooltip (user, 2026-12-29): whole hours up to 48 hours, about N days up to 90 days, then about
-- N months, N days, and past 12 months about N years, N months, N days (a year of YEAR_DAYS, the rest in months of
-- MONTH_DAYS, so a cheese's 1095 days reads 3 years; a part that is nothing left out), every TP mod's keeping lines alike.
KeepingTooltip.MONTH_DAYS = 30
KeepingTooltip.YEAR_DAYS = 365
KeepingTooltip.DAYS_UP_TO = 90
local YEAR_MONTHS = 12

local function part(count, one, many)
    if count == 1 then return getText(one) end
    return UI.say(many, tostring(count))
end

function KeepingTooltip.days(days)
    if days * 24 <= UI.DAYS_FROM_HOURS then return UI.hoursText(days * 24) end
    local whole = math.floor(days + 0.5)
    if whole <= KeepingTooltip.DAYS_UP_TO then return UI.say("IGUI_TraditionalPreservationCore_AboutDays", tostring(whole)) end
    local years = whole > YEAR_MONTHS * KeepingTooltip.MONTH_DAYS and math.floor(whole / KeepingTooltip.YEAR_DAYS) or 0
    local left = whole - years * KeepingTooltip.YEAR_DAYS
    local months = math.floor(left / KeepingTooltip.MONTH_DAYS)
    local rest = left - months * KeepingTooltip.MONTH_DAYS
    local parts = {}
    if years > 0 then table.insert(parts, part(years, "IGUI_TraditionalPreservationCore_TimeYear", "IGUI_TraditionalPreservationCore_TimeYears")) end
    if months > 0 then table.insert(parts, part(months, "IGUI_TraditionalPreservationCore_TimeMonth", "IGUI_TraditionalPreservationCore_TimeMonths")) end
    if rest > 0 then table.insert(parts, part(rest, "IGUI_TraditionalPreservationCore_TimeDay", "IGUI_TraditionalPreservationCore_TimeDays")) end
    return UI.say("IGUI_TraditionalPreservationCore_AboutTime", table.concat(parts, ", "))
end

-- Where an item is and how fast it ages there: "13°C (Basement), ages 0.45 days a day"; a freezer has no reading.
function KeepingTooltip.whereLine(forecast)
    local where = forecast.celsius and UI.placeText(forecast.place, forecast.celsius) or UI.placeName(forecast.place)
    return say("IGUI_TraditionalPreservationCore_KeepAt", where, string.format("%.2f", forecast.rate))
end

-- The two lines of a PlaceKeeping keeper's forecast (keeper.forecast): how long it keeps here, and where it is.
-- factor scales the rate (a storage's). Nil with the keeper off or for an item already rotten.
function KeepingTooltip.keeperLines(keeper, item, factor, place)
    if not keeper.enabled() then return nil end
    local forecast = keeper.forecast(item, place, factor)
    return KeepingTooltip.forecastLines(forecast)
end

-- The last forecast a keeper's lines were made from, for KeepingTooltip.forecastOf.
local captured

-- The lines of a forecast ({ place, celsius, rate, stale, rotten }), for a mod that works out its own.
function KeepingTooltip.forecastLines(forecast)
    captured = forecast
    if not forecast.rotten then return nil end
    local keeps
    if forecast.rotten == math.huge then
        keeps = getText("IGUI_TraditionalPreservationCore_KeepStill")
    elseif forecast.stale then
        keeps = say("IGUI_TraditionalPreservationCore_KeepFresh", KeepingTooltip.days(forecast.stale), KeepingTooltip.days(forecast.rotten))
    else
        keeps = say("IGUI_TraditionalPreservationCore_KeepStale", KeepingTooltip.days(forecast.rotten))
    end
    return { keeps, KeepingTooltip.whereLine(forecast) }
end

-- The lines for a container of a fluid that goes off (TP Core's FluidAgeing: milk, kefir, blood, wort), or nil; in
-- the kind's own words when it has them (whey sours).
function KeepingTooltip.fluidLines(item)
    local forecast = FluidAgeing.forecast(item)
    if not forecast then return nil end
    if forecast.sealed then return { getText("IGUI_TraditionalPreservationCore_KeepSealed") } end
    if not forecast.spoil then return nil end
    captured = { place = forecast.place, celsius = forecast.celsius, rate = forecast.rate, stale = forecast.turn,
        rotten = forecast.spoil, staleNow = forecast.turned }
    local keeps
    local words = forecast.words or {}
    if forecast.spoil == math.huge then
        keeps = getText("IGUI_TraditionalPreservationCore_KeepStill")
    elseif forecast.turn then
        keeps = say(words.fresh or "IGUI_TraditionalPreservationCore_KeepFresh", KeepingTooltip.days(forecast.turn), KeepingTooltip.days(forecast.spoil))
    else
        keeps = say(words.turned or "IGUI_TraditionalPreservationCore_KeepRots", KeepingTooltip.days(forecast.spoil))
    end
    return { keeps, KeepingTooltip.whereLine(forecast) }
end

-- A TP food on vanilla's clock (no place keeping of its own: salt fish, smoked meat, sausage...): how far it is through
-- its script's days, worked from its age (user, session 92: "fish and meat doesn't have the keeping lines F&V has").
-- Vanilla ages it a day a day times the Food Spoilage setting, a powered fridge's share of that, a freezer not at all;
-- the second line only in a fridge or freezer, where it differs. Nil for anything else, or once rotten.
-- Any food on vanilla's clock where it is: { place, celsius, rate, stale, rotten } in days, or nil for food that doesn't
-- spoil or is rotten.
local function clockForecast(item)
    if not instanceof(item, "Food") or item:isRotten() then return nil end
    local offAge, offAgeMax = item:getOffAge(), item:getOffAgeMax()
    if not offAgeMax or offAgeMax >= 1e8 then return nil end
    local place = FluidAgeing.placeOfItem(item)
    local rate = FluidAgeing.vanillaRate(place)
    local age = item:getAge()
    local function days(left) return rate > 0 and math.max(left, 0) / rate or math.huge end
    return { place = place, celsius = place == FluidAgeing.FRIDGE and FluidAgeing.FRIDGE_C or nil, rate = rate,
        stale = age < offAge and days(offAge - age) or nil, rotten = days(offAgeMax - age) }
end

function KeepingTooltip.clockLines(item)
    if not instanceof(item, "Food") or not item:getFullType():find("^TraditionalPreservation") then return nil end
    local forecast = clockForecast(item)
    if not forecast then return nil end
    local lines = KeepingTooltip.forecastLines(forecast)
    if lines and forecast.place ~= FluidAgeing.FRIDGE and forecast.place ~= FluidAgeing.FREEZER then lines[2] = nil end
    return lines
end

-- The numbers behind an item's keeping lines, for a report (TPC.inventory): { place, celsius, rate, stale, rotten },
-- the days left as its keeping has them where it is (stale nil once stale, math.huge while it doesn't age; a fluid's
-- turning is its stale, its spoiling its rotten, staleNow true once turned), or nil for food that doesn't spoil and anything already rotten. A
-- registered keeper's own (whatever its lines were made from), a fluid's, else vanilla's clock for any food. Read-only,
-- as the lines are, and shown or not by the sandbox.
function KeepingTooltip.forecastOf(item)
    captured = nil
    local lines = byType[item:getFullType()]
    if lines then
        pcall(lines, item)
        if captured then return captured end
    end
    if Container.of(item) then
        pcall(KeepingTooltip.fluidLines, item)
        if captured then return captured end
    end
    return clockForecast(item)
end

-- The same for a world object holding a fluid that goes off (an Amphora of milk), or nil.
function KeepingTooltip.fluidForecastOf(isoObject)
    captured = nil
    pcall(KeepingTooltip.fluidLines, isoObject)
    return captured
end

local cache = setmetatable({}, { __mode = "k" })

-- A stand-in's lines in place of its keeping: a piece on a station isn't where its item says, so a station's list
-- (PieceList, row.keepLines) gives the piece's own state there (user, 2026-12-10: "fresh for 6 days here" on a
-- piece drying, which doesn't spoil hanging). lines: a list, or false for none; nil gives the item's own back.
local overrides = setmetatable({}, { __mode = "k" })

function KeepingTooltip.override(item, lines)
    overrides[item] = lines
    cache[item] = nil
end

local function textOf(item)
    local override = overrides[item]
    if override ~= nil then
        if not override or #override == 0 or not KeepingTooltip.shown() then return nil end
        return table.concat(override, "\n")
    end
    local lines = byType[item:getFullType()]
    if not lines and Container.of(item) then lines = KeepingTooltip.fluidLines end
    if not lines then lines = KeepingTooltip.clockLines end
    if not lines or not KeepingTooltip.shown() then return nil end
    local now = getTimestampMs()
    local kept = cache[item]
    if kept and now - kept.at < KeepingTooltip.CACHE_MS then return kept.text end
    local list = lines(item)
    local text = list and #list > 0 and table.concat(list, "\n") or nil
    cache[item] = { at = now, text = text }
    return text
end

ItemTooltip.add(textOf)

return KeepingTooltip
