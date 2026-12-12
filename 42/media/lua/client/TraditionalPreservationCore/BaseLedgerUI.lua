-- Traditional Preservation core: the Base Ledger's desk and its window (ROADMAP section 12; mocks
-- art/base_ledger_info_mock.png, art/base_ledger_farm_mock.png). The window lists what the ledger noted within the
-- desk's reach (BaseLedger, BaseLedgerLook, BaseLedgerFarm), as last seen and said as of now (BaseLedgerBook): a Ledger
-- block (Place, Reach, Entries, Seen), then Upcoming work, gathering every tab's (user, session 96: Now, within 24
-- hours, within 7 days, later, Watch; each line tagged with its tab; at most UPCOMING_LINES), then four tabs, each
-- section of which folds (hide / show at its header's right).
--   Stations  by band, At risk, Waiting, Working, Idle (folded to one line of names until shown): each row its outline
--             icon, name, room and when seen, its band word in the band's colour with its text, its first holding
--   Larder    the kcal noted by why they keep, what goes off within 48 hours, what is stale or rotten, the
--             containers not looked in, then Keeping, soonest first and Not ageing where it is, as a table
--   Crops     Harvest (now, within 7 days, later), then the plots soonest first: phase, harvest, seed window, water,
--             where each lies from the desk and what it needs, only what crop info showed at the Farming level then
--   Animals   a section a pen (troughs, when seen), each kind with its count by type, then Pregnant (with the month
--             it is about due), Udder and Care, only what animal info showed at the Animal Care level then
-- Hovering a row shows where it is, when it was seen and more. The body under the tabs scrolls with the mouse wheel
-- once the window reaches MAX_HEIGHT.
-- The desk keeps out of a door's front, as every TP station does.
local Tiles = require "TraditionalPreservationCore/Tiles"
local UI = require "TraditionalPreservationCore/UI"
local InfoWindow = require "TraditionalPreservationCore/InfoWindow"
local BaseLedger = require "TraditionalPreservationCore/BaseLedger"
local BaseLedgerBook = require "TraditionalPreservationCore/BaseLedgerBook"
local Weather = require "TraditionalPreservationCore/Weather"

local BaseLedgerUI = {}

local KEY = "IGUI_TraditionalPreservationCore_"
local LEDGER = KEY .. "Ledger"
local ICON = "media/textures/Item_BaseLedger.png"

local function say(name, ...)
    return UI.say(LEDGER .. name, ...)
end

UI.keepDoorsFree(Tiles.LEDGERS)

local DESKS = {}
for _, name in ipairs(Tiles.LEDGERS) do DESKS[name] = true end

function BaseLedgerUI.isDesk(isoObject)
    local sprite = isoObject and isoObject:getSprite()
    return sprite ~= nil and DESKS[sprite:getName()] == true
end

-- The look (mock): the band colours by rank, the tabs, the hover popup.
BaseLedgerUI.WIDTH = 600   -- user, session 96: wider than the mock's 480
BaseLedgerUI.MAX_HEIGHT = 900   -- and never more than MAX_SCREEN of the screen's height
BaseLedgerUI.MAX_SCREEN = 0.8
BaseLedgerUI.ROW_ICON = 24      -- a station row's outline icon
BaseLedgerUI.ROW_GAP = 6        -- between station rows
BaseLedgerUI.TAB_PAD = 8        -- either side of a tab's title
BaseLedgerUI.TAB_GAP = 2
BaseLedgerUI.TAB_OPEN = { 0.25, 0.25, 0.25 }
BaseLedgerUI.TAB_SHUT = { 0.08, 0.08, 0.08 }
BaseLedgerUI.MARK = 6           -- a band header's colour square
BaseLedgerUI.SCROLL_LINES = 3   -- a mouse wheel's notch
BaseLedgerUI.POPUP_PAD = 6
BaseLedgerUI.HOVER = 0.08       -- a row's light under the mouse
BaseLedgerUI.ROOM_COLOUR = { 0.55, 0.55, 0.55 }
BaseLedgerUI.FROZEN_COLOUR = { 0.45, 0.65, 0.9 }
BaseLedgerUI.SOON_COLOUR = InfoWindow.BAND_WAITING[1]
BaseLedgerUI.SPOILED_COLOUR = { 0.8, 0.4, 0.33 }

local BANDS = { [3] = InfoWindow.BAND_AT_RISK[1], [2] = InfoWindow.BAND_WAITING[1], [1] = InfoWindow.BAND_WORKING[1],
    [0] = InfoWindow.BAND_IDLE[1] }
local BAND_NAMES = { [3] = "AtRisk", [2] = "Waiting", [1] = "Working", [0] = "Idle" }

-- What the player chose, kept while the game runs: the tab open and the sections folded, by key (user, session 96:
-- every section folds). Idle starts folded, to its one line of names.
local chosen = { tab = "stations", folded = { Idle = true } }

local LedgerWindow = InfoWindow:derive("TraditionalPreservationCoreLedgerWindow")
BaseLedgerUI.Window = LedgerWindow

function LedgerWindow:new(playerObj, desk)
    local o = InfoWindow.new(self, playerObj, desk)
    o.title = getText("IGUI_TraditionalPreservationCore_LedgerTitle")
    o.scroll = 0
    return o
end

function LedgerWindow.open(playerObj, desk)
    InfoWindow.open(LedgerWindow, playerObj, desk)
end

-- "seen 3 h ago": just now under an hour, hours up to two days, then days.
function BaseLedgerUI.seenText(hoursAgo)
    if hoursAgo < 1 then return say("SeenNow") end
    if hoursAgo <= 48 then return say("SeenHours", string.format("%.0f", math.floor(hoursAgo))) end
    return say("SeenDays", string.format("%.0f", math.floor(hoursAgo / 24)))
end

-- The window's view: the notes within the desk's reach, read as of now.
function LedgerWindow:refresh()
    local square = self.station:getSquare()
    if not square then return end
    local now = getGameTime():getWorldAgeHours()
    local kept = BaseLedgerBook.within(BaseLedger.kept(), { x = square:getX(), y = square:getY() })
    local stations = BaseLedgerBook.stations(kept, now)
    local plots = BaseLedgerBook.plots(kept, now, { x = square:getX(), y = square:getY() })
    local pens = BaseLedgerBook.pens(kept)
    local animals = 0
    for _ in pairs(kept.animals) do animals = animals + 1 end
    local Fire = require "TraditionalPreservationCore/Fire"
    local place = Fire.placeOf(self.station)
    self.ledgerView = { stations = stations, byRank = BaseLedgerBook.byRank(stations), plots = plots, pens = pens,
        animals = animals, work = BaseLedgerBook.work(stations, plots, pens), larder = BaseLedgerBook.larder(kept, now),
        coverage = BaseLedgerBook.coverage(kept, now), place = place,
        temperature = Weather.placeTemperature(Weather.weatherModData(), place) }
end

local function colour(ui, text, x, y, rgb, font)
    ui:drawText(text, x, y, rgb[1], rgb[2], rgb[3], 1, font or UIFont.Small)
end

local function width(text)
    return getTextManager():MeasureStringX(UIFont.Small, text)
end

-- text cut with "..." to fit room.
local function fit(text, room)
    if width(text) <= room then return text end
    while #text > 1 and width(text .. "...") > room do text = text:sub(1, -2) end
    return text .. "..."
end

-- A row the mouse can rest on: its top and bottom in the window and its popup's lines.
local function target(window, top, bottom, lines)
    if not window.drawingFixed and (bottom < window.bodyTop or top > window.bodyBottom) then return end
    table.insert(window.targets, { top = top, bottom = bottom, lines = lines })
end

-- A click spot (a tab, a fold's word): { left, top, right, bottom, onClick }.
local function spot(window, left, top, right, bottom, onClick)
    table.insert(window.spots, { left = left, top = top, right = right, bottom = bottom, onClick = onClick })
end

-- A section's header, with a word at its right that folds it ("hide" / "show"); key names its fold in chosen.
-- Returns the y under it and whether it is folded.
local function foldHeader(window, y, key, label, mark)
    local folded = chosen.folded[key] == true
    local function onClick() chosen.folded[key] = not folded end
    y = y + InfoWindow.SECTION_GAP
    local lineHeight = InfoWindow.lineHeight()
    local x = InfoWindow.PADDING
    if mark then
        window:drawRect(x, y + math.floor((lineHeight - BaseLedgerUI.MARK) / 2), BaseLedgerUI.MARK, BaseLedgerUI.MARK, 1,
            mark[1], mark[2], mark[3])
        x = x + BaseLedgerUI.MARK + 4
    end
    local text = string.upper(label)
    colour(window, text, x, y, mark or InfoWindow.HEADER_COLOUR)
    local right = window.width - InfoWindow.PADDING
    local word = getText(folded and "IGUI_TraditionalPreservationCore_LedgerShow" or "IGUI_TraditionalPreservationCore_LedgerHide")
    local wordX = right - width(word)
    colour(window, word, wordX, y, InfoWindow.HEADER_COLOUR)
    spot(window, wordX - 4, y - 2, right, y + lineHeight + 2, onClick)
    local lineX = x + width(text) + InfoWindow.HEADER_SPACE
    local hair = InfoWindow.HAIRLINE
    window:drawRect(lineX, y + math.floor(lineHeight / 2), wordX - 8 - lineX, 1, 1, hair[1], hair[2], hair[3])
    return y + lineHeight + InfoWindow.HEADER_GAP, folded
end

local function wrappedLines(window, text, room)
    return InfoWindow.valueLines(window, text, room)
end

-- The lines a station's popup shows: name and room, the tile, when seen, then its window's lines as of now.
local function stationPopup(station)
    local lines = { station.title .. (station.room and " (" .. station.room .. ")" or ""),
        say("PopupTile", tostring(station.x), tostring(station.y), tostring(station.z), BaseLedgerUI.seenText(station.hoursAgo)) }
    for _, line in ipairs(station.lines) do table.insert(lines, line) end
    if station.ranOut then table.insert(lines, getText("IGUI_TraditionalPreservationCore_LedgerReadyNow")) end
    return lines
end

-- A station's band text as of now: "probably ready now" once its time ran out.
local function bandText(station)
    if station.ranOut then return getText("IGUI_TraditionalPreservationCore_LedgerReadyNow") end
    return station.text
end

-- A station row: icon, name, room and when seen; the band word in its colour and the band text; the note.
local function stationRow(window, y, station)
    local lineHeight = InfoWindow.lineHeight()
    local left, right = InfoWindow.PADDING, window.width - InfoWindow.PADDING
    local top = y
    local textX = left + BaseLedgerUI.ROW_ICON + 8
    if station.icon then
        local texture = getTexture(station.icon)
        if texture then window:drawTextureScaledAspect(texture, left, y + 2, BaseLedgerUI.ROW_ICON, BaseLedgerUI.ROW_ICON, 1, 1, 1, 1) end
    end
    local seen = BaseLedgerUI.seenText(station.hoursAgo)
    colour(window, seen, right - width(seen), y, InfoWindow.HEADER_COLOUR)
    InfoWindow.drawBoldCentre(window, station.title, textX + InfoWindow.boldWidth(station.title) / 2, y, InfoWindow.VALUE_COLOUR)
    if station.room then colour(window, station.room, textX + InfoWindow.boldWidth(station.title) + 8, y, BaseLedgerUI.ROOM_COLOUR) end
    y = y + lineHeight
    local word = station.word ~= "" and station.word or nil
    local wordWidth = word and InfoWindow.boldWidth(word) + 6 or 0
    if word then InfoWindow.drawBoldCentre(window, word, textX + (wordWidth - 6) / 2, y, BANDS[station.rank] or BANDS[1]) end
    for _, line in ipairs(wrappedLines(window, bandText(station), right - textX - wordWidth)) do
        colour(window, line, textX + wordWidth, y, InfoWindow.VALUE_COLOUR)
        y = y + lineHeight
    end
    if station.note then
        colour(window, fit(station.note, right - textX), textX, y, InfoWindow.NOTE_COLOUR)
        y = y + lineHeight
    end
    target(window, top - 2, y + 2, stationPopup(station))
    return y + BaseLedgerUI.ROW_GAP
end

-- A plot's place in words: "11 tiles east", "here".
local function plotWhere(plot)
    if not plot.direction then return getText("IGUI_TraditionalPreservationCore_LedgerHere") end
    return say("Bearing", tostring(plot.tiles), getText(LEDGER .. "Dir" .. plot.direction))
end

-- A pen's name, or "Outside a pen".
local function penName(pen)
    return pen.name or getText("IGUI_TraditionalPreservationCore_LedgerNoPen")
end

-- A month (0 to 11) as its name.
local function monthName(month)
    return getText(LEDGER .. "Month" .. tostring((month or 0) + 1))
end

local function timeText(hours)
    return BaseLedgerBook.daysText(hours / 24)
end

local function pestText(plot)
    local parts = {}
    for pest, count in pairs(plot.pests or {}) do table.insert(parts, count .. " " .. pest) end
    table.sort(parts)
    return table.concat(parts, ", ")
end

-- An Upcoming line's text for one piece of work (BaseLedgerBook.work).
function BaseLedgerUI.workText(entry)
    local what, plot, pen, kind = entry.what, entry.plot, entry.pen, entry.kind
    if what == "ranOut" then return entry.station.title .. ": " .. getText("IGUI_TraditionalPreservationCore_LedgerReadyNow") end
    if what == "station" then return entry.station.title .. ": " .. entry.station.text end
    if what == "ready" then return say("WorkReady", tostring(entry.count), plot.name, plotWhere(plot)) end
    if what == "thirsty" then return say("WorkThirsty", tostring(entry.count), plot.name, plot.water or "", plotWhere(plot)) end
    if what == "pests" then return say("WorkPests", plot.name, pestText(plot), plotWhere(plot)) end
    if what == "harvest" then
        return say("WorkHarvest", tostring(plot.count - plot.readyNow - plot.gone), plot.name, timeText(entry.hours), plotWhere(plot))
    end
    if what == "rot" then return say("WorkRot", tostring(plot.count), plot.name, timeText(entry.hours), plotWhere(plot)) end
    if what == "feed" then return say("WorkNoFeed", penName(pen)) end
    if what == "water" then return say("WorkNoWater", penName(pen)) end
    if what == "pregnant" then
        local pregnant = entry.pregnant
        return say("WorkPregnant", penName(pen), pregnant.name or kind.kind, pregnant.word, monthName(pregnant.dueMonth))
    end
    local words = { hungry = "IGUI_Animal_Underfed", thirstyAnimals = "IGUI_Animal_Thirsty", sick = "IGUI_Animal_Sickly",
        milk = "IGUI_Animal_UdderReady" }
    return say("WorkAnimals", penName(pen), tostring(entry.count), kind.kind, getText(words[what]))
end

BaseLedgerUI.TAB_COLOURS = { stations = InfoWindow.LABEL_COLOUR, crops = InfoWindow.BAND_WORKING[1],
    animals = InfoWindow.BAND_WAITING[1] }
BaseLedgerUI.UPCOMING_LINES = 12   -- the block above the tabs shows at most this many lines; the rest as "and N more"

-- Upcoming work, above the tabs (user, session 96: it gathers every tab's): Now, within 24 hours, within 7 days,
-- later, Watch; each line tagged with its tab. Folded, one line of counts.
local function upcomingBlock(window, y, work)
    local spans = { { "UpcomingNow", work.now }, { "UpcomingDay", work.day }, { "UpcomingWeek", work.week },
        { "UpcomingLater", work.later }, { "UpcomingWatch", work.watch } }
    local folded
    y, folded = foldHeader(window, y, "upcoming", getText("IGUI_TraditionalPreservationCore_LedgerUpcoming"))
    local lineHeight = InfoWindow.lineHeight()
    if folded then
        local counts = {}
        for _, span in ipairs(spans) do
            if #span[2] > 0 then table.insert(counts, getText(LEDGER .. span[1]) .. ": " .. #span[2]) end
        end
        colour(window, #counts > 0 and table.concat(counts, ";  ") or getText(LEDGER .. "UpcomingNone"), InfoWindow.PADDING, y,
            InfoWindow.HEADER_COLOUR)
        return y + lineHeight
    end
    local labelWidth = 0
    for _, span in ipairs(spans) do labelWidth = math.max(labelWidth, width(getText(LEDGER .. span[1]))) end
    local tagWidth = 0
    for _, tab in ipairs({ "TabNameStations", "TabNameCrops", "TabNameAnimals" }) do tagWidth = math.max(tagWidth, width(getText(LEDGER .. tab))) end
    local x = InfoWindow.PADDING + labelWidth + InfoWindow.LABEL_GAP
    local textX, right = x + tagWidth + 8, window.width - InfoWindow.PADDING
    local shown, total, any = 0, 0, false
    for _, span in ipairs(spans) do total = total + #span[2] end
    for index, span in ipairs(spans) do
        if #span[2] > 0 and shown < BaseLedgerUI.UPCOMING_LINES then
            any = true
            colour(window, getText(LEDGER .. span[1]), InfoWindow.PADDING, y,
                index == 1 and BaseLedgerUI.SOON_COLOUR or InfoWindow.LABEL_COLOUR)
            for _, entry in ipairs(span[2]) do
                if shown >= BaseLedgerUI.UPCOMING_LINES then break end
                shown = shown + 1
                local tag = getText(LEDGER .. "TabName" .. entry.tab:sub(1, 1):upper() .. entry.tab:sub(2))
                colour(window, tag, x, y, BaseLedgerUI.TAB_COLOURS[entry.tab] or InfoWindow.LABEL_COLOUR)
                colour(window, fit(BaseLedgerUI.workText(entry), right - textX), textX, y, InfoWindow.NOTE_COLOUR)
                if entry.station then target(window, y, y + lineHeight, stationPopup(entry.station)) end
                y = y + lineHeight
            end
            y = y + 2
        end
    end
    if shown < total then
        colour(window, say("UpcomingMore", tostring(total - shown)), textX, y, InfoWindow.HEADER_COLOUR)
        y = y + lineHeight
    end
    if not any then
        colour(window, getText(LEDGER .. "UpcomingNone"), InfoWindow.PADDING, y, InfoWindow.NOTE_COLOUR)
        y = y + lineHeight
    end
    colour(window, getText("IGUI_TraditionalPreservationCore_LedgerEstimated"), InfoWindow.PADDING, y, InfoWindow.HEADER_COLOUR)
    return y + lineHeight
end

-- The idle stations folded to one line: their names, a count after a repeated one, the rest as "and N more".
BaseLedgerUI.IDLE_NAMES = 4

function BaseLedgerUI.idleLine(stations)
    local counts, order = {}, {}
    for _, station in ipairs(stations) do
        if not counts[station.title] then table.insert(order, station.title) end
        counts[station.title] = (counts[station.title] or 0) + 1
    end
    local parts = {}
    for index, title in ipairs(order) do
        if index > BaseLedgerUI.IDLE_NAMES then break end
        table.insert(parts, counts[title] > 1 and title .. " (" .. counts[title] .. ")" or title)
    end
    local more = 0
    for index = BaseLedgerUI.IDLE_NAMES + 1, #order do more = more + counts[order[index]] end
    if more > 0 then return say("IdleMore", table.concat(parts, ", "), tostring(more)) end
    return table.concat(parts, ", ")
end

local function stationsTab(window, y, view)
    local lineHeight = InfoWindow.lineHeight()
    if #view.stations == 0 then
        y = y + InfoWindow.SECTION_GAP
        for _, line in ipairs(wrappedLines(window, getText("IGUI_TraditionalPreservationCore_LedgerNoStations"),
            window.width - InfoWindow.PADDING * 2)) do
            colour(window, line, InfoWindow.PADDING, y, InfoWindow.NOTE_COLOUR)
            y = y + lineHeight
        end
        return y
    end
    for _, rank in ipairs(BaseLedgerBook.RANKS) do
        local group = view.byRank[rank]
        local label = say(BAND_NAMES[rank], tostring(#group))
        local folded
        y, folded = foldHeader(window, y, BAND_NAMES[rank], label, BANDS[rank])
        if rank == 0 then
            if not folded then
                for _, station in ipairs(group) do y = stationRow(window, y, station) end
            elseif #group > 0 then
                for _, line in ipairs(wrappedLines(window, BaseLedgerUI.idleLine(group), window.width - InfoWindow.PADDING * 3)) do
                    colour(window, line, InfoWindow.PADDING * 2, y, InfoWindow.HEADER_COLOUR)
                    y = y + lineHeight
                end
            end
        elseif not folded then
            if #group == 0 then
                colour(window, getText(LEDGER .. "Nothing" .. BAND_NAMES[rank]), InfoWindow.PADDING * 2, y, InfoWindow.HEADER_COLOUR)
                y = y + lineHeight
            end
            for _, station in ipairs(group) do y = stationRow(window, y, station) end
        end
    end
    return y
end

-- The lines a food row's popup shows: count, name and kcal; where and when seen; how it keeps here, at 1x, in a
-- basement.
local function foodPopup(row, now)
    local store = row.store
    local lines = { say("PopupFood", tostring(row.count), row.name, BaseLedgerBook.kcalText(row.kcal)),
        say("PopupWhere", row.holder or row.where, tostring(store.x), tostring(store.y), tostring(store.z),
            BaseLedgerUI.seenText(math.max(now - (row.seenAt or now), 0))) }
    if row.rotten or (row.rottenDays and row.rottenDays <= 0) then
        table.insert(lines, getText("IGUI_TraditionalPreservationCore_LedgerPopupRotten"))
    elseif row.keepsForever then
        table.insert(lines, getText("IGUI_TraditionalPreservationCore_LedgerPopupForever"))
    elseif row.notAgeing then
        table.insert(lines, getText("IGUI_TraditionalPreservationCore_LedgerPopupFrozen"))
    else
        table.insert(lines, say("PopupHere", BaseLedgerBook.daysText(row.staleDays), BaseLedgerBook.daysText(row.rottenDays)))
    end
    if row.baseRottenDays then
        table.insert(lines, say("PopupBase", BaseLedgerBook.daysText(row.baseStaleDays), BaseLedgerBook.daysText(row.baseRottenDays)))
    end
    if row.basementRottenDays then
        table.insert(lines, say("PopupBasement", BaseLedgerBook.daysText(row.basementStaleDays), BaseLedgerBook.daysText(row.basementRottenDays)))
    elseif row.baseRottenDays and not row.keepsForever then
        table.insert(lines, getText("IGUI_TraditionalPreservationCore_LedgerPopupBasementSame"))
    end
    return lines
end

-- Recorded provisions: the kcal by why they keep, each with its share, the total and the share that depends on cold.
local function totalsBlock(window, y, totals)
    local folded
    y, folded = foldHeader(window, y, "provisions", getText("IGUI_TraditionalPreservationCore_LedgerProvisions"))
    if folded then return y end
    local lineHeight = InfoWindow.lineHeight()
    if totals.total <= 0 then
        colour(window, getText("IGUI_TraditionalPreservationCore_LedgerNoFood"), InfoWindow.PADDING, y, InfoWindow.NOTE_COLOUR)
        return y + lineHeight
    end
    local kcalX = InfoWindow.PADDING + math.floor((window.width - InfoWindow.PADDING * 2) * 0.4)
    local shareX = kcalX + 110
    for _, part in ipairs({ { "frozen", "TotalFrozen", BaseLedgerUI.FROZEN_COLOUR }, { "powered", "TotalPowered", BaseLedgerUI.FROZEN_COLOUR },
        { "forever", "TotalForever" }, { "other", "TotalOther" } }) do
        local kcal = totals[part[1]]
        colour(window, getText(LEDGER .. part[2]), InfoWindow.PADDING, y, InfoWindow.LABEL_COLOUR)
        colour(window, say("Kcal", BaseLedgerBook.kcalText(kcal)), kcalX, y, kcal > 0 and part[3] or InfoWindow.VALUE_COLOUR)
        colour(window, UI.percent(kcal / totals.total), shareX, y, InfoWindow.HEADER_COLOUR)
        y = y + lineHeight
    end
    colour(window, getText("IGUI_TraditionalPreservationCore_LedgerTotal"), InfoWindow.PADDING, y, InfoWindow.LABEL_COLOUR)
    InfoWindow.drawBoldCentre(window, say("Kcal", BaseLedgerBook.kcalText(totals.total)),
        kcalX + InfoWindow.boldWidth(say("Kcal", BaseLedgerBook.kcalText(totals.total))) / 2, y, InfoWindow.VALUE_COLOUR)
    local cold = (totals.frozen + totals.powered) / totals.total
    if cold > 0 then colour(window, say("DependsOnCold", UI.percent(cold)), shareX, y, BaseLedgerUI.SOON_COLOUR) end
    return y + lineHeight
end

-- A Larder list: a label, then each row's name with a coloured word and where under it.
local function larderList(window, y, label, rows, wordOf, wordColour, now)
    local lineHeight = InfoWindow.lineHeight()
    local layout = window:layoutFor(label)
    local x, right = InfoWindow.PADDING + layout.labelWidth, window.width - InfoWindow.PADDING
    colour(window, label, InfoWindow.PADDING, y, InfoWindow.LABEL_COLOUR)
    for _, row in ipairs(rows) do
        local top = y
        local name = (row.count > 1 and row.count .. " " or "") .. row.name
        colour(window, fit(name, right - x), x, y, InfoWindow.VALUE_COLOUR)
        y = y + lineHeight
        local word = wordOf(row)
        colour(window, word, x, y, wordColour)
        colour(window, fit(row.where, right - x - width(word) - 8), x + width(word) + 8, y, InfoWindow.HEADER_COLOUR)
        y = y + lineHeight
        target(window, top, y, foodPopup(row, now))
    end
    return y + InfoWindow.ROW_GAP
end

-- The Keeping table's columns, as shares of the room: the food, kcal, stale, rotten, where.
BaseLedgerUI.COLUMNS = { 0, 0.38, 0.48, 0.61, 0.74 }

local function tableRow(window, y, cells, colours, now, row)
    local lineHeight = InfoWindow.lineHeight()
    local room = window.width - InfoWindow.PADDING * 2
    local top = y
    for index, cell in ipairs(cells) do
        local x = InfoWindow.PADDING + math.floor(room * BaseLedgerUI.COLUMNS[index])
        local nextX = BaseLedgerUI.COLUMNS[index + 1] and InfoWindow.PADDING + math.floor(room * BaseLedgerUI.COLUMNS[index + 1])
            or window.width - InfoWindow.PADDING
        if cell ~= "" then colour(window, fit(cell, nextX - x - 6), x, y, colours[index] or InfoWindow.VALUE_COLOUR) end
    end
    if row then target(window, top, top + lineHeight, foodPopup(row, now)) end
    return y + lineHeight
end

-- The Larder block: going off within 48 hours, stale or rotten, the containers not looked in.
local function larderBlock(window, y, larder, now)
    local lineHeight = InfoWindow.lineHeight()
    local folded
    y, folded = foldHeader(window, y, "larder", getText("IGUI_TraditionalPreservationCore_LedgerLarder"))
    if folded then return y end
    local any = false
    if #larder.goingOff > 0 then
        any = true
        y = larderList(window, y, getText("IGUI_TraditionalPreservationCore_LedgerGoingOff"), larder.goingOff, function(row)
            local hours = math.max(row.goingOffHours, 0)
            if row.staleDays and row.staleDays * 24 <= hours + 0.01 then return say("StaleIn", UI.hoursText(hours)) end
            return say("RottenIn", UI.hoursText(hours))
        end, BaseLedgerUI.SOON_COLOUR, now)
    end
    if #larder.spoiled > 0 then
        any = true
        y = larderList(window, y, getText("IGUI_TraditionalPreservationCore_LedgerSpoiled"), larder.spoiled, function(row)
            local rotten = row.rotten or (row.rottenDays and row.rottenDays <= 0)
            return getText(rotten and "IGUI_TraditionalPreservationCore_LedgerRotten" or "IGUI_TraditionalPreservationCore_LedgerStale")
        end, BaseLedgerUI.SPOILED_COLOUR, now)
    end
    if larder.notLookedIn > 0 then
        any = true
        local label = getText("IGUI_TraditionalPreservationCore_LedgerNotLookedIn")
        local layout = window:layoutFor(label)
        colour(window, label, InfoWindow.PADDING, y, InfoWindow.LABEL_COLOUR)
        colour(window, say("NotLookedInValue", tostring(larder.notLookedIn)), InfoWindow.PADDING + layout.labelWidth, y, BaseLedgerUI.SOON_COLOUR)
        y = y + lineHeight + InfoWindow.ROW_GAP
    end
    if not any then
        colour(window, getText("IGUI_TraditionalPreservationCore_LedgerLarderFine"), InfoWindow.PADDING, y, InfoWindow.NOTE_COLOUR)
        y = y + lineHeight
    end
    return y
end

-- Keeping, soonest first: a table of food, kcal, days to stale and to rotten, and where.
local function keepingTable(window, y, larder, now)
    local head = InfoWindow.HEADER_COLOUR
    y = tableRow(window, y, { getText(LEDGER .. "ColFood"), getText(LEDGER .. "ColKcal"), getText(LEDGER .. "ColStale"),
        getText(LEDGER .. "ColRotten"), getText(LEDGER .. "ColWhere") }, { head, head, head, head, head })
    for _, row in ipairs(larder.keeping) do
        local soon = math.min(row.staleDays or math.huge, row.rottenDays or math.huge) * 24 <= BaseLedgerBook.GOING_OFF
        y = tableRow(window, y, { row.count .. " " .. row.name, BaseLedgerBook.kcalText(row.kcal),
            BaseLedgerBook.daysText(row.staleDays), BaseLedgerBook.daysText(row.rottenDays), row.where },
            { nil, nil, soon and BaseLedgerUI.SOON_COLOUR or nil, nil, InfoWindow.HEADER_COLOUR }, now, row)
    end
    return y
end

-- Not ageing where it is: frozen, in a freezer, and fats that never spoil.
local function notAgeingTable(window, y, larder, now)
    for _, row in ipairs(larder.notAgeing) do
        local where = row.keepsForever and say("NeverSpoils", row.where) or row.where
        y = tableRow(window, y, { row.count .. " " .. row.name, BaseLedgerBook.kcalText(row.kcal), "", "", where },
            { nil, nil, nil, nil, InfoWindow.HEADER_COLOUR }, now, row)
    end
    return y
end

local function larderTab(window, y, view, now)
    local larder = view.larder
    local lineHeight = InfoWindow.lineHeight()
    y = totalsBlock(window, y, larder.totals)
    y = larderBlock(window, y, larder, now)
    local folded
    if #larder.keeping > 0 then
        y, folded = foldHeader(window, y, "keeping", getText("IGUI_TraditionalPreservationCore_LedgerKeeping"))
        if not folded then y = keepingTable(window, y, larder, now) end
    end
    if #larder.notAgeing > 0 then
        y, folded = foldHeader(window, y, "notAgeing", getText("IGUI_TraditionalPreservationCore_LedgerNotAgeing"))
        if not folded then y = notAgeingTable(window, y, larder, now) end
    end
    y = y + InfoWindow.ROW_GAP
    for _, line in ipairs(wrappedLines(window, getText("IGUI_TraditionalPreservationCore_LedgerDaysNote"),
        window.width - InfoWindow.PADDING * 2)) do
        colour(window, line, InfoWindow.PADDING, y, InfoWindow.NOTE_COLOUR)
        y = y + lineHeight
    end
    return y
end

-- The Crops tab: Harvest (ready now, within 7 days, later), then the plots soonest first, a table of what crop info
-- showed (phase, harvest, seed window, water) with where each lies and what needs doing under it.
BaseLedgerUI.CROP_COLUMNS = { 0, 0.22, 0.42, 0.56, 0.82 }

-- Counts by word, in the order given: "6 Blooming, 20 Almost Ready for Harvest".
local function countsText(order, counts)
    local parts = {}
    for _, word in ipairs(order) do table.insert(parts, counts[word] .. " " .. word) end
    return table.concat(parts, ", ")
end

local function plotPopup(plot, now)
    local lines = { say("PopupPlot", tostring(plot.count), plot.name),
        say("PopupPlotWhere", plotWhere(plot), tostring(plot.x), tostring(plot.y), tostring(plot.z),
            BaseLedgerUI.seenText(math.max(now - plot.seenAt, 0))) }
    for _, phase in ipairs(plot.phaseOrder) do table.insert(lines, plot.phases[phase] .. " " .. phase) end
    if plot.water then table.insert(lines, getText("Farming_Water_levels") .. ": " .. plot.water) end
    if plot.pests then table.insert(lines, getText("Farming_Disease") .. ": " .. (pestText(plot) ~= "" and pestText(plot) or getText("Farming_None"))) end
    if not plot.timed then table.insert(lines, getText("IGUI_TraditionalPreservationCore_LedgerNoTimes")) end
    return lines
end

local function cropsTab(window, y, view, now)
    local lineHeight = InfoWindow.lineHeight()
    local plots = view.plots
    if #plots == 0 then
        for _, line in ipairs(wrappedLines(window, getText("IGUI_TraditionalPreservationCore_LedgerNoCrops"), window.width - InfoWindow.PADDING * 2)) do
            colour(window, line, InfoWindow.PADDING, y + InfoWindow.SECTION_GAP, InfoWindow.NOTE_COLOUR)
            y = y + lineHeight
        end
        return y + InfoWindow.SECTION_GAP
    end
    local folded
    y, folded = foldHeader(window, y, "harvest", getText("IGUI_TraditionalPreservationCore_LedgerHarvest"))
    if not folded then
        local spans = { { "UpcomingNow", {} }, { "UpcomingWeek", {} }, { "UpcomingLater", {} } }
        for _, plot in ipairs(plots) do
            local span = plot.readyNow > 0 and spans[1] or plot.harvest and (plot.harvest <= BaseLedgerBook.WEEK and spans[2] or spans[3])
            if span then table.insert(span[2], (plot.readyNow > 0 and plot.readyNow or plot.count) .. " " .. plot.name) end
        end
        local layout = window:layoutFor(getText(LEDGER .. "UpcomingWeek"))
        for _, span in ipairs(spans) do
            colour(window, getText(LEDGER .. span[1]), InfoWindow.PADDING, y, InfoWindow.LABEL_COLOUR)
            local text = #span[2] > 0 and table.concat(span[2], ", ") or getText("IGUI_TraditionalPreservationCore_LedgerNothing")
            for _, line in ipairs(wrappedLines(window, text, window.width - InfoWindow.PADDING * 2 - layout.labelWidth)) do
                colour(window, line, InfoWindow.PADDING + layout.labelWidth, y, InfoWindow.VALUE_COLOUR)
                y = y + lineHeight
            end
        end
        colour(window, getText("IGUI_TraditionalPreservationCore_LedgerTimesFarming"), InfoWindow.PADDING, y, InfoWindow.HEADER_COLOUR)
        y = y + lineHeight
    end
    y, folded = foldHeader(window, y, "plots", getText("IGUI_TraditionalPreservationCore_LedgerPlots"))
    if folded then return y end
    local room = window.width - InfoWindow.PADDING * 2
    local function columnX(index) return InfoWindow.PADDING + math.floor(room * BaseLedgerUI.CROP_COLUMNS[index]) end
    local head = InfoWindow.HEADER_COLOUR
    for index, key in ipairs({ "ColCrop", "ColPhase", "ColHarvest", "ColSeed", "ColWater" }) do
        colour(window, getText(LEDGER .. key), columnX(index), y, head)
    end
    y = y + lineHeight
    -- A row of cells: the crop column's text, then phase, harvest, seed window, water.
    local function cropRow(rowY, first, phase, ready, harvestHours, bloom, rot, water, thirsty)
        local harvest = ready > 0 and getText(LEDGER .. "Now") or harvestHours and timeText(harvestHours) or (phase and "-" or "")
        local seed = bloom and say("BloomIn", timeText(bloom)) or rot and say("RotsIn", timeText(rot)) or (phase and "-" or "")
        local cells = { first, phase or "", harvest, seed, water or "" }
        local colours = { InfoWindow.VALUE_COLOUR, InfoWindow.LABEL_COLOUR,
            ready > 0 and InfoWindow.BAND_WORKING[1] or InfoWindow.VALUE_COLOUR,
            rot and not bloom and BaseLedgerUI.SOON_COLOUR or InfoWindow.LABEL_COLOUR,
            thirsty and BaseLedgerUI.SOON_COLOUR or InfoWindow.LABEL_COLOUR }
        for index, cell in ipairs(cells) do
            local nextX = BaseLedgerUI.CROP_COLUMNS[index + 1] and columnX(index + 1) or window.width - InfoWindow.PADDING
            colour(window, fit(cell, nextX - columnX(index) - 6), columnX(index), rowY, colours[index])
        end
    end
    for _, plot in ipairs(plots) do
        local top = y
        -- One phase: one row. Mixed (session 96: 9 Wheat blooming among 17 almost ready): the crop's row with its
        -- water, then a line a phase, furthest along first, each with its own count, harvest and seed window.
        local mixed = #plot.phaseOrder > 1
        if mixed then
            cropRow(y, plot.count .. " " .. plot.name, nil, 0, nil, nil, nil, plot.water, plot.thirsty > 0)
        else
            cropRow(y, plot.count .. " " .. plot.name, plot.phase or "", plot.readyNow, plot.harvest, plot.bloom, plot.rot,
                plot.water, plot.thirsty > 0)
        end
        y = y + lineHeight
        local care = {}
        if plot.thirsty > 0 then table.insert(care, plot.thirsty .. " " .. getText("Farming_Thirsty")) end
        if plot.pests and pestText(plot) ~= "" then table.insert(care, pestText(plot)) end
        if plot.gone > 0 then table.insert(care, say("Gone", tostring(plot.gone))) end
        -- Plain punctuation only: the game's Small font has no middle dot (it drew "?", session 96).
        local underX = InfoWindow.PADDING + 12
        local where = plotWhere(plot) .. (#care > 0 and ":" or "")
        colour(window, where, underX, y, InfoWindow.HEADER_COLOUR)
        if #care > 0 then
            colour(window, fit(table.concat(care, "; "), window.width - underX - width(where) - 20),
                underX + width(where) + 6, y, BaseLedgerUI.SOON_COLOUR)
        end
        y = y + lineHeight
        if mixed then
            for _, phase in ipairs(plot.phaseOrder) do
                local group = plot.groups[phase]
                local countText = tostring(group.count)
                cropRow(y, "", phase, group.readyNow, group.harvest, group.bloom, group.rot, nil, false)
                colour(window, countText, columnX(2) - 10 - width(countText), y, InfoWindow.VALUE_COLOUR)
                y = y + lineHeight
            end
        end
        target(window, top, y, plotPopup(plot, now))
    end
    y = y + InfoWindow.ROW_GAP
    for _, line in ipairs(wrappedLines(window, getText("IGUI_TraditionalPreservationCore_LedgerCropsNote"), room)) do
        colour(window, line, InfoWindow.PADDING, y, InfoWindow.NOTE_COLOUR)
        y = y + lineHeight
    end
    return y
end

-- The Animals tab: a section a pen (its troughs and when seen), each kind in it with its count by type, then
-- Pregnant, Udder and Care as animal info showed them.
local function animalsTab(window, y, view, now)
    local lineHeight = InfoWindow.lineHeight()
    if #view.pens == 0 then
        for _, line in ipairs(wrappedLines(window, getText("IGUI_TraditionalPreservationCore_LedgerNoAnimals"), window.width - InfoWindow.PADDING * 2)) do
            colour(window, line, InfoWindow.PADDING, y + InfoWindow.SECTION_GAP, InfoWindow.NOTE_COLOUR)
            y = y + lineHeight
        end
        return y + InfoWindow.SECTION_GAP
    end
    local right = window.width - InfoWindow.PADDING
    for _, pen in ipairs(view.pens) do
        local folded
        y, folded = foldHeader(window, y, "pen:" .. pen.key, penName(pen))
        if not folded then
            local top = y
            local seen = BaseLedgerUI.seenText(math.max(now - pen.seenAt, 0))
            local troughs = pen.troughs and say("Troughs", tostring(pen.troughs), string.format("%.1f", pen.feed or 0),
                string.format("%.1f", pen.water or 0)) or getText("IGUI_TraditionalPreservationCore_LedgerNoTroughs")
            colour(window, troughs, InfoWindow.PADDING, y, (pen.troughs and ((pen.feed or 0) <= 0 or (pen.water or 0) <= 0))
                and BaseLedgerUI.SOON_COLOUR or InfoWindow.LABEL_COLOUR)
            colour(window, seen, right - width(seen), y, InfoWindow.HEADER_COLOUR)
            y = y + lineHeight + 2
            target(window, top, y, { penName(pen), troughs, seen })
            for _, kind in ipairs(pen.kinds) do
                InfoWindow.drawBoldCentre(window, kind.kind, InfoWindow.PADDING + InfoWindow.boldWidth(kind.kind) / 2, y, InfoWindow.VALUE_COLOUR)
                local types = kind.count .. ": " .. countsText(kind.typeOrder, kind.types)
                colour(window, fit(types, right - InfoWindow.PADDING - InfoWindow.boldWidth(kind.kind) - 8),
                    InfoWindow.PADDING + InfoWindow.boldWidth(kind.kind) + 8, y, InfoWindow.VALUE_COLOUR)
                y = y + lineHeight
                local pregnant = {}
                for _, one in ipairs(kind.pregnant) do
                    table.insert(pregnant, say("PregnantDue", one.name or kind.kind, one.word, monthName(one.dueMonth)))
                end
                local care = {}
                for _, part in ipairs({ { "hungry", "IGUI_Animal_Underfed" }, { "thirsty", "IGUI_Animal_Thirsty" }, { "sick", "IGUI_Animal_Sickly" } }) do
                    if kind[part[1]] > 0 then table.insert(care, kind[part[1]] .. " " .. getText(part[2])) end
                end
                local udders = {}
                for word, count in pairs(kind.udders) do table.insert(udders, count .. " " .. word) end
                table.sort(udders)
                if kind.nursing > 0 then table.insert(udders, say("Nursing", tostring(kind.nursing))) end
                local rows = {
                    { "RowPregnant", #pregnant > 0 and table.concat(pregnant, "; ") or "-", InfoWindow.NOTE_COLOUR },
                    { "RowUdder", #udders > 0 and table.concat(udders, ", ") or "-", InfoWindow.NOTE_COLOUR },
                    { "RowCare", #care > 0 and table.concat(care, ", ") or getText("IGUI_TraditionalPreservationCore_LedgerAllWell"),
                        #care > 0 and BaseLedgerUI.SOON_COLOUR or InfoWindow.HEADER_COLOUR },
                }
                for _, one in ipairs(rows) do
                    colour(window, getText(LEDGER .. one[1]), InfoWindow.PADDING + 12, y, InfoWindow.LABEL_COLOUR)
                    for _, line in ipairs(wrappedLines(window, one[2], right - InfoWindow.PADDING - 80)) do
                        colour(window, line, InfoWindow.PADDING + 80, y, one[3])
                        y = y + lineHeight
                    end
                end
                y = y + 2
            end
        end
    end
    y = y + InfoWindow.ROW_GAP
    for _, line in ipairs(wrappedLines(window, getText("IGUI_TraditionalPreservationCore_LedgerAnimalsNote"), right - InfoWindow.PADDING)) do
        colour(window, line, InfoWindow.PADDING, y, InfoWindow.NOTE_COLOUR)
        y = y + lineHeight
    end
    return y
end

-- The Ledger block: Place, Reach, Entries, Seen.
local function ledgerBlock(window, y, view)
    y = window:section(y, "IGUI_TraditionalPreservationCore_LedgerSection")
    y = window:placeRow(y, "IGUI_TraditionalPreservationCore_LedgerPlace", view.place, view.temperature)
    y = window:row(y, "IGUI_TraditionalPreservationCore_LedgerReach", say("ReachValue", tostring(BaseLedger.REACH)))
    local coverage = view.coverage
    y = window:row(y, "IGUI_TraditionalPreservationCore_LedgerEntries",
        say("EntriesValue", tostring(coverage.stations), tostring(coverage.containers), tostring(#view.plots), tostring(coverage.pens)))
    return window:row(y, "IGUI_TraditionalPreservationCore_LedgerSeen", say("SeenValue", tostring(coverage.day),
        tostring(coverage.days), tostring(coverage.older), tostring(coverage.notLookedIn)))
end

-- The two tabs at y, the open one lit; returns the y under them.
local function tabs(window, y, view)
    local lineHeight = InfoWindow.lineHeight()
    local height = lineHeight + 6
    local x = InfoWindow.PADDING
    local larderCount = #view.larder.keeping + #view.larder.notAgeing + #view.larder.spoiled
    for _, tab in ipairs({ { "stations", say("TabStations", tostring(#view.stations)) },
        { "larder", say("TabLarder", tostring(larderCount)) }, { "crops", say("TabCrops", tostring(#view.plots)) },
        { "animals", say("TabAnimals", tostring(view.animals)) } }) do
        local tabWidth = width(tab[2]) + BaseLedgerUI.TAB_PAD * 2
        local open = chosen.tab == tab[1]
        local back = open and BaseLedgerUI.TAB_OPEN or BaseLedgerUI.TAB_SHUT
        window:drawRect(x, y, tabWidth, height, 1, back[1], back[2], back[3])
        local border = InfoWindow.BAR_BORDER
        window:drawRectBorder(x, y, tabWidth, height, 0.8, border[1], border[2], border[3])
        colour(window, tab[2], x + BaseLedgerUI.TAB_PAD, y + 3, open and InfoWindow.VALUE_COLOUR or InfoWindow.LABEL_COLOUR)
        local name = tab[1]
        spot(window, x, y, x + tabWidth, y + height, function()
            if chosen.tab ~= name then
                chosen.tab = name
                window.scroll = 0
            end
        end)
        x = x + tabWidth + BaseLedgerUI.TAB_GAP
    end
    local hair = InfoWindow.HAIRLINE
    window:drawRect(InfoWindow.PADDING, y + height, window.width - InfoWindow.PADDING * 2, 1, 1, hair[1], hair[2], hair[3])
    return y + height + 1
end

local function drawPopup(window, lines)
    local lineHeight = InfoWindow.lineHeight()
    local pad = BaseLedgerUI.POPUP_PAD
    local popupWidth = 0
    for _, line in ipairs(lines) do popupWidth = math.max(popupWidth, width(line) + 1) end
    popupWidth = popupWidth + pad * 2
    local popupHeight = #lines * lineHeight + pad * 2
    local x, y = window:getMouseX() + 16, window:getMouseY() + 16
    local screenX = window:getAbsoluteX() + x
    if screenX + popupWidth > getCore():getScreenWidth() then x = window:getMouseX() - 16 - popupWidth end
    local screenY = window:getAbsoluteY() + y
    if screenY + popupHeight > getCore():getScreenHeight() then y = window:getMouseY() - 16 - popupHeight end
    window:drawRect(x, y, popupWidth, popupHeight, 0.95, 0, 0, 0)
    local border = InfoWindow.BAR_BORDER
    window:drawRectBorder(x, y, popupWidth, popupHeight, 1, border[1], border[2], border[3])
    for index, line in ipairs(lines) do
        local lineY = y + pad + (index - 1) * lineHeight
        if index == 1 then
            InfoWindow.drawBoldCentre(window, line, x + pad + InfoWindow.boldWidth(line) / 2, lineY, InfoWindow.VALUE_COLOUR)
        else
            colour(window, line, x + pad, lineY, InfoWindow.VALUE_COLOUR)
        end
    end
end

function LedgerWindow:render()
    ISCollapsableWindow.render(self)
    if self.isCollapsed then return end
    local view = self.ledgerView
    if not view then return end
    self:fitWidth(BaseLedgerUI.WIDTH)
    self.spots, self.targets = {}, {}
    local now = getGameTime():getWorldAgeHours()
    local y = ledgerBlock(self, self:top(), view)
    self.drawingFixed = true
    y = upcomingBlock(self, y, view.work)
    self.drawingFixed = false
    y = tabs(self, y + InfoWindow.SECTION_GAP, view)
    local maxHeight = math.min(BaseLedgerUI.MAX_HEIGHT, math.floor(getCore():getScreenHeight() * BaseLedgerUI.MAX_SCREEN))
    self.bodyTop, self.bodyBottom = y, maxHeight - InfoWindow.PADDING
    self:setStencilRect(0, self.bodyTop, self.width, self.bodyBottom - self.bodyTop)
    local start = y - self.scroll
    local bottom
    if chosen.tab == "larder" then
        bottom = larderTab(self, start, view, now)
    elseif chosen.tab == "crops" then
        bottom = cropsTab(self, start, view, now)
    elseif chosen.tab == "animals" then
        bottom = animalsTab(self, start, view, now)
    else
        bottom = stationsTab(self, start, view)
    end
    self:clearStencilRect()
    local content = bottom - start
    local room = self.bodyBottom - self.bodyTop
    self.scrollMax = math.max(content - room, 0)
    if self.scroll > self.scrollMax then self.scroll = self.scrollMax end
    local height = math.min(self.bodyTop + content + InfoWindow.PADDING, maxHeight)
    self.bodyBottom = height - InfoWindow.PADDING
    if self.scrollMax > 0 then
        local barHeight = math.max(room * room / content, 16)
        local barY = self.bodyTop + (room - barHeight) * (self.scroll / self.scrollMax)
        local border = InfoWindow.BAR_BORDER
        self:drawRect(self.width - 5, barY, 3, barHeight, 0.8, border[1], border[2], border[3])
    end
    if self.height ~= height then self:setHeight(height) end
    -- The row under the mouse: lit, and its popup.
    if self:isMouseOver() then
        local mouseY = self:getMouseY()
        if mouseY < self.bodyBottom then
            for _, one in ipairs(self.targets) do
                if mouseY >= one.top and mouseY < one.bottom then
                    self:drawRect(InfoWindow.PADDING - 4, one.top, self.width - InfoWindow.PADDING * 2 + 8, one.bottom - one.top,
                        BaseLedgerUI.HOVER, 1, 1, 1)
                    drawPopup(self, one.lines)
                    break
                end
            end
        end
    end
end

function LedgerWindow:onMouseWheel(del)
    self.scroll = math.max(0, math.min((self.scroll or 0) + del * InfoWindow.lineHeight() * BaseLedgerUI.SCROLL_LINES,
        self.scrollMax or 0))
    return true
end

function LedgerWindow:onMouseDown(x, y)
    if not self.isCollapsed then
        for _, one in ipairs(self.spots or {}) do
            if x >= one.left and x < one.right and y >= one.top and y < one.bottom then
                one.onClick()
                return true
            end
        end
    end
    return InfoWindow.onMouseDown(self, x, y)
end

-- The desk's right-click menu: Base Ledger, opening the window.
local function onFillContextMenu(playerIndex, context, worldobjects, test)
    for _, isoObject in ipairs(worldobjects or {}) do
        if BaseLedgerUI.isDesk(isoObject) then
            if test then return ISWorldObjectContextMenu.setTest() end
            local playerObj = getSpecificPlayer(playerIndex)
            UI.topInfo(context, getText("ContextMenu_TraditionalPreservationCore_LedgerOpen"), getTexture(ICON), playerObj,
                LedgerWindow.open, isoObject)
            return
        end
    end
end

if Events then Events.OnFillWorldObjectContextMenu.Add(onFillContextMenu) end

return BaseLedgerUI
