-- Checks Smokehouse Info's band outside the game (SmokehouseUI.band): the joined Stone Hearth stoked, banked or out
-- in the hearth's colours with its Bank / Stoke and Light / Put Out buttons, and grey with none joined. Run from
-- TraditionalPreservationCore: luajit tests/test_smokehouse_band.lua
local H = dofile("tests/harness.lua")
local check = H.check
package.path = "42/media/lua/shared/?.lua;42/media/lua/client/?.lua;" .. package.path
H.installClock(100)
H.installModData()
H.installEvents()
H.installGetText()
H.installMenus()

local realRequire = require
require = function(name)
    if name:find("^TraditionalPreservationCore/") or name:find("^TimedActions/TP") then return realRequire(name) end
end

local Fire = require "TraditionalPreservationCore/Fire"
local Smokehouse = require "TraditionalPreservationCore/Smokehouse"
local FireUI = require "TraditionalPreservationCore/FireUI"
local SmokehouseUI = require "TraditionalPreservationCore/SmokehouseUI"

-- A Stone Hearth by its state, and a window that keeps what its band was given.
local hearth = { banked = false, burning = false, fuel = 0 }
local stoneHearth = { getFuelAmount = function() return hearth.fuel end }
Fire.isBanked = function() return hearth.banked end
Fire.isBurning = function() return hearth.burning end
Fire.fuelHours = function() return hearth.fuel / 60 end
-- A plain Stone Hearth: nothing fitted, its kind's words on Bank / Stoke (FireUI.fireHelp).
Fire.attachmentOf = function() return nil end
Fire.kindOf = function() return { display = {} } end
local joined = stoneHearth
Smokehouse.joinedStoneHearth = function() return joined end
local window = { playerObj = {} }
function window:band(word, text, colour, dark, entry)
    self.shown = { word = word, text = text, colour = colour, entry = entry }
    return 50
end

local function bandOf(state, fuel, tooWarm)
    hearth.burning, hearth.banked, hearth.fuel = state == "lit" or state == "banked", state == "banked", fuel
    check("the band returns the y under it", SmokehouseUI.band(window, {}, tooWarm) == 50)
    return window.shown
end

-- The band's icons, left to right.
local function icons(shown)
    local names = {}
    for _, one in ipairs(shown.entry or {}) do table.insert(names, one.icon) end
    return table.concat(names, " ")
end

local shown = bandOf("lit", 190)
check("stoked: STOKED in the hearth's red, hot smoke and how long it burns, Bank (embers) then Put Out (the bucket)",
    shown.word == "Stoked" and shown.text == "hot smoke, burns 3 h 10 min" and shown.colour == FireUI.BANDS.lit.colour
    and icons(shown) == "media/textures/TPIcon_Bank.png Item_MetalBucket_Water" and shown.entry[1].title == "Bank the Fire",
    shown.word .. " / " .. shown.text .. " / " .. icons(shown))
shown = bandOf("banked", 120)
check("banked: orange, cold smoke on embers", shown.word == "Banked" and shown.text == "cold smoke, embers 2 h 0 min"
    and shown.colour == FireUI.BANDS.banked.colour and icons(shown) == "media/textures/TPIcon_Stoke.png Item_MetalBucket_Water"
    and shown.entry[1].title == "Stoke the Fire", shown.text .. " / " .. icons(shown))
shown = bandOf("banked", 120, true)
check("banked on a day the mod says is too warm: says so", shown.text == "too warm for cold smoke, embers 2 h 0 min", shown.text)
shown = bandOf("lit", 190, true)
check("stoked on a warm day: hot smoke all the same", shown.text == "hot smoke, burns 3 h 10 min", shown.text)
shown = bandOf("out", 360)
check("out with wood: grey, no smoke, the wood in it, the Lighter alone", shown.word == "Out"
    and shown.text == "no smoke, 6 h 0 min of wood in it" and shown.colour == FireUI.BANDS.out.colour
    and icons(shown) == "Item_Lighter", shown.text .. " / " .. icons(shown))
shown = bandOf("out", 0)
check("out with no wood", shown.text == "no smoke, no wood in it", shown.text)
joined = nil
shown = bandOf("out", 0)
check("none joined: grey NO FIRE, how to join one, no button", shown.word == "No Fire"
    and shown.text == "join a Stone Hearth beside the shed" and shown.entry == nil, shown.text)

-- Stone Hearth Info's Place row: the place the fire makes round it, the air where it stands when out.
local Weather = require "TraditionalPreservationCore/Weather"
local standsIn = "Sheltered"
Weather.placeOf = function() return standsIn end
local function around(state)
    hearth.burning, hearth.banked = state ~= "out", state == "banked"
    return FireUI.placeAround(stoneHearth)
end
local place, celsius = around("lit")
check("lit in a room: by a fire, 28°C", place == "Fireside" and celsius == 28, place .. " " .. tostring(celsius))
place, celsius = around("banked")
check("banked in a room: by banked embers, 24°C", place == "Embers" and celsius == 24, place .. " " .. tostring(celsius))
check("out: the room it stands in", around("out") == "Sheltered")
standsIn = "Open"
check("lit in the open: by a fire, in the open", around("lit") == "FiresideOpen")

-- Smokehouse Info's Place row (user, session 92; art/smokehouse_place_mock.png A): the shed warmed by its joined Stone
-- Hearth, the hour's air plus 15 banked or 20 stoked, the fire in the row's bracket; its own air when out.
check("the lifts are Core's: 15 banked, 20 stoked, none out or unjoined", Smokehouse.lift("banked") == 15
    and Smokehouse.lift("stoked") == 20 and Smokehouse.lift("out") == 0 and Smokehouse.lift("none") == 0)
local shedLedger = { temperature = 1, dayTemperature = 5, seasonTemperature = 9 }
check("banked on a 1°C morning: 16°C in the shed", Smokehouse.temperature(shedLedger, "banked") == 16)
check("stoked: 21°C", Smokehouse.temperature(shedLedger, "stoked") == 21)
check("out: the shed's own air, as before", Smokehouse.temperature(shedLedger, "out") == Weather.placeTemperature(shedLedger, Smokehouse.PLACE))
local UI = require "TraditionalPreservationCore/UI"
check("the row: 16°C (In the Smokehouse, banked fire)", UI.placeText(Smokehouse.PLACE, 16,
    getText("IGUI_TraditionalPreservationCore_SmokehouseFire_banked")) == "16°C (In the Smokehouse, banked fire)",
    UI.placeText(Smokehouse.PLACE, 16, getText("IGUI_TraditionalPreservationCore_SmokehouseFire_banked")))
check("no note: as every other station", UI.placeText(Smokehouse.PLACE, 5) == "5°C (In the Smokehouse)")

H.done()
