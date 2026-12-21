-- Traditional Preservation core: the Brine Barrel's right-click menu (pack, unpack, salt and compress, take pieces out,
-- the starter and the brine, unseal, empty a spoiled one) and its Info window (InfoWindow), opened from the menu
-- (Fruits and Vegetables' Kraut Barrel UI until 0.1.83). The rules are BrineBarrel.lua's; the hand jobs
-- TPBrineBarrel's. A kind gives its own rows and pieces (BrineBarrelUI.kind: what it packs and takes, its band, its
-- cells, its drags), and every text is a key in WORDS, which a kind may replace with its own for its barrels
-- (BrineBarrelUI.words: Fruits and Vegetables' wording is the kraut barrel's as it always was). An empty barrel while
-- two kinds are registered is no kind's: Core's words, and every kind's pack, starter and brine rows. A kind with
-- poured brine (Dairy's cheese) takes Brine and clean water on its tank while packing, the tank saying its strength in
-- the kind's words; a kind with no starter has no starter slot, row or button. A put-in kind (Dairy's limed eggs) has
-- no pack rows or seal: its liquid poured in, its pieces go in by the Put Back rows in its own words. A kind of plain
-- brine (Dairy's salted eggs) takes Brine and water of its strength on its tank and has Stir In Salt; a kind may give its
-- own take rows (takeRows: Take Ready, Take All) and a piece list under its buttons (pieceRows).
require "TimedActions/TPBrineBarrel"
local BrineBarrel = require "TraditionalPreservationCore/BrineBarrel"
local UI = require "TraditionalPreservationCore/UI"
local InfoWindow = require "TraditionalPreservationCore/InfoWindow"
local StationReport = require "TraditionalPreservationCore/StationReport"
local Uses = require "TraditionalPreservationCore/Uses"
local Weather = require "TraditionalPreservationCore/Weather"
local Fire = require "TraditionalPreservationCore/Fire"

local BrineBarrelUI = {}

local say = UI.say
local tooltipFor, refuse, findItems = UI.tooltip, UI.refuse, UI.findItems
local KEY = "IGUI_TraditionalPreservationCore_"
local MENU = "ContextMenu_TraditionalPreservationCore_"
local BARREL_ICON = "media/textures/Item_BrineBarrel.png"
local STATION_ICON = "media/textures/TPStation_BrineBarrel.png"   -- the Station block (tools/station_icons.py)
local RETURNED_ICON = "media/ui/Entity/Icon_Returned_48x48.png"
local BRINE_ICON = "Item_GlassJar"
local BarrelWindow -- the info window, below the menu

-- The barrel's words: Core's, until a mod gives its own (BrineBarrelUI.words). stage, help and note are key prefixes,
-- the stage's name after them; refusal(refusal, barrel) gives a refusal's finished text.
local CORE_WORDS = {
    title = "IGUI_CraftingWindow_BrineBarrel", info = MENU .. "BarrelInfo", one = MENU .. "BarrelOne", all = MENU .. "BarrelAll",
    unpack = MENU .. "BarrelUnpack", take = MENU .. "BarrelTake", empty = MENU .. "BarrelEmpty", compress = MENU .. "BarrelCompress",
    addStarter = MENU .. "BarrelAddStarter", drawStarter = MENU .. "BarrelDrawStarter", drainBrine = MENU .. "BarrelDrainBrine",
    pourOut = MENU .. "BarrelPourOut", pourOutHelp = KEY .. "BarrelPourOutHelp",
    pourBrine = MENU .. "BarrelPourBrine", pourFrom = MENU .. "BarrelPourFrom", putBack = MENU .. "BarrelPutBack",
    unseal = MENU .. "BarrelUnseal",
    stage = KEY .. "BarrelStage", help = KEY .. "BarrelHelp", note = KEY .. "BarrelNote", nothing = KEY .. "BarrelNothing",
    brineOnly = KEY .. "BarrelBrineOnly", readyIn = KEY .. "BarrelReadyIn", stalled = KEY .. "BarrelStalled",
    keepsFor = KEY .. "BarrelKeepsFor", keepsForever = KEY .. "BarrelKeepsForever", brineKeeps = KEY .. "BarrelBrineKeeps",
    unpackHelp = KEY .. "BarrelUnpackHelp", compressHelp = KEY .. "BarrelCompressHelp", starterHelp = KEY .. "BarrelStarterHelp",
    drawHelp = KEY .. "BarrelDrawHelp", drainHelp = KEY .. "BarrelDrainHelp", pourHelp = KEY .. "BarrelPourHelp",
    putBackHelp = KEY .. "BarrelPutBackHelp", unsealHelp = KEY .. "BarrelUnsealHelp",
    infoBrine = KEY .. "BarrelInfoBrine", brineAmount = KEY .. "BarrelBrineAmount", brineAtCompress = KEY .. "BarrelBrineAtCompress",
    brineOverHeads = KEY .. "BarrelBrineOverPieces", brineCovers = KEY .. "BarrelBrineCovers", brineMouldy = KEY .. "BarrelBrineMouldy",
    brineRoomFor = KEY .. "BarrelBrineRoomFor", slotStarter = KEY .. "BarrelSlotStarter", slotLitres = KEY .. "BarrelSlotLitres",
    slotAddStarter = KEY .. "BarrelSlotAddStarter", slotUsed = KEY .. "BarrelSlotUsed", dropStarter = KEY .. "BarrelDropStarter", dropBrine = KEY .. "BarrelDropBrine",
    buttonUnpack = KEY .. "BarrelButtonUnpack", buttonTake = KEY .. "BarrelButtonTake", noteDrag = KEY .. "BarrelNoteDrag",
    infoAssumes = KEY .. "BarrelInfoAssumes", lore = KEY .. "BarrelLore", infoContents = KEY .. "BarrelInfoContents",
    infoWork = KEY .. "BarrelInfoWork", barText = KEY .. "BarrelBarText",
    pourMix = MENU .. "BarrelPourMix", mixHelp = KEY .. "BarrelMixHelp", dropMix = KEY .. "BarrelDropMix",
    brineNeeds = KEY .. "BarrelBrineNeeds", brineDragOn = KEY .. "BarrelBrineDragOn", unsealLid = MENU .. "BarrelUnsealLid",
    cover = MENU .. "BarrelCover", uncover = MENU .. "BarrelUncover", coverHelp = KEY .. "BarrelCoverHelp",
    uncoverHelp = KEY .. "BarrelUncoverHelp", stirSalt = MENU .. "BarrelStirSalt", stirSaltHelp = KEY .. "BarrelStirSaltHelp",
    refusal = function(refusal, barrel)
        local kind = BrineBarrel.batchKind(barrel)
        return say(KEY .. "Barrel" .. refusal, kind and kind.least or 0, kind and BrineBarrel.saltNeeded(barrel) or 0)
    end,
}
-- The words in use: Core's, or the barrel's kind's while its menu or window is drawn (speak).
local WORDS = CORE_WORDS
local KIND_WORDS = {}
-- Refusals only Core words: a kind's own refusal text never had them.
local CORE_REFUSALS = { OtherKind = true, NoStarter = true, NotPoured = true, CoverOn = true, NoBoard = true, Saturated = true,
    SaltToStir = true }

-- A kind's words for its barrels (a table of the WORDS above it gives, Core's for the rest). kindId nil: for every
-- kind (as before kinds had their own).
function BrineBarrelUI.words(words, kindId)
    local merged = {}
    for name, word in pairs(KIND_WORDS[kindId or "*"] or CORE_WORDS) do merged[name] = word end
    for name, word in pairs(words) do merged[name] = word end
    KIND_WORDS[kindId or "*"] = merged
end

