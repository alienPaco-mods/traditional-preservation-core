-- Traditional Preservation core: the station report, a text file written on each save, of what every station's info
-- window would show now: its band, the Station block, what it holds and its list. Read-only: each station is brought
-- up to now as opening its window does, and nothing else changes. Only stations loaded at the save are in it (the
-- squares round the player), so a station far off is missing, not empty. For the long save's log:
-- _pzdev/longsave_snapshot.py copies it into the log's repo.
-- A window takes part with one line beside its class, the function giving the station it opens on for an object a
-- tracker holds (or nil), so a station of several tiles is reported once:
--     StationReport.add(ClothWindow, function(isoObject) return DryingCloth.isCloth(isoObject) and isoObject or nil end)
-- The window is made but never shown: its refresh runs, then its render with the blocks recording their text instead
-- of drawing (band, stationBlock, holds, pieceListBlock, bar, row); buttons, notes and the lore are left out.
local Station = require "TraditionalPreservationCore/Station"
local InfoWindow = require "TraditionalPreservationCore/InfoWindow"
local UI = require "TraditionalPreservationCore/UI"
local FluidAgeing = require "TraditionalPreservationCore/FluidAgeing"
local Container = require "TraditionalPreservationCore/Container"
local KeepingTooltip = require "TraditionalPreservationCore/KeepingTooltip"

local StationReport = {}

StationReport.FILE = "TraditionalPreservationStations_%s.txt"   -- in ~/Zomboid/Lua, by the save's folder name
StationReport.INDENT = "  "

local windows = {}

function StationReport.add(class, stationOf)
    table.insert(windows, { class = class, stationOf = stationOf })
end

-- The station an object a tracker holds is part of, and the window class it opens; nil for anything else.
function StationReport.stationOf(isoObject)
    for _, window in ipairs(windows) do
        local station = window.stationOf(isoObject)
        if station then return station, window.class end
    end
end

-- Text the windows mark up for the game's rich text, plain.
local function plain(text)
    text = tostring(text or "")
    return (text:gsub("%s*<LINE>%s*", " / "):gsub("%s*<[%u_]+[^>]*>%s*", " "))
end

local function joined(parts)
    local kept = {}
    for _, part in ipairs(parts) do
        if part ~= nil and part ~= "" then table.insert(kept, plain(part)) end
    end
    return table.concat(kept, ", ")
end

