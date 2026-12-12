-- Draws the Base Ledger's window (BaseLedgerUI) outside the game, on stand-ins for the game's drawing, from notes kept
-- as BaseLedger keeps them: the Ledger block, both tabs, every section folding by its word, the Idle line, the Larder's
-- totals and table with units, a row's hover popup, the scroll, and the desk's menu row. What is drawn is recorded as
-- text, so a check reads it as a player would.
-- Run from TraditionalPreservationCore: luajit tests/test_base_ledger_window.lua
local H = dofile("tests/harness.lua")
local check = H.check
H.useModPaths()
H.installClock(1000)
H.installModData()
H.installGetText()
H.installEvents()
for key, word in pairs({ IGUI_Animal_Underfed = "Underfed", IGUI_Animal_Thirsty = "Thirsty", IGUI_Animal_Sickly = "Sickly",
    IGUI_Animal_UdderReady = "Ready for milking", Farming_Thirsty = "Thirsty", Farming_Water_levels = "Water levels",
    Farming_Disease = "Disease", Farming_None = "None" }) do H.texts[key] = word end   -- vanilla's, loaded in game
function getTextOrNull(key) return H.texts[key] end
SandboxVars = {}

UIFont = { Small = "Small", SdfOldItalic = "SdfOldItalic" }
function getTextManager()
    return { getFontHeight = function() return 15 end, MeasureStringX = function(_, _, text) return #tostring(text) * 6 end }
end
function getTexture(path) return { path = path } end
local screen = { width = 1920, height = 1080 }
function getCore() return { getScreenWidth = function() return screen.width end, getScreenHeight = function() return screen.height end } end

-- The window base: what InfoWindow and BaseLedgerUI call, drawing into window.drawn.
ISCollapsableWindow = { Type = "ISCollapsableWindow" }
function ISCollapsableWindow:derive(type) return setmetatable({ Type = type }, { __index = self }) end
function ISCollapsableWindow.new(self, x, y, width, height)
    local o = setmetatable({ x = x, y = y, width = width, height = height, drawn = {}, mouse = { x = -1, y = -1 } },
        { __index = self })
    return o
end
function ISCollapsableWindow:titleBarHeight() return 16 end
function ISCollapsableWindow:drawText(text, x, y) table.insert(self.drawn, { text = text, x = x, y = y }) end
function ISCollapsableWindow:drawTextCentre(text, x, y) table.insert(self.drawn, { text = text, x = x, y = y }) end
function ISCollapsableWindow:drawRect() end
function ISCollapsableWindow:drawRectBorder() end
function ISCollapsableWindow:drawTextureScaledAspect(texture) table.insert(self.drawn, { texture = texture.path }) end
function ISCollapsableWindow:setStencilRect() self.stencil = true end
function ISCollapsableWindow:clearStencilRect() self.stencil = false end
function ISCollapsableWindow:setWidth(width) self.width = width end
function ISCollapsableWindow:setHeight(height) self.height = height end
function ISCollapsableWindow:isMouseOver() return self.mouse.x >= 0 end
function ISCollapsableWindow:getMouseX() return self.mouse.x end
function ISCollapsableWindow:getMouseY() return self.mouse.y end
function ISCollapsableWindow:getAbsoluteX() return 0 end
function ISCollapsableWindow:getAbsoluteY() return 0 end
function ISCollapsableWindow:initialise() end
function ISCollapsableWindow:addToUIManager() end
function ISCollapsableWindow:removeFromUIManager() end
function ISCollapsableWindow.render() end
function ISCollapsableWindow.prerender() end
function ISCollapsableWindow.close() end
function ISCollapsableWindow.update() end
function ISCollapsableWindow.onMouseDown() return false end
ISButton = {}
for _, path in ipairs({ "ISUI/ISCollapsableWindow", "ISUI/ISButton" }) do package.preload[path] = function() return true end end

package.loaded["TraditionalPreservationCore/Placement"] = { keepDoorsFree = function() end }   -- the desk's placing: test_core
package.loaded["TraditionalPreservationCore/Fire"] = { placeOf = function() return "Sheltered" end }
package.loaded["TraditionalPreservationCore/Weather"] = { placeTemperature = function() return 18 end,
    weatherModData = function() return {} end }
package.loaded["TraditionalPreservationCore/StationReport"] = { aged = function(lines) return lines, false end }

local BaseLedger = require "TraditionalPreservationCore/BaseLedger"
local BaseLedgerUI = require "TraditionalPreservationCore/BaseLedgerUI"
local InfoWindow = require "TraditionalPreservationCore/InfoWindow"

-- The notes: a desk at 100,100, a working tub, a waiting vessel, two idle pans; a crate and a freezer looked in, a
-- fridge passed.
local kept = BaseLedger.kept()
kept.desks["100,100,0"] = { x = 100, y = 100, z = 0 }
kept.stations["101,100,0"] = { x = 101, y = 100, z = 0, seenAt = 998, title = "Salting Tub", room = "storage",
    icon = "media/textures/TPStation_SaltingTub.png", note = "Meat: 18 cuts",
    band = { word = "Curing", text = "cured in 18 hours", rank = 1 }, lines = { "CURING: cured in 18 hours" },
    times = { { text = "18 hours", hours = 18, formatter = "hoursText" } } }
kept.stations["102,100,0"] = { x = 102, y = 100, z = 0, seenAt = 990, title = "Fermentation Vessel", room = "diningroom",
    band = { word = "Ready", text = "2.6 L to draw off", rank = 2 }, lines = {} }
kept.stations["103,100,0"] = { x = 103, y = 100, z = 0, seenAt = 900, title = "Setting Pan",
    band = { word = "Empty", text = "pour in raw milk", rank = 0 }, lines = {} }
kept.stations["104,100,0"] = { x = 104, y = 100, z = 0, seenAt = 900, title = "Setting Pan",
    band = { word = "Empty", text = "pour in raw milk", rank = 0 }, lines = {} }
kept.stores["105,100,0"] = { x = 105, y = 100, z = 0, seenAt = 999, name = "Crate", room = "storage", lookedIn = true, foods = {
    { name = "Salt Fish", count = 4, kcal = 1200, staleAt = 1000 + 24 * 13.2, rottenAt = 1000 + 24 * 458,
        baseStaleDays = 13, baseRottenDays = 458, basementStaleDays = 20, basementRottenDays = 600 },
    { name = "Turnip", count = 2, kcal = 60, staleAt = 1030, rottenAt = 1000 + 24 * 122 } } }
kept.stores["106,100,0"] = { x = 106, y = 100, z = 0, seenAt = 999, name = "Freezer", room = "kitchen", lookedIn = true, foods = {
    { name = "Frozen Steak", count = 3, kcal = 3000, notAgeing = true, place = "Freezer" } } }
kept.stores["107,100,0"] = { x = 107, y = 100, z = 0, name = "Fridge", room = "kitchen", lookedIn = false, foods = {} }
-- A potato plot 11 tiles east, two of them thirsty, and a pen with a pregnant cow and an empty trough.
for x = 110, 113 do
    kept.plants[x .. ",100,0"] = { x = x, y = 100, z = 0, seenAt = 999, kind = "Potatoes", name = "Potatoes", phase = "Young",
        stage = "young", water = x == 110 and "Dry" or "Fine", waterRank = x == 110 and 1 or 3, thirsty = x == 110,
        times = { harvest = 49, bloom = 149, rot = 249 } }
    if x == 113 then   -- one already blooming, with its crop: ready now
        kept.plants[x .. ",100,0"].phase, kept.plants[x .. ",100,0"].stage = "Blooming", "bloom"
        kept.plants[x .. ",100,0"].harvestable, kept.plants[x .. ",100,0"].times = true, { rot = 201 }
    end
end
kept.pens["Barn,90,90"] = { name = "Barn", x = 90, y = 90, z = 0, seenAt = 997, troughs = 1, feed = 0, water = 12 }
kept.animals["7"] = { id = "7", pen = "Barn,90,90", x = 92, y = 92, z = 0, seenAt = 997, kind = "Cows", type = "Cow", name = "Bess",
    pregnant = "Gestating", dueMonth = 6, udder = "Ready for milking", milkReady = true, hungry = true }

local square = { getX = function() return 100 end, getY = function() return 100 end, getZ = function() return 0 end }
local desk = { getSquare = function() return square end, getObjectIndex = function() return 0 end,
    getSprite = function() return { getName = function() return "traditionalpreservationcore_01_110" end } end }
local player = { isDead = function() return false end, getX = function() return 100 end, getY = function() return 100 end,
    getZ = function() return 0 end }

local window = BaseLedgerUI.Window:new(player, desk)
local function draw()
    window.drawn = {}
    window:refresh()
    window:render()
    local texts = {}
    for _, one in ipairs(window.drawn) do if one.text then table.insert(texts, one.text) end end
    return table.concat(texts, "\n")
end
local function has(text, part) return text:find(part, 1, true) ~= nil end
-- Clicks the spot whose text is drawn at the line of the given label.
local function clickWord(word, after)
    local labelY
    for _, one in ipairs(window.drawn) do
        if one.text and one.text:find(after, 1, true) then labelY = one.y break end
    end
    for _, one in ipairs(window.drawn) do
        if one.text == word and one.y == labelY then return window:onMouseDown(one.x + 1, one.y + 1) end
    end
    error("no " .. word .. " beside " .. after)
end

-- The Stations tab
local text = draw()
check("the window is the ledger's width", window.width == BaseLedgerUI.WIDTH)
check("the Ledger block: reach 50 tiles, the counts and how fresh", has(text, "50 tiles, all floors")
    and has(text, "4 stations, 3 containers, 1 plots, 1 pens, as you last saw them") and has(text, "4 in the last day, 0 in 1-3 days, 2 older; 1 not looked in"))
check("four tabs with counts", has(text, "Stations (4)") and has(text, "Larder (3)") and has(text, "Crops (1)")
    and has(text, "Animals (1)"))
check("Upcoming work above the tabs, every tab's: now, timed, watch", has(text, "UPCOMING WORK") and has(text, "Now")
    and has(text, "Salting Tub: cured in 18 hours") and has(text, "Barn trough: no feed") and has(text, "Barn: 1 Cows Underfed")
    and has(text, "1 Potatoes Dry (12 tiles east)") and has(text, "3 Potatoes ready in 2d (12 tiles east)") and has(text, "1 Potatoes ready to harvest (12 tiles east)")
    and has(text, "Barn: Bess pregnant, Gestating, due around July") and has(text, "Watch"))
check("bands by rank with counts", has(text, "WAITING (1)") and has(text, "WORKING (1)") and has(text, "AT RISK (0)")
    and has(text, "Nothing at risk."))
check("a station row: name, room in plain words, seen, band word, note", has(text, "Salting Tub") and has(text, "Storage")
    and has(text, "seen 2 h ago") and has(text, "CURING") == false and has(text, "Curing") and has(text, "Meat: 18 cuts")
    and has(text, "Dining Room"))
check("idle folded to one line, a repeated name counted", has(text, "IDLE (2)") and has(text, "Setting Pan (2)"))
local iconDrawn = false
for _, one in ipairs(window.drawn) do if one.texture == "media/textures/TPStation_SaltingTub.png" then iconDrawn = true end end
check("the station's outline icon drawn", iconDrawn)

clickWord("hide", "WORKING")
text = draw()
check("Working folds: its rows go, its header stays", has(text, "WORKING (1)") and not has(text, "Meat: 18 cuts"))
clickWord("show", "WORKING")
clickWord("show", "IDLE")
text = draw()
check("Idle shown: a row a pan", select(2, text:gsub("pour in raw milk", "")) == 2 and has(text, "Meat: 18 cuts"))
clickWord("hide", "UPCOMING")
text = draw()
check("Upcoming work folds to one line of counts", has(text, "UPCOMING WORK") and not has(text, "Barn trough: no feed")
    and has(text, "Now: 5"))
clickWord("show", "UPCOMING")
clickWord("hide", "IDLE")

-- A row's hover
text = draw()
local rowY
for _, one in ipairs(window.drawn) do if one.text == "Meat: 18 cuts" then rowY = one.y end end
window.mouse = { x = 50, y = rowY }
text = draw()
check("hovering a station row: its popup with the tile and its lines", has(text, "(101, 100, 0), seen 2 h ago")
    and has(text, "CURING: cured in 18 hours"))
window.mouse = { x = -1, y = -1 }

-- The Larder tab
local tabX, tabY
for _, one in ipairs(window.drawn) do if one.text == "Larder (3)" then tabX, tabY = one.x, one.y end end
window:onMouseDown(tabX + 2, tabY + 2)
text = draw()
check("the Larder tab: provisions by why they keep, the cold's share", has(text, "RECORDED PROVISIONS")
    and has(text, "Powered freezer or fridge") and has(text, "3,000 kcal") and has(text, "4,260 kcal")
    and has(text, "70% depends on cold"))
check("going off within 48 h, and the container not looked in", has(text, "Going off in 48 h") and has(text, "stale in 30 hours")
    and has(text, "1 containers in reach"))
check("the Keeping table with units, soonest to rot first, the room as where", has(text, "KEEPING, SOONEST FIRST")
    and has(text, "13d") and has(text, "1y 3m 3d") and has(text, "4m 2d") and has(text, "Storage"))
check("not ageing: the freezer's steak", has(text, "NOT AGEING WHERE IT IS") and has(text, "3 Frozen Steak"))
for _, one in ipairs(window.drawn) do if one.text and one.text:find("^4 Salt Fish") then rowY = one.y end end
window.mouse = { x = 50, y = rowY }
text = draw()
check("a food row's hover: where, here, at 1x and in the basement", has(text, "4 Salt Fish, 1,200 kcal")
    and has(text, "Storage, Crate (105, 100, 0)") and has(text, "Here: 13d fresh, 1y 3m 3d to rotten")
    and has(text, "In the basement: 20d fresh, 1y 7m 25d to rotten"))
window.mouse = { x = -1, y = -1 }
clickWord("hide", "KEEPING")
text = draw()
check("Keeping folds", has(text, "KEEPING, SOONEST FIRST") and not has(text, "1y 3m 3d"))
clickWord("show", "KEEPING")

-- The Crops tab
for _, one in ipairs(window.drawn) do if one.text == "Crops (1)" then tabX, tabY = one.x, one.y end end
window:onMouseDown(tabX + 2, tabY + 2)
text = draw()
check("the Crops tab: harvest, the plot's row and what it needs", has(text, "HARVEST") and has(text, "PLOTS, SOONEST FIRST")
    and has(text, "4 Potatoes") and has(text, "12 tiles east:") and has(text, "1 Thirsty"))
-- A mixed plot: a line a phase, furthest along first, each with its count, harvest and seed window.
local lines = {}
for _, one in ipairs(window.drawn) do if one.text then table.insert(lines, one) end end
local bloomY, youngY
for _, one in ipairs(lines) do
    if one.text == "Blooming" then bloomY = one.y elseif one.text == "Young" then youngY = one.y end
end
local function at(rowY, wanted)
    for _, one in ipairs(lines) do if one.y == rowY and one.text == wanted then return true end end
    return false
end
check("a mixed plot: a line a phase, the blooming one first", bloomY and youngY and bloomY < youngY)
check("each line its count, harvest and seed window", at(bloomY, "1") and at(bloomY, "now") and at(bloomY, "rots in 8d")
    and at(youngY, "3") and at(youngY, "2d") and at(youngY, "in bloom in 6d"))
check("the mix isn't said again under the row", not has(text, "3 Young, 1 Blooming"))
-- The Animals tab
for _, one in ipairs(window.drawn) do if one.text == "Animals (1)" then tabX, tabY = one.x, one.y end end
window:onMouseDown(tabX + 2, tabY + 2)
text = draw()
check("the Animals tab: the pen, its trough, the cow's pregnancy with its month, udder and care", has(text, "BARN")
    and has(text, "1 troughs: feed 0.0, water 12.0") and has(text, "Cows") and has(text, "1: 1 Cow")
    and has(text, "Bess: Gestating, due around July") and has(text, "1 Ready for milking") and has(text, "1 Underfed"))
for _, one in ipairs(window.drawn) do if one.text == "Larder (3)" then tabX, tabY = one.x, one.y end end
window:onMouseDown(tabX + 2, tabY + 2)

-- The scroll: a short screen leaves the body scrolling.
screen.height = 300
draw()
check("past the screen's share the window stops and scrolls", window.height <= 300 * BaseLedgerUI.MAX_SCREEN
    and window.scrollMax > 0)
window:onMouseWheel(1)
check("the wheel scrolls, within the room", window.scroll > 0 and window.scroll <= window.scrollMax)
window:onMouseWheel(1000)
check("never past the end", window.scroll == window.scrollMax)
screen.height = 1080

-- The game's Small font has no middle dot: it drew "?" (session 96). Nothing the window drew has one.
local dotted = false
for _, one in ipairs(window.drawn) do if one.text and one.text:find("\194\183", 1, true) then dotted = true end end
check("no middle dot drawn (the font has none)", not dotted)

-- The desk's menu
function getSpecificPlayer() return player end
local context = H.menu()
H.fire("OnFillWorldObjectContextMenu", 0, context, { desk }, false)
check("the desk's menu: one Base Ledger row with an icon", #context.options == 1 and context.options[1].name == "Base Ledger"
    and context.options[1].iconTexture ~= nil)
check("no text warnings", #H.textWarnings == 0)

H.done()
