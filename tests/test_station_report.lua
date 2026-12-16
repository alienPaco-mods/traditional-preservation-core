-- Checks the station report outside the game: a window's render read as text (band, Station block, holdings, list),
-- a station of several tiles once, a window that fails says so, and the file written on save. Run from this folder:
-- luajit tests/test_station_report.lua
local H = dofile((os.getenv("TPCORE") or ".") .. "/tests/harness.lua")
local check = H.check
H.useModPaths()
H.installGetText({ IGUI_TraditionalPreservationCore_PlaceAt = "%1°C (%2)", IGUI_TraditionalPreservationCore_StationPlace = "Place",
    IGUI_TraditionalPreservationCore_Place_AiredRoom = "Aired room", Test_SectionHolds = "Holds", Test_SectionList = "On it",
    Test_Title = "Test Info", IGUI_TraditionalPreservationCore_HeatDegrees = "%1°C",
    IGUI_TraditionalPreservationCore_AboutDays = "about %1 days", IGUI_TraditionalPreservationCore_Hours = "%1 hours",
    IGUI_TraditionalPreservationCore_UnderHour = "under an hour" })
H.installEvents()
H.installModData()

local realRequire = require
require = function(name)
    if name:find("^TraditionalPreservationCore/") then return realRequire(name) end
end

UIFont = { Small = "small" }
function getGameTime()
    return { getWorldAgeHours = function() return 300.5 end, getYear = function() return 1993 end, getMonth = function() return 6 end,
        getDay = function() return 20 end, getHour = function() return 14 end, getMinutes = function() return 5 end,
        getStartTimeOfDay = function() return 7 end }
end
function getTexture(name) return { name = name } end
function getCore() return { getScreenWidth = function() return 1920 end, getScreenHeight = function() return 1080 end } end
ISCollapsableWindow = H.class("ISCollapsableWindow")
ISCollapsableWindow.render = function() error("the frame drew") end

local Station = require "TraditionalPreservationCore/Station"
local UI = require "TraditionalPreservationCore/UI"
UI.placeName = function(place) return getText("IGUI_TraditionalPreservationCore_Place_" .. place) end
local InfoWindow = require "TraditionalPreservationCore/InfoWindow"
local StationReport = require "TraditionalPreservationCore/StationReport"

local function station(x, y, kind)
    local square = { getX = function() return x end, getY = function() return y end, getZ = function() return 0 end }
    return { kind = kind, getSquare = function() return square end, getObjectIndex = function() return 0 end }
end
function getCell()
    return { getGridSquare = function(_, x, y)
        for object in pairs(Station.trackers[1].tracked) do
            local square = object:getSquare()
            if square:getX() == x and square:getY() == y then return square end
        end
    end }
end

-- A window drawing every block a real one does, and a primitive of its own.
local TestWindow = InfoWindow:derive("TestWindow")
function TestWindow:new(playerObj, isoObject)
    local o = InfoWindow.new(self, playerObj, isoObject)
    o.title = getText("Test_Title")
    return o
end
function TestWindow:refresh() self.view = { pct = "74%" } end
function TestWindow:render()
    ISCollapsableWindow.render(self)
    local y = self:band("Drying", "1 of 2 lots dry", { 0, 0, 0 }, { 0, 0, 0 })
    y = self:stationBlock(y, "icon.png", "AiredRoom", 17.4, { { "Test_Rows", "two <LINE> lines" } })
    y = self:section(y, "Test_SectionHolds")
    self:drawRect(0, y, 10, 10, 1, 1, 1, 1)
    y = self:holds(y, { { kind = "tank", name = "Wort", amount = "6.0 L", state = self.view.pct .. ", 3d", heat = { celsius = 45 },
        arrow = "1 L/day" }, { kind = "cells", name = "Lots", amount = "60%" }, { kind = "slot", name = "Add Mother", arrow = "" },
        { kind = "slot", name = "Mother", amount = "2 layers", count = "2" }, { kind = "slot", name = "Next in 3.0 L", count = "+1" },
        { kind = "cells", name = "Heaps" },
        { kind = "cells", name = "Spiked", amount = "38", counts = { { "Item_Apple", 2 }, { "media/textures/Item_Carrots.png", 1 } } } }, "Some lore.")
    y = self:pieceListBlock(y, "Test_SectionList", "2 lots", { { name = "Yeast Cakes x6", text = "74%, 3d", warning = "Too hot" },
        { name = "Kefir Grains", text = "Dry", note = "smoked 2 times" } })
    y = self:buttonRow(y, { { title = "Take All (2)" } })
    self:drawNotes(y, { "a note" })
end

local BrokenWindow = InfoWindow:derive("BrokenWindow")
function BrokenWindow:refresh() error("no record") end

local tracker = Station.tracker({ sprites = {}, refresh = function() end })
local a, b1, b2, c = station(10, 20, "test"), station(30, 40, "big"), station(31, 40, "big"), station(5, 5, "broken")
for _, object in ipairs({ a, b1, b2, c }) do tracker.track(object) end
StationReport.add(TestWindow, function(object)
    if object.kind == "test" then return object end
    if object.kind == "big" then return b1 end   -- its record tile
end)
StationReport.add(BrokenWindow, function(object) return object.kind == "broken" and object or nil end)