-- A counts entry ({ icon, count }, Holds' header) as text: the item its icon names, then its count ("Apple x2").
local function countText(entry)
    local icon, name = entry[1], nil
    if type(icon) == "string" then name = icon:gsub("^.*/", ""):gsub("%.png$", ""):gsub("^Item_", "") end
    return (name and name ~= "" and name .. " " or "") .. "x" .. tostring(entry[2])
end

-- A holding as one line: its name, amount, state, the line under it, heat, counts, and the rate on its arrow. A
-- starter's slot has no label in the window, its name is what it says ("Add Mother", "used"): "Slot: " and that,
-- its count in brackets.
local function holdingLine(holding)
    local parts = { holding.amount, holding.state, holding.under }
    local celsius = holding.kind == "heat" and holding.celsius or holding.heat and holding.heat.celsius
    if celsius then table.insert(parts, getText("IGUI_TraditionalPreservationCore_HeatDegrees", tostring(math.floor(celsius + 0.5)))) end
    for _, entry in ipairs(holding.counts or {}) do table.insert(parts, countText(entry)) end
    local line
    if holding.kind == "slot" then
        line = "Slot: " .. plain(holding.name)
        if holding.count then line = line .. " (" .. plain(holding.count) .. ")" end
        if #parts > 0 then line = line .. ", " .. joined(parts) end
    else
        local rest = joined(parts)
        line = plain(holding.name) .. (rest ~= "" and ": " .. rest or "")
    end
    if holding.arrow and holding.arrow ~= "" then line = line .. " -> " .. plain(holding.arrow) end
    return line
end

local function pieceLines(lines, labelText, rows)
    table.insert(lines, plain(labelText))
    for _, row in ipairs(rows or {}) do
        local line = "- " .. plain(row.name) .. ": " .. plain(row.text)
        if row.warning then line = line .. " [" .. plain(row.warning) .. "]" end
        if row.note then line = line .. " (" .. plain(row.note) .. ")" end
        table.insert(lines, StationReport.INDENT .. line)
    end
end

local function noop() end
-- The drawing an ISUIElement does through its Java object, which a window never shown hasn't got.
local DRAWING = { "drawText", "drawTextCentre", "drawTextRight", "drawTextZoomed", "drawRect", "drawRectBorder",
    "drawTexture", "drawTextureScaled", "drawTextureScaledAspect", "setHeight", "setWidth", "addChild" }

-- A window of class on station that records what its render shows into lines.
local function recorder(class, playerObj, station, lines)
    local window = class:new(playerObj, station)
    for _, name in ipairs(DRAWING) do window[name] = noop end
    local function add(text) table.insert(lines, text) end
    window.top = function() return 0 end
    -- The band also kept as itself, its colour as a rank (the Base Ledger sorts by it); the first a window draws.
    window.band = function(self, word, text, colour)
        add(string.upper(plain(word)) .. ": " .. plain(text))
        self.reportBand = self.reportBand or { word = plain(word), text = plain(text), rank = InfoWindow.bandRank(colour) }
        return 0
    end
    window.section = function(_, y, label)
        if label ~= "IGUI_TraditionalPreservationCore_SectionStation" then add(plain(getText(label)) .. ":") end
        return y
    end
    window.stationBlock = function(self, y, icon, place, celsius, rows, note)
        if type(icon) == "string" then self.reportIcon = icon end
        local Weather = require "TraditionalPreservationCore/Weather"
        for _, row in ipairs(InfoWindow.stationRows(place, celsius, rows, Weather.weatherModData().seasonTemperature, note)) do
            add(plain(row.label) .. ": " .. plain(row.value))
        end
        return y
    end
    window.holds = function(self, y, holdings)
        for _, holding in ipairs(holdings or {}) do
            local line = holdingLine(holding)
            add(StationReport.INDENT .. line)
            if holding.kind ~= "slot" then
                self.reportHolds = self.reportHolds or {}
                table.insert(self.reportHolds, line)
            end
        end
        return y
    end
    window.row = function(_, y, label, text) add(plain(getText(label)) .. ": " .. plain(text)) return y end
    window.placeRow = function(_, y, label, place, celsius)
        add(plain(getText(label)) .. ": " .. plain(UI.placeText(place, celsius)))
        return y
    end
    local function bar(labelText, share, text)
        add(plain(labelText) .. ": " .. (text and plain(text) or UI.percent(share or 0)))
    end
    window.bar = function(_, y, label, share, _, text) bar(getText(label), share, text) return y end
    window.barNamed = function(_, y, labelText, share, _, text) bar(labelText, share, text) return y end
    window.pieceListBlock = function(_, y, sectionLabel, labelText, rows)
        add(plain(getText(sectionLabel)) .. ":")
        pieceLines(lines, labelText, rows)
        return y
    end
    window.pieceList = function(_, y, label, rows) pieceLines(lines, getText(label), rows) return y end
    window.pieceListNamed = function(_, y, labelText, rows) pieceLines(lines, labelText, rows) return y end
    window.buttonRow = function(_, y) return y end
    window.dropZone = function(_, y) return y end
    window.drawNotes = noop
    return window
end

-- The times a window says, through Core's formatters, and how many hours each unit of the first argument is: while
-- a window is read, each call is noted with the text it gave, so the Base Ledger can say the same phrase later for
-- the time left (StationReport.aged). Only the outermost call: durationText and keepTime go through hoursText.
StationReport.TIMED = { durationText = 1, shortDuration = 1, hoursText = 1, timeText = 1, keepTime = 24 }

local function noteTimes(times)
    local saved, depth = {}, 0
    for name, hoursEach in pairs(StationReport.TIMED) do
        local formatter = UI[name]
        saved[name] = formatter
        UI[name] = function(amount, ...)
            depth = depth + 1
            local ok, text = pcall(formatter, amount, ...)
            depth = depth - 1
            if not ok then error(text, 0) end
            if depth == 0 and type(amount) == "number" and type(text) == "string" then
                table.insert(times, { text = plain(text), hours = amount * hoursEach, formatter = name, key = (...) })
            end
            return text
        end
    end
    return function()
        for name, formatter in pairs(saved) do UI[name] = formatter end
    end
end

-- The noted times that show in the lines, each text once.
local function shownTimes(times, lines)
    local shown, seen = {}, {}
    local text = table.concat(lines, "\n")
    for _, time in ipairs(times) do
        if time.text ~= "" and not seen[time.text] and text:find(time.text, 1, true) then
            seen[time.text] = true
            table.insert(shown, time)
        end
    end
    return shown
end

-- What class's window on station shows, as lines, and the window; one line saying why if it couldn't be read. The
-- window keeps its band as reportBand, the times its lines say as reportTimes ({ text, hours, formatter, key }), its
-- Station block's icon (a texture's name) as reportIcon and its holdings' lines, slots left out, as reportHolds.
function StationReport.linesOf(class, playerObj, station)
    local lines, times = {}, {}
    local frame = ISCollapsableWindow.render
    ISCollapsableWindow.render = noop   -- the title bar and frame: drawing only
    local restore = noteTimes(times)
    local ok, result = pcall(function()
        local window = recorder(class, playerObj, station, lines)
        window:refresh()
        class.render(window)
        return window
    end)
    restore()
    ISCollapsableWindow.render = frame
    if not ok then return { "(couldn't be read: " .. tostring(result) .. ")" }, nil end
    result.reportTimes = shownTimes(times, lines)
    return lines, result