-- Speaks for kind (a kind, or a barrel's: Core's words for none) until the next call.
local function speak(kind)
    WORDS = (kind and KIND_WORDS[kind.id]) or KIND_WORDS["*"] or CORE_WORDS
end
local function speakFor(barrel)
    speak(BrineBarrel.batchKind(barrel))
end

-- What each kind gives the menu and the window, by its id: { packs(barrel) (the pack rows in order: { label (a key),
-- fullType, icon, refusal, room }), products() (what it takes out and puts back, in order: { which, fullType, icon }),
-- contents(barrel) (the status row's text past "nothing" and brine only), stageText(barrel) (optional), band(barrel,
-- status), rows(status) (the Station block's), holding(barrel, drop) (its cells), judgeDrop(barrel, items) (a drag
-- that packs), judgePutBack(barrel, items) (a drag that puts back), bar(barrel, status) (the Working bar's word, text
-- and whether it is slow), brineColour, mouldyColour }. Optional: takeRows(barrel) (the take rows in place of one a
-- product: { title (finished text), which, left, icon }), pieceRows(barrel, status, take) (a piece list under the
-- buttons: PieceList's rows, take(which, count) queues a take; with pieceSection (a key) and pieceLabel(barrel) (its
-- header's finished text)). The starter's help reads the shared kind's starterBonus() (how
-- much faster a batch with one works), when it has one.
local KIND_UI = {}
function BrineBarrelUI.kind(id, ui)
    KIND_UI[id] = ui
end

local function uiOf(barrel)
    local kind = BrineBarrel.batchKind(barrel)
    return kind and KIND_UI[kind.id] or nil, kind
end

local function refusalText(refusal, barrel)
    if CORE_REFUSALS[refusal] then return CORE_WORDS.refusal(refusal, barrel) end
    return WORDS.refusal(refusal, barrel)
end
BrineBarrelUI.refusalText = refusalText

local function litresText(litres)
    return string.format("%.1f", litres)
end
BrineBarrelUI.litresText = litresText

local function barrelNow(station)
    if TraditionalPreservationCoreBrineBarrel then return TraditionalPreservationCoreBrineBarrel.updateBarrel(station) end
    return BrineBarrel.of(station)
end

-- One action a piece (false: an action with none); carry is brought into the inventory first (the cloth, plank and
-- stone for Salt and Compress); which is what a "take" takes.
local function queue(playerObj, station, mode, items, carry, which)
    if not ISEntityUI.WalkToEntity(playerObj, station) then return end
    for _, item in ipairs(carry or {}) do ISInventoryPaneContextMenu.transferIfNeeded(playerObj, item) end
    for _, item in ipairs(items or { false }) do
        if item then ISInventoryPaneContextMenu.transferIfNeeded(playerObj, item) end
        ISTimedActionQueue.add(TPBrineBarrel:new(playerObj, station, mode, item or nil, which))
    end
end

-- Pieces of fullType in reach that aren't rotten, oldest first.
local function piecesOf(playerObj, fullType)
    local found = findItems(playerObj, function(item) return item:getFullType() == fullType and not item:isRotten() end)
    table.sort(found, function(a, b) return a:getAge() > b:getAge() end)
    return found
end