local playerObj = { getX = function() return 12.6 end, getY = function() return 21.2 end, getZ = function() return 0 end }
local lines = StationReport.linesOf(TestWindow, playerObj, a)
local text = table.concat(lines, "\n")
check("the band as its word in capitals and its text", lines[1] == "DRYING: 1 of 2 lots dry")
check("the Station block's Place row", text:find("Place: 17°C (Aired room)", 1, true) ~= nil)
check("a window's own Station row, its rich text plain", text:find("Test_Rows: two / lines", 1, true) ~= nil)
check("a section's header", text:find("\nHolds:\n", 1, true) ~= nil)
check("a tank with its amount, state, heat and arrow", text:find("  Wort: 6.0 L, 74%, 3d, 45°C -> 1 L/day", 1, true) ~= nil)
check("cells with their amount", text:find("  Lots: 60%", 1, true) ~= nil)
check("an empty slot: what it says, no dangling colon", text:find("\n  Slot: Add Mother\n", 1, true) ~= nil)
check("a filled slot: its count and amount", text:find("  Slot: Mother (2), 2 layers", 1, true) ~= nil
    and text:find("  Slot: Next in 3.0 L (+1)", 1, true) ~= nil)
check("a holding with nothing to say: its name alone", text:find("\n  Heaps\n", 1, true) ~= nil)
check("counts as the item its icon names, then its count", text:find("  Spiked: 38, Apple x2, Carrots x1", 1, true) ~= nil)
check("the lore is left out", text:find("lore", 1, true) == nil)
check("the list's header and rows, a warning and a note", text:find("On it:\n2 lots\n  - Yeast Cakes x6: 74%, 3d [Too hot]\n"
    .. "  - Kefir Grains: Dry (smoked 2 times)", 1, true) ~= nil)
check("buttons and notes are left out", text:find("Take All", 1, true) == nil and text:find("a note", 1, true) == nil)
check("the frame is put back after", select(1, pcall(ISCollapsableWindow.render)) == false)

local _, recorded = StationReport.linesOf(TestWindow, playerObj, a)
check("the band kept as itself, a colour of the window's own as working", recorded.reportBand.word == "Drying"
    and recorded.reportBand.text == "1 of 2 lots dry" and recorded.reportBand.rank == 1)