end

-- Lines read hoursAgo hours ago, said as of now: each noted time the hours less, through the formatter that said it.
-- A time run out is left as it was; ranOut tells the window ("probably ready now"). Lines with no noted time stay.
function StationReport.aged(lines, times, hoursAgo)
    local aged, ranOut = {}, false
    for index, line in ipairs(lines) do
        for _, time in ipairs(times or {}) do
            local start = line:find(time.text, 1, true)
            if start then
                local left = time.hours - hoursAgo
                if left <= 0 then
                    ranOut = true
                else
                    local formatter = UI[time.formatter]
                    local amount = left / StationReport.TIMED[time.formatter]
                    local ok, text = pcall(formatter, amount, time.key)
                    if ok and type(text) == "string" then
                        line = line:sub(1, start - 1) .. plain(text) .. line:sub(start + #time.text)
                    end
                end
            end
        end
        aged[index] = line
    end
    return aged, ranOut
end

-- Each loaded station once, with the window it opens: { station, class }, by the window's title then west to
-- east, north to south, level.
local function found()
    local stations, seen = {}, {}
    Station.eachLoaded(function(isoObject)
        local station, class = StationReport.stationOf(isoObject)
        if station and not seen[station] then
            seen[station] = true
            table.insert(stations, { station = station, class = class })
        end
    end)
    return stations
end

-- Fluids that go off (FluidAgeing: milk, kefir, blood, wort) in a world container that is no station (an Amphora, a
-- rain barrel, a bucket on the floor), FLUID_REACH tiles round the player on their floor and the ones next to it
-- (user, 2026-12-17: the skim milk in the long save's Amphora). Each its own block: what it holds and, as an
-- item's keeping lines say, how long it keeps there. Read-only: the forecast doesn't move its record.
StationReport.FLUID_REACH = 30

local function fluidName(container)
    local name = Container.fluidIn(container)
    if name then return UI.fluidName(name) end
    local fluid = container:getPrimaryFluid()
    return fluid and fluid:getTranslatedName() or "?"
end

local function holderName(isoObject)
    if isoObject.getEntityDisplayName then
        local ok, name = pcall(isoObject.getEntityDisplayName, isoObject)
        if ok and name and name ~= "" then return name end
    end
    if instanceof(isoObject, "IsoWorldInventoryObject") and isoObject:getItem() then return isoObject:getItem():getDisplayName() end
    return isoObject:getObjectName() or "Container"
end

local function fluidBlocks(playerObj, stations)
    local blocks, cell = {}, getCell()
    local px, py, pz = math.floor(playerObj:getX()), math.floor(playerObj:getY()), math.floor(playerObj:getZ())
    local reach = StationReport.FLUID_REACH
    for z = pz - 1, pz + 1 do
        for x = px - reach, px + reach do
            for y = py - reach, py + reach do
                local square = cell:getGridSquare(x, y, z)
                local objects = square and square:getObjects()
                for i = 0, objects and objects:size() - 1 or -1 do
                    local isoObject = objects:get(i)
                    local ok, container = pcall(Container.of, isoObject)
                    if ok and container and not stations[isoObject] and FluidAgeing.fluidKindIn(container) then
                        local lines = { string.format("Holds: %s %.1f L", fluidName(container), container:getAmount()) }
                        for _, line in ipairs(KeepingTooltip.fluidLines(isoObject) or {}) do table.insert(lines, plain(line)) end
                        table.insert(blocks, { title = holderName(isoObject), x = x, y = y, z = z, lines = lines })
                    end
                end
            end
        end
    end
    return blocks
end

local function where(station)
    local square = station:getSquare()
    return square:getX(), square:getY(), square:getZ()
end

-- The day of the game as the calendar counts it, the first day 1: the world's hours count from the start's time of
-- day (07:00), so whole 24-hour spans alone fall a day behind before that hour.
local function calendarDay(gameTime, hours)
    return math.floor((hours + gameTime:getStartTimeOfDay()) / 24) + 1
end

-- The report's text: a header, then a block a station.
function StationReport.text(playerObj)
    local gameTime = getGameTime()
    local hours = gameTime:getWorldAgeHours()
    local blocks, stations = {}, {}
    for _, entry in ipairs(found()) do
        stations[entry.station] = true
        local lines, window = StationReport.linesOf(entry.class, playerObj, entry.station)
        local x, y, z = where(entry.station)
        local title = plain(window and window.title or entry.class.Type or "?")
        table.insert(blocks, { title = title, x = x, y = y, z = z, lines = lines })
    end
    local stationCount = #blocks
    local ok, fluids = pcall(fluidBlocks, playerObj, stations)
    for _, block in ipairs(ok and fluids or {}) do table.insert(blocks, block) end
    table.sort(blocks, function(a, b)
        if a.title ~= b.title then return a.title < b.title end
        if a.x ~= b.x then return a.x < b.x end
        if a.y ~= b.y then return a.y < b.y end
        return a.z < b.z
    end)
    local out = {
        "Traditional Preservation stations, save " .. tostring(getWorld():getWorld()),
        string.format("In game: %04d-%02d-%02d %02d:%02d, day %d (hours=%.2f)", gameTime:getYear(), gameTime:getMonth() + 1,
            gameTime:getDay() + 1, gameTime:getHour(), gameTime:getMinutes(), calendarDay(gameTime, hours), hours),
        string.format("Player at %d, %d, %d", math.floor(playerObj:getX()), math.floor(playerObj:getY()), math.floor(playerObj:getZ())),
        string.format("Stations loaded: %d (a station far from the player isn't loaded and isn't listed)", stationCount),
        string.format("Containers of a fluid that goes off, within %d tiles: %d", StationReport.FLUID_REACH, #blocks - stationCount),
    }
    for _, block in ipairs(blocks) do
        table.insert(out, "")
        table.insert(out, string.format("== %s (%d, %d, %d)", block.title, block.x, block.y, block.z))
        for _, line in ipairs(block.lines) do table.insert(out, StationReport.INDENT .. line) end
    end
    return table.concat(out, "\n") .. "\n"
end

function StationReport.write()
    local playerObj = getPlayer()
    if not playerObj then return end
    local ok, text = pcall(StationReport.text, playerObj)
    if not ok then text = "Traditional Preservation stations: the report failed: " .. tostring(text) .. "\n" end
    local writer = getFileWriter(string.format(StationReport.FILE, tostring(getWorld():getWorld())), true, false)
    writer:write(text)
    writer:close()
end

Events.OnSave.Add(StationReport.write)

return StationReport