local function firstOf(list, n)
    local picked = {}
    for i = 1, math.min(n, #list) do picked[i] = list[i] end
    return picked
end

-- One row a kind of piece: All (as many as are held, up to what the barrel takes) and One, or in red with the reason.
local function addPackRow(menu, playerObj, station, barrel, row)
    local pieces = piecesOf(playerObj, row.fullType)
    local option = menu:addOption(getText(row.label))
    option.iconTexture = getTexture(row.icon)
    if row.refusal then return refuse(option, refusalText(row.refusal, barrel)) end
    if #pieces == 0 then return refuse(option, refusalText("NoneCarried", barrel)) end
    local sub = menu:getNew(menu)
    menu:addSubMenu(option, sub)
    local all = math.min(#pieces, row.room)
    if all > 1 then
        sub:addOption(say(WORDS.all, all), playerObj, queue, station, "pack", firstOf(pieces, all))
    end
    sub:addOption(getText(WORDS.one), playerObj, queue, station, "pack", { pieces[1] })
end

local function addPackMenu(menu, playerObj, station, barrel, ui)
    for _, row in ipairs(ui.packs(barrel)) do addPackRow(menu, playerObj, station, barrel, row) end
end

-- The cloth, board and stone in reach, and the salt's uses.
local function compressKit(playerObj)
    local function first(test)
        return findItems(playerObj, test)[1]
    end
    return {
        cloth = first(function(item) return BrineBarrel.CLOTHS[item:getFullType()] == true end),
        board = first(function(item) return item:getFullType() == BrineBarrel.BOARD end),
        stone = first(function(item) return item:getFullType() == BrineBarrel.STONE end),
        salt = Uses.count(playerObj, ItemTag.SALT),
    }
end

local function onCompress(playerObj, station, kit)
    -- Only what the kind's seal takes is brought into the inventory (salt only: nothing).
    local kind = BrineBarrel.batchKind(BrineBarrel.of(station))
    local carry = {}
    if BrineBarrel.needsPress(kind) then carry = { kit.cloth, kit.board } end
    if BrineBarrel.needsStone(kind) then table.insert(carry, kit.stone) end
    queue(playerObj, station, "compress", nil, carry)
end

-- The seal's icon: the stone, or the lid board for a kind sealed without one.
local function sealIcon(kind)
    if not BrineBarrel.needsPress(kind) then return "Item_Salt" end
    return BrineBarrel.needsStone(kind) and "Item_FlatRock" or "Item_Plank"
end

local function addCompressMenu(menu, playerObj, station, barrel)
    local kit = compressKit(playerObj)
    local option = menu:addOption(say(WORDS.compress, BrineBarrel.saltNeeded(barrel)), playerObj, onCompress, station, kit)
    option.iconTexture = getTexture(sealIcon(BrineBarrel.batchKind(barrel)))
    local refusal = BrineBarrel.sealRefusal(barrel, kit)
    if refusal then
        refuse(option, refusalText(refusal, barrel))
    else
        tooltipFor(option, getText(WORDS.compressHelp))
    end
end

-- One row a product still in the barrel: All (what is left) and One; in red while the plank and stone are on.
local function takeRowsOf(barrel, ui, kind)
    if ui.takeRows then return ui.takeRows(barrel) end
    local rows = {}
    for _, product in ipairs(ui.products()) do
        table.insert(rows, { title = getItemNameFromFullType(product.fullType), which = product.which, icon = product.icon,
            left = kind.portionsLeft(barrel, product.which), product = true })
    end
    return rows
end

local function addTakeMenu(menu, playerObj, station, barrel, ui, kind)
    if ui.takeRows then
        for _, row in ipairs(ui.takeRows(barrel)) do
            if row.left > 0 then
                local option = menu:addOption(row.title)
                option.iconTexture = getTexture(row.icon)
                if BrineBarrel.shut(barrel) then return refuse(option, refusalText(BrineBarrel.shutBy(barrel), barrel)) end
                local sub = menu:getNew(menu)
                menu:addSubMenu(option, sub)
                if row.left > 1 then
                    local all = {}
                    for i = 1, row.left do all[i] = false end
                    sub:addOption(say(WORDS.all, row.left), playerObj, queue, station, "take", all, false, row.which)
                end
                sub:addOption(getText(WORDS.one), playerObj, queue, station, "take", { false }, false, row.which)
            end
        end
        return
    end
    for _, product in ipairs(ui.products()) do
        local left = kind.portionsLeft(barrel, product.which)
        if left > 0 then
            local option = menu:addOption(say(WORDS.take, getItemNameFromFullType(product.fullType), left))
            option.iconTexture = getTexture(product.icon)
            if BrineBarrel.shut(barrel) then return refuse(option, refusalText(BrineBarrel.shutBy(barrel), barrel)) end
            local sub = menu:getNew(menu)
            menu:addSubMenu(option, sub)
            if left > 1 then
                local all = {}
                for i = 1, left do all[i] = false end
                sub:addOption(say(WORDS.all, left), playerObj, queue, station, "take", all, false, product.which)
            end
            sub:addOption(getText(WORDS.one), playerObj, queue, station, "take", { false }, false, product.which)
        end
    end
end

-- The brine (user, 2026-11-27, art/kraut_brine_mock.png). Containers in reach holding at least litres of the kind's
-- brine, and ones with room for litres of fluid (empty, or holding only it).
local function brineHolders(playerObj, litres, kind)
    kind = kind or BrineBarrel.kinds()[1]
    return findItems(playerObj, function(item) return BrineBarrel.pourable(item, kind) >= litres - 1e-6 end)
end
local function roomHolders(playerObj, fluid, litres)
    return findItems(playerObj, function(item) return BrineBarrel.roomFor(item, fluid) >= litres - 1e-6 end)
end
BrineBarrelUI.brineHolders = brineHolders

-- Add Starter while packing: the kind's starter of its brine from a container in reach (none for a kind without one).
local function addStarterMenu(menu, playerObj, station, barrel, kind)
    if not BrineBarrel.hasStarter(kind) then return end
    local option = menu:addOption(say(WORDS.addStarter, kind.brine.starter))
    option.iconTexture = getTexture(BRINE_ICON)
    local refusal = BrineBarrel.starterRefusal(barrel, kind)
    local holders = brineHolders(playerObj, kind.brine.starter, kind)
    if not refusal and #holders == 0 then refusal = "NoStarterBrine" end
    if refusal then return refuse(option, refusalText(refusal, barrel)) end
    option.target, option.onSelect, option.param1, option.param2, option.param3 = playerObj, queue, station, "starter", { holders[1] }
    option.param4, option.param5 = false, kind.id
    tooltipFor(option, say(WORDS.starterHelp, UI.percent(1 + (kind.starterBonus and kind.starterBonus() or 0))))
end

-- Draw Starter off a ready barrel: a starter's litres into a container with room.
local function addDrawMenu(menu, playerObj, station, barrel, kind)
    if not BrineBarrel.hasStarter(kind) then return end
    local option = menu:addOption(say(WORDS.drawStarter, kind.brine.starter))
    option.iconTexture = getTexture(BRINE_ICON)
    local refusal = BrineBarrel.drawRefusal(barrel)
    local holders = roomHolders(playerObj, kind.brine.fluid, kind.brine.starter)
    if not refusal and #holders == 0 then refusal = "NoContainer" end
    if refusal then return refuse(option, refusalText(refusal, barrel)) end
    option.target, option.onSelect, option.param1, option.param2, option.param3 = playerObj, queue, station, "draw", { holders[1] }
    tooltipFor(option, getText(WORDS.drawHelp))
end

-- The containers in reach that take a barrel's brine, one after another until they hold it all.
local function drainHolders(playerObj, barrel)
    local take, room = {}, 0
    for _, item in ipairs(findItems(playerObj, function(item) return TPBrineBarrel.drainRoom(item, barrel) >= 0.01 end)) do
        if room >= barrel.brine then break end
        table.insert(take, item)
        room = room + TPBrineBarrel.drainRoom(item, barrel)
    end
    return take
end

-- Drain Brine off a barrel of brine: into containers in reach one after another, until it is all out.
local function addDrainMenu(menu, playerObj, station, barrel)
    local option = menu:addOption(say(WORDS.drainBrine, litresText(barrel.brine)))
    option.iconTexture = getTexture(BRINE_ICON)
    if BrineBarrel.shut(barrel) then return refuse(option, refusalText(BrineBarrel.shutBy(barrel), barrel)) end
    local take = drainHolders(playerObj, barrel)
    if #take == 0 then return refuse(option, refusalText("NoContainer", barrel)) end
    option.target, option.onSelect, option.param1, option.param2, option.param3 = playerObj, queue, station, "drain", take
    tooltipFor(option, getText(WORDS.drainHelp))
end

-- Pour Out on a barrel of mouldy brine (user, 2026-12-21): onto the floor, no container needed; greyed while shut.
local function addPourOutMenu(menu, playerObj, station, barrel)
    local option = menu:addOption(say(WORDS.pourOut, litresText(barrel.brine)))
    option.iconTexture = getTexture(RETURNED_ICON)
    local refusal = BrineBarrel.pourOutRefusal(barrel)
    if refusal then return refuse(option, refusalText(refusal, barrel)) end
    option.target, option.onSelect, option.param1, option.param2, option.param3 = playerObj, queue, station, "pourout", nil
    tooltipFor(option, getText(WORDS.pourOutHelp))
end

-- Pour In Brine on an empty barrel or one of brine: a row per container of the kind's brine in reach.
local function addPourMenu(menu, playerObj, station, barrel, kind)
    local holders = brineHolders(playerObj, 0.01, kind)
    if #holders == 0 then return end
    local option = menu:addOption(getText(WORDS.pourBrine))
    option.iconTexture = getTexture(BRINE_ICON)
    local refusal = BrineBarrel.pourRefusal(barrel, kind)
    if refusal then return refuse(option, refusalText(refusal, barrel)) end
    local sub = menu:getNew(menu)
    menu:addSubMenu(option, sub)
    for _, item in ipairs(holders) do
        local row = sub:addOption(say(WORDS.pourFrom, item:getDisplayName(),
            litresText((BrineBarrel.pourable(item, kind)))), playerObj, queue, station, "pour", { item }, false, kind.id)
        row.itemForTexture = item
    end
    tooltipFor(option, getText(WORDS.pourHelp))
end

-- Stir In Salt (a kind of plain brine): carried salt into the barrel's brine, up to saturated; in red with the reason.
local function addSaltMenu(menu, playerObj, station, barrel, kind)
    if not kind.brine.plain or BrineBarrel.saltRefusal(barrel) == "NoBrine" then return end
    local uses = Uses.count(playerObj, ItemTag.SALT)
    local option = menu:addOption(say(WORDS.stirSalt, BrineBarrel.saltRoom(barrel)), playerObj, queue, station, "salt", nil)
    option.iconTexture = getTexture("Item_Salt")
    local refusal = BrineBarrel.saltRefusal(barrel, uses)
    if refusal then return refuse(option, refusalText(refusal, barrel)) end
    tooltipFor(option, getText(WORDS.stirSaltHelp))
end

-- Containers in reach holding Brine and clean water and nothing else (some of either), or the kind's own old brine.
local function mixHolders(playerObj, kind)
    return findItems(playerObj, function(item)
        local water, brine = TPBrineBarrel.mixIn(item, kind)
        return water ~= nil and water + brine > 0.01
    end)
end

-- A kind with poured brine: Pour In Brine on an empty or packing barrel, a row per container of Brine and clean water.
local function addMixMenu(menu, playerObj, station, barrel, kind)
    if not kind.brine.poured then return end
    local holders = mixHolders(playerObj, kind)
    local option = menu:addOption(getText(WORDS.pourMix))
    option.iconTexture = getTexture(BRINE_ICON)
    local refusal = BrineBarrel.mixRefusal(barrel, kind)
    if not refusal and #holders == 0 then refusal = "NotBrine" end
    if refusal then return refuse(option, refusalText(refusal, barrel)) end
    local sub = menu:getNew(menu)
    menu:addSubMenu(option, sub)
    for _, item in ipairs(holders) do
        local water, brine = TPBrineBarrel.mixIn(item, kind)
        local row = sub:addOption(say(WORDS.pourFrom, item:getDisplayName(), litresText(water + brine)), playerObj, queue, station, "mix",
            { item }, false, kind.id)
        row.itemForTexture = item
    end
    tooltipFor(option, say(WORDS.mixHelp, litresText(kind.brine.perPiece)))
end

-- Fresh pieces of a product in reach, oldest first.
local function freshOf(playerObj, fullType, kind)
    local found = findItems(playerObj, function(item) return item:getFullType() == fullType and kind.isFresh(item) end)
    table.sort(found, function(a, b) return a:getAge() > b:getAge() end)
    return found
end

-- Put Back, a row a product carried: All (as many as the brine covers) and One, or in red with the reason.
local function addPutBackMenu(menu, playerObj, station, barrel, ui, kind)
    local room = BrineBarrel.putBackRoom(barrel)
    for _, product in ipairs(ui.products()) do
        local pieces = freshOf(playerObj, product.fullType, kind)
        local any = #findItems(playerObj, function(item) return item:getFullType() == product.fullType end) > 0
        if any then
            local option = menu:addOption(say(WORDS.putBack, getItemNameFromFullType(product.fullType)))
            option.iconTexture = getTexture(product.icon)
            local refusal = BrineBarrel.putBackRefusal(barrel, #pieces > 0)
                or (kind.putBackRefusal and pieces[1] and kind.putBackRefusal(barrel, pieces[1])) or nil
            if refusal then
                refuse(option, refusalText(refusal, barrel))
            else
                local sub = menu:getNew(menu)
                menu:addSubMenu(option, sub)
                local all = math.min(#pieces, room)
                if all > 1 then
                    sub:addOption(say(WORDS.all, all), playerObj, queue, station, "putback", firstOf(pieces, all))
                end
                sub:addOption(getText(WORDS.one), playerObj, queue, station, "putback", { pieces[1] })
                tooltipFor(option, say(WORDS.putBackHelp, room, kind.brine.perPiece))
            end
        end
    end
end

-- Cover and Uncover (a kind with cover): a carried plank laid on the open barrel, or given back; any time.
local function addCoverMenu(menu, playerObj, station, barrel)
    if barrel.cover then
        local option = menu:addOption(getText(CORE_WORDS.uncover), playerObj, queue, station, "uncover", nil)
        option.iconTexture = getTexture("Item_Plank")
        return tooltipFor(option, getText(CORE_WORDS.uncoverHelp))
    end
    local kind = BrineBarrel.batchKind(barrel)
    if not kind or not kind.cover or BrineBarrel.coverRefusal(barrel) == "NoCover" then return end
    local plank = findItems(playerObj, function(item) return item:getFullType() == BrineBarrel.BOARD end)[1]
    local option = menu:addOption(getText(CORE_WORDS.cover))
    option.iconTexture = getTexture("Item_Plank")
    local refusal = BrineBarrel.coverRefusal(barrel) or (not plank and "NoBoard") or nil
    if refusal then return refuse(option, refusalText(refusal, barrel)) end
    option.target, option.onSelect, option.param1, option.param2, option.param3, option.param4 = playerObj, queue, station, "cover", nil, { plank }
    tooltipFor(option, getText(CORE_WORDS.coverHelp))
end
BrineBarrelUI.addCoverMenu = addCoverMenu

-- Unseal: the plank and stone off, once it is ready (or spoiled, or down to brine, or empty with them still on).
local function addUnsealMenu(menu, playerObj, station, barrel)
    if not BrineBarrel.pressed(barrel) then return end
    local option = menu:addOption(getText(barrel.lid and WORDS.unsealLid or WORDS.unseal), playerObj, queue, station, "unseal", nil)
    option.iconTexture = getTexture(barrel.lid and "Item_Plank" or "Item_FlatRock")
    local refusal = BrineBarrel.unsealRefusal(barrel)
    if refusal then return refuse(option, refusalText(refusal, barrel)) end
    tooltipFor(option, getText(WORDS.unsealHelp))
end

local function stageText(barrel)
    local ui = uiOf(barrel)
    local text = ui and ui.stageText and ui.stageText(barrel)
    return text or getText(WORDS.stage .. BrineBarrel.stage(barrel))
end

local function contentsText(barrel)
    local stage = BrineBarrel.stage(barrel)
    if stage == BrineBarrel.EMPTY then return getText(WORDS.nothing) end
    if stage == BrineBarrel.BRINE then return say(WORDS.brineOnly, litresText(barrel.brine)) end
    local ui = uiOf(barrel)
    return ui and ui.contents(barrel) or ""
end

-- What happens next and when, for the menu's hover and the window.
local function nextText(status)
    if status.stage == BrineBarrel.FERMENTING then
        if not status.hoursLeft then return getText(WORDS.stalled) end
        return say(WORDS.readyIn, UI.hoursText(status.hoursLeft))
    elseif status.stage == BrineBarrel.READY then
        if not status.daysLeft then return getText(WORDS.keepsForever) end
        return say(WORDS.keepsFor, UI.keepTime(status.daysLeft))
    elseif status.stage == BrineBarrel.BRINE and status.hoursLeft then
        return say(WORDS.brineKeeps, UI.durationText(status.hoursLeft))
    end
    return getText(WORDS.help .. status.stage)
end

-- The barrel's reading: its kind's (Fruits and Vegetables': its ledger); with no kind registered, the place and its
-- temperature.
local function statusOf(station, barrel)
    local kind = BrineBarrel.batchKind(barrel)
    local place = barrel.place or Fire.placeOf(station)
    if kind then return kind.status(barrel, kind.getLedger(), place) end
    return { place = place, temperature = Weather.placeTemperature(Weather.weatherModData(), place), stage = BrineBarrel.stage(barrel),
        brine = 0 }
end

-- An empty barrel no kind has claimed (two kinds registered): every kind's pack, starter and brine rows, each in its
-- own words.
local function addEmptyMenu(menu, playerObj, station, barrel)
    for _, kind in ipairs(BrineBarrel.kinds()) do
        local ui = KIND_UI[kind.id]
        if ui then
            speak(kind)
            addPackMenu(menu, playerObj, station, barrel, ui)
            addStarterMenu(menu, playerObj, station, barrel, kind)
            addMixMenu(menu, playerObj, station, barrel, kind)
            addPourMenu(menu, playerObj, station, barrel, kind)
        end
    end
    speak(nil)
end

local function addBarrelMenu(context, playerObj, station)
    local barrel = barrelNow(station)
    local stage = BrineBarrel.stage(barrel)
    speakFor(barrel)
    local option = context:addOption(getText(WORDS.title))
    option.iconTexture = getTexture(BARREL_ICON)
    local menu = context:getNew(context)
    context:addSubMenu(option, menu)

    local status = statusOf(station, barrel)
    local statusOption = menu:addOption(stageText(barrel) .. ": " .. contentsText(barrel))
    statusOption.isDisabled = true
    tooltipFor(statusOption, UI.placeText(status.place, status.temperature) .. " <LINE> " .. nextText(status))
    local info = menu:addOption(getText(WORDS.info), playerObj, BarrelWindow.open, station)
    info.iconTexture = getTexture(BARREL_ICON)
    UI.topInfo(context, getText(WORDS.info), getTexture(BARREL_ICON), playerObj, BarrelWindow.open, station)

    local ui, kind = uiOf(barrel)
    if not ui then
        if stage == BrineBarrel.EMPTY then addEmptyMenu(menu, playerObj, station, barrel) end
        addUnsealMenu(menu, playerObj, station, barrel)
        addCoverMenu(menu, playerObj, station, barrel)
        return
    end
    if stage == BrineBarrel.EMPTY or stage == BrineBarrel.PACKING then
        addPackMenu(menu, playerObj, station, barrel, ui)
        addStarterMenu(menu, playerObj, station, barrel, kind)
        addMixMenu(menu, playerObj, station, barrel, kind)
        if BrineBarrel.brineOnlyPacking(barrel, kind) then addPutBackMenu(menu, playerObj, station, barrel, ui, kind) end
        if stage == BrineBarrel.PACKING then
            addCompressMenu(menu, playerObj, station, barrel)
            local unpack = menu:addOption(getText(WORDS.unpack), playerObj, queue, station, "unpack", nil)
            tooltipFor(unpack, getText(WORDS.unpackHelp))
        else
            addPourMenu(menu, playerObj, station, barrel, kind)
        end
    elseif stage == BrineBarrel.READY then
        addTakeMenu(menu, playerObj, station, barrel, ui, kind)
        addPutBackMenu(menu, playerObj, station, barrel, ui, kind)
        addDrawMenu(menu, playerObj, station, barrel, kind)
        -- A put-in kind: more of its liquid over what is in it.
        if BrineBarrel.topsUpBrine(barrel, kind) then addPourMenu(menu, playerObj, station, barrel, kind) end
        addSaltMenu(menu, playerObj, station, barrel, kind)
        -- A top-up kind: more pieces onto the ready ones, brine over them, Salt and Seal again.
        if BrineBarrel.topUp(barrel, kind) then
            addPackMenu(menu, playerObj, station, barrel, ui)
            addMixMenu(menu, playerObj, station, barrel, kind)
            if kind.count(barrel) > 0 then
                addCompressMenu(menu, playerObj, station, barrel)
                local unpack = menu:addOption(getText(WORDS.unpack), playerObj, queue, station, "unpack", nil)
                tooltipFor(unpack, getText(WORDS.unpackHelp))
            end
        end
    elseif stage == BrineBarrel.BRINE then
        addPutBackMenu(menu, playerObj, station, barrel, ui, kind)
        addPourMenu(menu, playerObj, station, barrel, kind)
        addSaltMenu(menu, playerObj, station, barrel, kind)
        addDrainMenu(menu, playerObj, station, barrel)
        if barrel.brineSpoiled then addPourOutMenu(menu, playerObj, station, barrel) end
    elseif stage == BrineBarrel.SPOILED then
        menu:addOption(getText(WORDS.empty), playerObj, queue, station, "empty", nil)
    end
    addUnsealMenu(menu, playerObj, station, barrel)
    addCoverMenu(menu, playerObj, station, barrel)
end

-- Brine Barrel Info (art/kraut_info_mock.png, on the Salting Tub's window; the starter slot and brine tank
-- art/kraut_brine_mock.png): a band with the barrel's state, the place, what it holds as the kind's cells with a line
-- of history beside them (what is dragged onto them packs while it is packing), the brine tank, the buttons by stage,
-- the work's bar while it ferments, then notes. Kept up to date while open.
local WORK_COLOUR, SLOW_COLOUR = { 0.35, 0.6, 0.3 }, { 0.75, 0.55, 0.2 }
local LOAD_COLOUR = { 0.59, 0.51, 0.39 }
local BRINE_COLOUR, MOULDY_COLOUR = { 0.561, 0.737, 0.545 }, { 0.33, 0.42, 0.18 }   -- DarkSeaGreen and DarkOliveGreen

-- The band with no kind registered: the stage alone.
local function defaultBand(barrel, status)
    return getText(WORDS.stage .. status.stage), "", InfoWindow.BAND_IDLE
end

function BrineBarrelUI.band(barrel, status)
    speakFor(barrel)
    local ui = uiOf(barrel)
    if ui and ui.band then return ui.band(barrel, status) end
    return defaultBand(barrel, status)
end

-- The brine tank right of the pieces (art/kraut_brine_mock.png): up to the kind's most, its line what it covers. drop
-- (the window's) pours what is dragged onto it, as Pour In Brine.
function BrineBarrelUI.brineHolding(barrel, drop)
    speakFor(barrel)
    local stage = BrineBarrel.stage(barrel)
    local brine = BrineBarrel.brineOf(barrel)
    local ui, kind = uiOf(barrel)
    local most = kind and kind.brine.max or 0
    if not kind then
        for _, each in ipairs(BrineBarrel.kinds()) do most = math.max(most, each.brine.max) end
    end
    most = most > 0 and most or 1
    local holding = { kind = "tank", name = getText(WORDS.infoBrine), share = math.min(brine / most, 1),
        colour = barrel.brineSpoiled and (ui and ui.mouldyColour or MOULDY_COLOUR) or (ui and ui.brineColour or BRINE_COLOUR),
        amount = say(WORDS.brineAmount, litresText(brine), litresText(most)), drop = drop }
    if (stage == BrineBarrel.EMPTY or stage == BrineBarrel.PACKING) and kind and kind.brine.poured then
        local need = BrineBarrel.brineNeeded(barrel)
        holding.state = brine < need - 1e-6 and say(WORDS.brineNeeds, litresText(need - brine)) or say(WORDS.brineCovers, kind.count(barrel))
        if ui and ui.strength and brine > 0 then holding.under, holding.underColour = ui.strength(barrel) end
    elseif not kind then
        holding.state = getText(WORDS.brineDragOn)
    elseif stage == BrineBarrel.EMPTY or stage == BrineBarrel.PACKING then
        holding.state = getText(WORDS.brineAtCompress)
    elseif stage == BrineBarrel.FERMENTING then
        holding.state = getText(WORDS.brineOverHeads)
        if kind.brine.poured and ui and ui.strength then holding.under, holding.underColour = ui.strength(barrel) end
    elseif stage == BrineBarrel.READY and BrineBarrel.topUp(barrel, kind) and kind.count(barrel) > 0 then
        local need = BrineBarrel.brineNeeded(barrel)
        holding.state = brine < need - 1e-6 and say(WORDS.brineNeeds, litresText(need - brine)) or say(WORDS.brineCovers, BrineBarrel.occupied(barrel, kind))
        if ui and ui.strength then holding.under, holding.underColour = ui.strength(barrel) end
    elseif stage == BrineBarrel.READY then
        holding.state = say(WORDS.brineCovers, BrineBarrel.occupied(barrel, kind))
        if (kind.brine.poured or kind.brine.plain) and ui and ui.strength then holding.under, holding.underColour = ui.strength(barrel) end
    elseif stage == BrineBarrel.BRINE then
        if (kind.brine.poured or kind.brine.plain) and ui and ui.strength and not barrel.brineSpoiled then holding.under, holding.underColour = ui.strength(barrel) end
        holding.state = barrel.brineSpoiled and getText(WORDS.brineMouldy)
            or say(WORDS.brineRoomFor, math.min(math.floor(brine / kind.brine.perPiece + 1e-6), kind.capacity))
    end
    return holding
end

-- The starter's slot left of the pieces (DEVGUIDE, starters): Add Starter while it can take one, the jar bright once
-- in, "used" once the batch has taken it. actions = { drop, click, menu } (the window's) while it takes one.
function BrineBarrelUI.starterSlot(barrel, actions)
    speakFor(barrel)
    local stage = BrineBarrel.stage(barrel)
    local kind = BrineBarrel.batchKind(barrel)
    local slot = { kind = "slot", arrow = "", icons = { BRINE_ICON } }
    if barrel.starter then
        slot.look, slot.name, slot.count = "in", getText(WORDS.slotStarter), say(WORDS.slotLitres, kind.brine.starter)
    elseif stage == BrineBarrel.EMPTY or stage == BrineBarrel.PACKING then
        slot.look, slot.name, slot.nameColour = "empty", getText(WORDS.slotAddStarter), InfoWindow.NOTE_COLOUR
        if actions then slot.drop, slot.click, slot.menu = actions.drop, actions.click, actions.menu end
    else
        slot.look, slot.name, slot.nameColour = "pending", getText(WORDS.slotUsed), InfoWindow.NOTE_COLOUR
    end
    return slot
end

-- The kind's brine dragged onto the slot: the first container holding a starter's worth.
function BrineBarrelUI.judgeStarter(barrel, items)
    speakFor(barrel)
    local refusal = BrineBarrel.starterRefusal(barrel)
    if refusal then return { take = {}, lines = { refusalText(refusal, barrel) } } end
    local brine = BrineBarrel.batchKind(barrel).brine
    for _, item in ipairs(items) do
        if BrineBarrel.onlyFluid(item, brine.fluid) >= brine.starter - 1e-6 then
            return { take = { item }, lines = { say(WORDS.dropStarter, brine.starter) } }
        end
    end
    return { take = {}, lines = { refusalText("NoStarterBrine", barrel) } }
end

-- Brine and clean water dragged onto a packing barrel's tank, for a kind whose brine is poured: the containers holding
-- only those, until the barrel is full.
function BrineBarrelUI.judgeMix(barrel, items, kind)
    local refusal = BrineBarrel.mixRefusal(barrel, kind)
    if refusal then return { take = {}, lines = { refusalText(refusal, barrel) } } end
    local room = kind.brine.max - (barrel.brine or 0)
    local take, litres = {}, 0
    for _, item in ipairs(items) do
        local water, brine = TPBrineBarrel.mixIn(item, kind)
        if water and water + brine > 0 and litres < room - 1e-6 then
            table.insert(take, item)
            litres = litres + water + brine
        end
    end
    if #take == 0 then return { take = {}, lines = { refusalText("NotBrine", barrel) } } end
    return { take = take, lines = { say(WORDS.dropMix, litresText(math.min(litres, room))) } }
end

-- The kind's brine dragged onto the tank: the containers holding it, until the barrel is full (Pour In Brine).
-- The kind's own brine dragged on, as Pour In Brine.
local function judgePour(barrel, items, kind)
    local refusal = BrineBarrel.pourRefusal(barrel, kind)
    if refusal then return { take = {}, lines = { refusalText(refusal, barrel) } } end
    local brine = kind.brine
    local room = brine.max - BrineBarrel.brineOf(barrel)
    local take, litres = {}, 0
    for _, item in ipairs(items) do
        local held = BrineBarrel.pourable(item, kind)
        if held > 0 and litres < room - 1e-6 then
            table.insert(take, item)
            litres = litres + held
        end
    end
    if #take == 0 then return { take = {}, lines = { refusalText("NotBrine", barrel) } } end
    return { take = take, lines = { say(WORDS.dropBrine, litresText(math.min(litres, room))) } }
end

-- What is dragged onto the tank: Brine and water (or the kind's old brine) over a packing barrel of a poured kind, else
-- the kind's own brine poured in. An empty barrel no kind has claimed: a kind of plain brine strong enough for it, else
-- the first kind that takes it (judged.mode, kindId).
function BrineBarrelUI.judgeBrine(barrel, items)
    speakFor(barrel)
    local kind = BrineBarrel.batchKind(barrel)
    local stage = BrineBarrel.stage(barrel)
    local function judged(forKind)
        local open = stage == BrineBarrel.EMPTY or stage == BrineBarrel.PACKING or BrineBarrel.topUp(barrel, forKind)
        local result = (forKind.brine.poured and open) and BrineBarrelUI.judgeMix(barrel, items, forKind) or judgePour(barrel, items, forKind)
        result.mode, result.kindId = (forKind.brine.poured and open) and "mix" or "pour", forKind.id
        return result
    end
    if kind then return judged(kind) end
    -- A kind of plain brine first: brine strong enough for it starts its barrel (Dairy's salted eggs, user session 99);
    -- weaker goes to the next kind that takes it (the cheese's Brine and water).
    for _, each in ipairs(BrineBarrel.kinds()) do
        if each.brine.plain then
            speak(each)
            local result = judged(each)
            if #result.take > 0 then return result end
        end
    end
    local first
    for _, each in ipairs(BrineBarrel.kinds()) do
        speak(each)
        local result = judged(each)
        if #result.take > 0 then return result end
        first = first or result
    end
    speak(nil)
    return first or { take = {}, lines = {} }
end

-- The cells of an empty barrel no kind has claimed (or with no kind registered): what is dragged on packs, the first
-- kind that takes it.
local function defaultHolding(drop)
    return { kind = "cells", name = getText(WORDS.infoContents), share = 0, colour = LOAD_COLOUR, amount = getText(WORDS.nothing),
        drop = #BrineBarrel.kinds() > 0 and drop or nil }
end

function BrineBarrelUI.holding(barrel, drop, now)
    speakFor(barrel)
    local ui = uiOf(barrel)
    if ui then return ui.holding(barrel, drop, now) end
    return defaultHolding(drop)
end

-- The window's buttons (kraut_info_mock): while packing Salt and Compress (greyed with the reason, as the menu's) and
-- Unpack (n); once ready one button a product left, opening One and All (n) (user, session 72), and Draw Starter;
-- brine only, Drain Brine (and Pour Out when it is mouldy); spoiled, Empty; Unseal while the press is on, once it is done. act(mode, pieces, which)
-- does it; kit is compressKit's while packing, else { drawRoom, drainRoom }: whether a container in reach has room for
-- a starter or for the brine (false greys the button, as the menu's red row).
function BrineBarrelUI.buttons(barrel, kit, act)
    speakFor(barrel)
    local stage = BrineBarrel.stage(barrel)
    local ui, kind = uiOf(barrel)
    local buttons = {}
    if not kind then
        if BrineBarrel.pressed(barrel) then
            table.insert(buttons, { title = getText(barrel.lid and WORDS.unsealLid or WORDS.unseal), icon = barrel.lid and "Item_Plank" or "Item_FlatRock",
                enabled = true, tooltip = getText(WORDS.unsealHelp), onClick = function() act("unseal") end })
        end
        if barrel.cover then
            table.insert(buttons, { title = getText(CORE_WORDS.uncover), icon = "Item_Plank", enabled = true,
                tooltip = getText(CORE_WORDS.uncoverHelp), onClick = function() act("uncover") end })
        end
        return buttons
    end
    if stage == BrineBarrel.PACKING then
        local refusal = BrineBarrel.sealRefusal(barrel, kit)
        table.insert(buttons, { title = say(WORDS.compress, BrineBarrel.saltNeeded(barrel)), icon = sealIcon(kind),
            enabled = refusal == nil, tooltip = refusal and refusalText(refusal, barrel) or getText(WORDS.compressHelp),
            onClick = function() act("compress") end })
        table.insert(buttons, { title = say(WORDS.buttonUnpack, kind.packed(barrel)), icon = RETURNED_ICON, enabled = true,
            tooltip = getText(WORDS.unpackHelp), onClick = function() act("unpack") end })
    elseif stage == BrineBarrel.READY then
        for _, row in ipairs(ui and takeRowsOf(barrel, ui, kind) or {}) do
            local left = row.left
            if left > 0 then
                local icon, which = row.icon, row.which
                local all = {}
                for i = 1, left do all[i] = false end
                local rows = { { title = getText(WORDS.one), icon = icon, enabled = true, onClick = function() act("take", { false }, which) end } }
                if left > 1 then
                    table.insert(rows, { title = say(WORDS.all, left), icon = icon, enabled = true, onClick = function() act("take", all, which) end })
                end
                local shut = BrineBarrel.shutBy(barrel)
                local title = row.product and say(WORDS.buttonTake, row.title, left) or row.title
                table.insert(buttons, { title = title, icon = icon,
                    enabled = not shut, tooltip = shut and refusalText(shut, barrel) or nil, menu = not shut and rows or nil })
            end
        end
        if BrineBarrel.topUp(barrel, kind) and kind.count(barrel) > 0 then
            local refusal = BrineBarrel.sealRefusal(barrel, kit)
            table.insert(buttons, { title = say(WORDS.compress, BrineBarrel.saltNeeded(barrel)), icon = sealIcon(kind),
                enabled = refusal == nil, tooltip = refusal and refusalText(refusal, barrel) or getText(WORDS.compressHelp),
                onClick = function() act("compress") end })
            table.insert(buttons, { title = say(WORDS.buttonUnpack, kind.count(barrel)), icon = RETURNED_ICON, enabled = true,
                tooltip = getText(WORDS.unpackHelp), onClick = function() act("unpack") end })
        end
        if BrineBarrel.hasStarter(kind) then
            local refusal = BrineBarrel.drawRefusal(barrel) or (kit.drawRoom == false and "NoContainer") or nil
            table.insert(buttons, { title = say(WORDS.drawStarter, kind.brine.starter), icon = BRINE_ICON, enabled = refusal == nil,
                tooltip = refusal and refusalText(refusal, barrel) or getText(WORDS.drawHelp), onClick = function() act("draw") end })
        end
    end
    -- A kind of plain brine: Stir In Salt (greyed with the reason) while it holds brine.
    if kind.brine.plain and BrineBarrel.saltRefusal(barrel) ~= "NoBrine" then
        local refusal = BrineBarrel.saltRefusal(barrel, kit.salt or 0)
        table.insert(buttons, { title = say(WORDS.stirSalt, BrineBarrel.saltRoom(barrel)), icon = "Item_Salt", enabled = refusal == nil,
            tooltip = refusal and refusalText(refusal, barrel) or getText(WORDS.stirSaltHelp), onClick = function() act("salt") end })
    end
    if stage == BrineBarrel.BRINE then
        local refusal = BrineBarrel.shutBy(barrel) or (kit.drainRoom == false and "NoContainer") or nil
        table.insert(buttons, { title = say(WORDS.drainBrine, litresText(barrel.brine)), icon = BRINE_ICON, enabled = refusal == nil,
            tooltip = refusal and refusalText(refusal, barrel) or getText(WORDS.drainHelp), onClick = function() act("drain") end })
        if barrel.brineSpoiled then
            local shut = BrineBarrel.pourOutRefusal(barrel)
            table.insert(buttons, { title = say(WORDS.pourOut, litresText(barrel.brine)), icon = RETURNED_ICON, enabled = shut == nil,
                tooltip = shut and refusalText(shut, barrel) or getText(WORDS.pourOutHelp), onClick = function() act("pourout") end })
        end
    elseif stage == BrineBarrel.SPOILED then
        table.insert(buttons, { title = getText(WORDS.empty), icon = RETURNED_ICON, enabled = true,
            onClick = function() act("empty") end })
    end
    -- A kind with cover: Cover (greyed with no plank) or Uncover, any time.
    if barrel.cover then
        table.insert(buttons, { title = getText(CORE_WORDS.uncover), icon = "Item_Plank", enabled = true,
            tooltip = getText(CORE_WORDS.uncoverHelp), onClick = function() act("uncover") end })
    elseif kind.cover and BrineBarrel.coverRefusal(barrel) ~= "NoCover" then
        local refusal = BrineBarrel.coverRefusal(barrel) or (kit.plank == false and "NoBoard") or nil
        table.insert(buttons, { title = getText(CORE_WORDS.cover), icon = "Item_Plank", enabled = refusal == nil,
            tooltip = refusal and refusalText(refusal, barrel) or getText(CORE_WORDS.coverHelp), onClick = function() act("cover") end })
    end
    if BrineBarrel.pressed(barrel) and stage ~= BrineBarrel.FERMENTING then
        table.insert(buttons, { title = getText(barrel.lid and WORDS.unsealLid or WORDS.unseal), icon = sealIcon(not barrel.lid and kind or { press = "lid" }), enabled = true,
            tooltip = getText(WORDS.unsealHelp), onClick = function() act("unseal") end })
    end
    return buttons
end

BarrelWindow = InfoWindow:derive("TraditionalPreservationCoreBrineBarrelWindow")

function BarrelWindow:new(playerObj, station)
    local o = InfoWindow.new(self, playerObj, station)
    o.title = getText(CORE_WORDS.title)
    return o
end

function BarrelWindow.open(playerObj, station)
    InfoWindow.open(BarrelWindow, playerObj, station)
end
StationReport.add(BarrelWindow, function(isoObject) return BrineBarrel.isBarrel(isoObject) and isoObject or nil end)

-- What is dragged onto the cells: while ready or down to brine, pieces put back; else pieces packed (the kind's).
local function barrelDrop(window)
    local function judge(items)
        local barrel = barrelNow(window.station)
        speakFor(barrel)
        local ui = uiOf(barrel)
        if not ui then
            -- An empty barrel no kind has claimed: the first kind that packs what is dragged judges it.
            for _, kind in ipairs(BrineBarrel.kinds()) do
                local kindUi = KIND_UI[kind.id]
                local judged = kindUi and kindUi.judgeDrop(barrel, items)
                if judged and #judged.take > 0 then return judged end
            end
            return { take = {}, lines = {} }
        end
        local stage = BrineBarrel.stage(barrel)
        -- A ready barrel taking a top-up, or a poured kind's barrel of brine only: pieces taken out go back and new
        -- ones pack, both from one drag.
        if BrineBarrel.topUp(barrel) or BrineBarrel.brineOnlyPacking(barrel) then
            local back, pack = ui.judgePutBack(barrel, items), ui.judgeDrop(barrel, items)
            if #back.take == 0 then return pack end
            if #pack.take == 0 then return back end
            local both = { take = {}, lines = {} }
            for _, judged in ipairs({ pack, back }) do
                for _, item in ipairs(judged.take) do table.insert(both.take, item) end
                for _, line in ipairs(judged.lines) do table.insert(both.lines, line) end
            end
            both.cells, both.pattern = pack.cells, pack.pattern
            return both
        end
        if stage == BrineBarrel.READY or stage == BrineBarrel.BRINE then return ui.judgePutBack(barrel, items) end
        return ui.judgeDrop(barrel, items)
    end
    local function drop(take)
        local barrel = barrelNow(window.station)
        local stage = BrineBarrel.stage(barrel)
        if stage ~= BrineBarrel.READY and stage ~= BrineBarrel.BRINE and not BrineBarrel.brineOnlyPacking(barrel) then
            return queue(window.playerObj, window.station, "pack", take)
        end
        -- Ready or brine only: pieces taken out go back; a top-up kind's own new pieces pack.
        local kind = BrineBarrel.batchKind(barrel)
        local pack, back = {}, {}
        local packs = BrineBarrel.topUp(barrel, kind) or BrineBarrel.brineOnlyPacking(barrel, kind)
        for _, item in ipairs(take) do
            table.insert((packs and kind.takes(item)) and pack or back, item)
        end
        if #pack > 0 then queue(window.playerObj, window.station, "pack", pack) end
        if #back > 0 then queue(window.playerObj, window.station, "putback", back) end
    end
    return { judge = judge, drop = drop }
end

local function starterActions(window)
    local function judge(items) return BrineBarrelUI.judgeStarter(barrelNow(window.station), items) end
    local function drop(take) queue(window.playerObj, window.station, "starter", take) end
    local function click()
        local kind = BrineBarrel.batchKind(barrelNow(window.station))
        local holders = kind and brineHolders(window.playerObj, kind.brine.starter, kind) or {}
        if holders[1] then queue(window.playerObj, window.station, "starter", { holders[1] }) end
    end
    return { drop = { judge = judge, drop = drop }, click = click }
end

local function brineDrop(window)
    local function judge(items) return BrineBarrelUI.judgeBrine(barrelNow(window.station), items) end
    local function drop(take)
        local judged = BrineBarrelUI.judgeBrine(barrelNow(window.station), take)
        if judged.mode then queue(window.playerObj, window.station, judged.mode, take, false, judged.kindId) end
    end
    return { judge = judge, drop = drop }
end

function BarrelWindow:refresh()
    local barrel = barrelNow(self.station)
    local stage = BrineBarrel.stage(barrel)
    local kind = BrineBarrel.batchKind(barrel)
    local kit = {}
    if stage == BrineBarrel.PACKING or BrineBarrel.topUp(barrel, kind) then
        kit = compressKit(self.playerObj)
    elseif stage == BrineBarrel.READY and BrineBarrel.hasStarter(kind) then
        kit.drawRoom = roomHolders(self.playerObj, kind.brine.fluid, kind.brine.starter)[1] ~= nil
    elseif stage == BrineBarrel.BRINE then
        kit.drainRoom = drainHolders(self.playerObj, barrel)[1] ~= nil
    end
    if kind and kind.brine.plain then kit.salt = Uses.count(self.playerObj, ItemTag.SALT) end
    if kind and kind.cover then
        kit.plank = findItems(self.playerObj, function(item) return item:getFullType() == BrineBarrel.BOARD end)[1] ~= nil
    end
    self.barrelView = { barrel = barrel, status = statusOf(self.station, barrel), kit = kit }
    -- A kind's piece list (salted eggs' batches), made anew each refresh.
    local ui = kind and KIND_UI[kind.id]
    if ui and ui.pieceRows and stage == BrineBarrel.READY then
        local playerObj, station = self.playerObj, self.station
        speakFor(barrel)
        self.barrelView.pieceRows = ui.pieceRows(barrel, self.barrelView.status, function(which, count)
            local all = {}
            for i = 1, count do all[i] = false end
            queue(playerObj, station, "take", all, false, which)
        end)
    end
    self.drop = self.drop or barrelDrop(self)
    self.starter = self.starter or starterActions(self)
    self.brineDrop = self.brineDrop or brineDrop(self)
end

function BarrelWindow:barrelButtons(y)
    local playerObj, station = self.playerObj, self.station
    local buttons = BrineBarrelUI.buttons(self.barrelView.barrel, self.barrelView.kit, function(mode, pieces, which)
        if mode == "compress" then return onCompress(playerObj, station, compressKit(playerObj)) end
        if mode == "cover" then
            local plank = findItems(playerObj, function(item) return item:getFullType() == BrineBarrel.BOARD end)[1]
            if plank then queue(playerObj, station, "cover", nil, { plank }) end
            return
        end
        if mode == "draw" then
            local brine = BrineBarrel.batchKind(self.barrelView.barrel).brine
            local holders = roomHolders(playerObj, brine.fluid, brine.starter)
            if holders[1] then queue(playerObj, station, "draw", { holders[1] }) end
            return
        end
        if mode == "drain" then
            local take = drainHolders(playerObj, self.barrelView.barrel)
            if #take > 0 then queue(playerObj, station, "drain", take) end
            return
        end
        queue(playerObj, station, mode, pieces, false, which)
    end)
    return self:buttonRow(y, buttons)
end

function BarrelWindow:render()
    ISCollapsableWindow.render(self)
    if self.isCollapsed or not self.barrelView then return end
    local barrel, status = self.barrelView.barrel, self.barrelView.status
    local ui, kind = uiOf(barrel)
    local word, text, look = BrineBarrelUI.band(barrel, status)
    local y = self:band(word, text, look[1], look[2])
    y = self:stationBlock(y, STATION_ICON, status.place, status.temperature, ui and ui.rows and ui.rows(status) or {})
    y = self:section(y, "IGUI_TraditionalPreservationCore_SectionHolds")
    local holds = { BrineBarrelUI.holding(barrel, self.drop) }
    if ui then
        if BrineBarrel.hasStarter(kind) then table.insert(holds, 1, BrineBarrelUI.starterSlot(barrel, self.starter)) end
        table.insert(holds, BrineBarrelUI.brineHolding(barrel, self.brineDrop))
    elseif #BrineBarrel.kinds() > 0 then
        -- An empty barrel no kind has claimed: its tank takes any kind's brine.
        table.insert(holds, BrineBarrelUI.brineHolding(barrel, self.brineDrop))
    end
    speakFor(barrel)
    y = self:holds(y, holds, getText(WORDS.lore))
    y = self:barrelButtons(y)
    if self.barrelView.pieceRows then
        y = self:pieceListBlock(y, ui.pieceSection, ui.pieceLabel(barrel), self.barrelView.pieceRows)
    elseif self.pieceListUI then
        require("TraditionalPreservationCore/PieceList").show(self, false)
    end
    local notes = {}
    if status.stage == BrineBarrel.FERMENTING then
        local label, barText, slow
        if ui and ui.bar then
            label, barText, slow = ui.bar(barrel, status)
        else
            label, barText = WORDS.infoWork, say(WORDS.barText, UI.percent(status.progress or 0), UI.percent(status.rate or 0))
            slow = not status.hoursLeft
        end
        y = self:section(y, "IGUI_TraditionalPreservationCore_SectionWorking")
        y = self:bar(y, label, status.progress, slow and SLOW_COLOUR or WORK_COLOUR, barText)
    end
    if status.stage == BrineBarrel.EMPTY or status.stage == BrineBarrel.PACKING then table.insert(notes, getText(WORDS.noteDrag)) end
    table.insert(notes, getText(WORDS.note .. status.stage))
    if status.stage == BrineBarrel.FERMENTING then table.insert(notes, getText(WORDS.infoAssumes)) end
    self:drawNotes(y, notes)
end

-- A barrel with anything in it stays where it is: packing, fermenting or pieces waiting, its time goes by its place
-- (user, 2026-11-19: no station is moved mid-process), and so does one with its plank and stone on (Unseal first).
-- Empty, it picks up as any moveable.
UI.keepInPlace(function(isoObject)
    if not BrineBarrel.isBarrel(isoObject) or not isoObject:hasModData() then return nil end
    local movableData = isoObject:getModData().movableData
    local barrel = movableData and movableData[BrineBarrel.KEY]
    return (barrel ~= nil and (BrineBarrel.stage(barrel) ~= BrineBarrel.EMPTY or BrineBarrel.shut(barrel))) or nil
end)
-- Nor in front of a door (Doors).
UI.keepDoorsFree(BrineBarrel.SPRITES)

-- Its menu.
local function onFillContextMenu(playerNum, context, worldobjects, test)
    local seen = {}
    for _, isoObject in ipairs(worldobjects) do
        if BrineBarrel.isBarrel(isoObject) and not seen[isoObject] then
            -- Vanilla's probe for a controller's prompt: say there is a menu, do no work.
            if test then return ISWorldObjectContextMenu.setTest() end
            seen[isoObject] = true
            -- A barrel built or placed this session isn't tracked until its area reloads, so its menu starts it.
            if TraditionalPreservationCoreBrineBarrel then TraditionalPreservationCoreBrineBarrel.track(isoObject) end
            addBarrelMenu(context, getSpecificPlayer(playerNum), isoObject)
        end
    end
end

Events.OnFillWorldObjectContextMenu.Add(onFillContextMenu)

return BrineBarrelUI