check("the Station block's icon and the holdings' lines, slots left out", recorded.reportIcon == "icon.png"
    and #recorded.reportHolds == 4 and recorded.reportHolds[1]:find("^Wort: 6.0 L") ~= nil and recorded.reportHolds[2] == "Lots: 60%")
check("band ranks: idle 0 to at risk 3", InfoWindow.bandRank(InfoWindow.BAND_IDLE[1]) == 0
    and InfoWindow.bandRank(InfoWindow.BAND_WAITING[1]) == 2 and InfoWindow.bandRank(InfoWindow.BAND_AT_RISK[1]) == 3)
local found, class = StationReport.stationOf(b2)
check("stationOf: a tile of a two-tile station gives its record tile and its window", found == b1 and class == TestWindow
    and StationReport.stationOf({ kind = "crate" }) == nil)

-- A window that says its times through Core's formatters: each noted with its hours, said again as of later.
local TimedWindow = InfoWindow:derive("TimedWindow")
function TimedWindow:refresh() self.view = { left = UI.durationText(30) } end
function TimedWindow:render()
    local y = self:band("Fermenting", "ready in " .. UI.durationText(504), InfoWindow.BAND_WORKING[1], InfoWindow.BAND_WORKING[2])
    self:row(y, "Test_Rows", "next turn in " .. self.view.left)
    UI.hoursText(5)   -- said but not shown: not noted
end
local timedLines, timed = StationReport.linesOf(TimedWindow, playerObj, a)
check("the times the lines say, with their hours; the formatters put back", #timed.reportTimes == 2
    and timed.reportTimes[1].text == "30 hours" and timed.reportTimes[1].hours == 30
    and timed.reportTimes[2].text == "about 21 days" and timed.reportTimes[2].hours == 504
    and UI.durationText(504) == "about 21 days" and #StationReport.linesOf(TimedWindow, playerObj, a) == 2)
local aged, ranOut = StationReport.aged(timedLines, timed.reportTimes, 72)
check("three days on: about 18 days; the 30 hours run out and left as read", aged[1] == "FERMENTING: ready in about 18 days"
    and aged[2] == "Test_Rows: next turn in 30 hours" and ranOut)
aged, ranOut = StationReport.aged(timedLines, timed.reportTimes, 10)
check("ten hours on: 20 hours, nothing run out", aged[2] == "Test_Rows: next turn in 20 hours" and not ranOut)

local broken = StationReport.linesOf(BrokenWindow, playerObj, c)
check("a window that fails says so in its place", #broken == 1 and broken[1]:find("couldn't be read", 1, true) ~= nil)

function getWorld() return { getWorld = function() return "TPLongGame" end } end
local report = StationReport.text(playerObj)
check("the header: the save, the date and hours, the player", report:find("save TPLongGame", 1, true) ~= nil
    and report:find("In game: 1993-07-21 14:05, day 13 (hours=300.50)", 1, true) ~= nil
    and report:find("Player at 12, 21, 0", 1, true) ~= nil)
local clock = getGameTime
function getGameTime()
    local gameTime = clock()
    gameTime.getWorldAgeHours, gameTime.getHour, gameTime.getMinutes = function() return 3143.89 end, function() return 6 end,
        function() return 53 end
    return gameTime
end
check("the day as the calendar counts it: before 07:00 too", StationReport.text(playerObj):find("06:53, day 132 (hours=3143.89)", 1, true) ~= nil)
getGameTime = clock
local _, blocks = report:gsub("\n== ", "")
check("three stations: the two-tile one once", blocks == 3 and report:find("Stations loaded: 3", 1, true) ~= nil)
check("by title, then west to east", report:find("== BrokenWindow (5, 5, 0)", 1, true) < report:find("== Test Info (10, 20, 0)", 1, true)
    and report:find("== Test Info (10, 20, 0)", 1, true) < report:find("== Test Info (30, 40, 0)", 1, true))

-- A fluid that goes off in a world container that is no station (an Amphora of skim milk): a block of its own, what
-- it holds and how long it keeps; a station's own fluid isn't listed twice.
local FluidAgeing = require "TraditionalPreservationCore/FluidAgeing"
local KeepingTooltip = require "TraditionalPreservationCore/KeepingTooltip"
local Container = require "TraditionalPreservationCore/Container"
local milk = { isEmpty = function() return false end, getAmount = function() return 13 end,
    getPrimaryFluid = function() return { getTranslatedName = function() return "Cow's Skim Milk" end } end }
local amphora = { getFluidContainer = function() return milk end, getEntityDisplayName = function() return "Amphora" end,
    getModData = function() return {} end }
local stationWithMilk = a
stationWithMilk.getFluidContainer = function() return milk end
local plainCell, realKindIn, realLines, realFluidIn = getCell, FluidAgeing.fluidKindIn, KeepingTooltip.fluidLines, Container.fluidIn
FluidAgeing.fluidKindIn = function(container) return container == milk and {} or nil end
KeepingTooltip.fluidLines = function() return { "Fresh for about 9 days here, sours in about 14", "1°C (Open air), ages 0.10 days a day" } end
Container.fluidIn = function() return "SkimCowMilk" end
UI.fluidName = function() return "Cow's Skim Milk" end
function getCell()
    return { getGridSquare = function(_, x, y, z)
        local square = plainCell():getGridSquare(x, y, z)
        if x == 14 and y == 22 and z == 0 then
            return { getObjects = function() return H.list({ amphora }) end }
        end
        if square then square.getObjects = function() return H.list({ stationWithMilk }) end end
        return square
    end }
end
local withFluids = StationReport.text(playerObj)
check("a holder reading vanilla's placeholder name goes by its item (a bucket on the floor), not Generic Entity Name",
    (function()
        local was, wasT, wasI = GameEntity, Translator, instanceof
        GameEntity = { getDefaultEntityDisplayName = function() return "EC_Entity_DisplayName_Default" end }
        Translator = { getEntityText = function() return "Generic Entity Name" end }
        instanceof = function(o, class) return class == "IsoWorldInventoryObject" and o.getItem ~= nil end
        local bucket = { getEntityDisplayName = function() return "Generic Entity Name" end,
            getItem = function() return { getDisplayName = function() return "Bucket" end } end }
        local name = UI.holderName(bucket)
        GameEntity, Translator, instanceof = was, wasT, wasI
        return name == "Bucket"
    end)())
check("an Amphora of skim milk: its own block, what it holds, how long it keeps there",
    withFluids:find("== Amphora (14, 22, 0)\n  Holds: Cow's Skim Milk 13.0 L\n  Fresh for about 9 days here", 1, true) ~= nil, withFluids)
check("counted in the header apart from the stations", withFluids:find("Stations loaded: 3", 1, true) ~= nil
    and withFluids:find("Containers of a fluid that goes off, within 30 tiles: 1", 1, true) ~= nil)
getCell, FluidAgeing.fluidKindIn, KeepingTooltip.fluidLines, Container.fluidIn = plainCell, realKindIn, realLines, realFluidIn

local written = {}
function getPlayer() return playerObj end
function getFileWriter(name, create, append)
    written.name, written.append = name, append
    return { write = function(_, body) written.body = body end, close = function() written.closed = true end }
end
H.fire("OnSave")
check("written on save, by the save's name, not appended", written.name == "TraditionalPreservationStations_TPLongGame.txt"
    and written.append == false and written.closed and written.body == report)
local stored = {}
function getModStorage() return { writer = function(_, name)
    stored.name = name
    return { write = function(_, body) stored.body = body end, close = function() end }
end } end
H.fire("OnSave")
getModStorage = nil
check("from 42.23 written into Core's ModStorage folder", stored.name == "TraditionalPreservationStations_TPLongGame.txt"
    and stored.body == report)

H.done()
