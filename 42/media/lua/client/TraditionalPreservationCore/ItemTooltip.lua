-- Traditional Preservation core: lines of TP's own in an item's inventory and loot tooltip, the one wrap of
-- ISToolTipInv.render (Salt's brine strength, the keeping lines of KeepingTooltip.lua). A mod adds a function that
-- gives an item's text, or nil:
--     ItemTooltip.add(function(item) return ... end)
--     ItemTooltip.add(strengthLine, { sameLine = true })   -- before the item's own text on its line (Salt's brine)
-- The engine draws an item's Tooltip text through Translator.getText, a label that takes "\n" for more lines, so
-- the lines go in as that text for the one draw (each "%" doubled: the engine formats it) and come out again
-- (setTooltip keeps it in modData, which would otherwise be saved; ENGINE_NOTES "Item tooltip text"). Compare with
-- vanilla's ISToolTipInv.render after a game update.
-- A TP item's text is wrapped to the tooltip: vanilla draws its own text as one line, and a long TP description (300
-- and more characters) made the box as wide as the screen, pushed to its left edge (user, 2026-12-10, mock
-- art/item_tooltip_wrap_mock.png). Each line breaks at the item's name's width, within MIN_W and MAX_W at the Small
-- tooltip font (scaled with the tooltip font the options pick).
require "ISUI/ISToolTipInv"
local Wrap = require "TraditionalPreservationCore/Wrap"

local ItemTooltip = {}

local adders = {}

ItemTooltip.MIN_W = 360
ItemTooltip.MAX_W = 440

-- A string's width in a font, in pixels (the engine's; a test puts its own).
function ItemTooltip.measure(font, s)
    return getTextManager():MeasureStringX(font, s)
end

-- The width a TP item's lines wrap at: its name's, within MIN_W and MAX_W, scaled from the Small font to font's.
function ItemTooltip.wrapWidth(font, name)
    local scale = getTextManager():getFontHeight(font) / getTextManager():getFontHeight(UIFont.Small)
    return math.max(ItemTooltip.MIN_W * scale, math.min(ItemTooltip.MAX_W * scale, ItemTooltip.measure(font, name or "")))
end

-- text with every line longer than width broken between words, as many lines as it takes.
function ItemTooltip.wrap(text, width, font)
    local out = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do
        if ItemTooltip.measure(font, line) <= width then
            table.insert(out, line)
        else
            local current = nil
            for word in line:gmatch("%S+") do
                local trial = current and (current .. " " .. word) or word
                if current and ItemTooltip.measure(font, trial) > width then
                    table.insert(out, current)
                    current = word
                else
                    current = trial
                end
            end
            table.insert(out, current or "")
        end
    end
    return table.concat(out, "\n")
end

function ItemTooltip.add(fn, options)
    table.insert(adders, { fn = fn, sameLine = options and options.sameLine or false })
end

-- The item's TP text, with its own text after: on the same line, after a space, when every line given asked for
-- that, else under them. Nil when no adder gave anything.
function ItemTooltip.text(item, own)
    local lines, sameLine = {}, true
    for _, adder in ipairs(adders) do
        local text = adder.fn(item)
        if text and text ~= "" then
            table.insert(lines, text)
            sameLine = sameLine and adder.sameLine
        end
    end
    if #lines == 0 then return nil end
    local text = table.concat(lines, "\n")
    if own then text = text .. (sameLine and " " or "\n") .. getText(own) end
    return text
end

-- The engine formats the text it draws (Translator.getText runs String.formatted, ENGINE_NOTES): a lone "%" ("40%,")
-- is a bad format, which throws in debug mode and leaves the tooltip empty. Doubled, it draws as one.
local function forEngine(text)
    return (text:gsub("%%", "%%%%"))
end

local function isTP(item)
    return item:getFullType():find("^TraditionalPreservation") ~= nil
end

-- ISToolTipInv.item isn't always an InventoryItem (the pour window's tooltip holds something else).
Wrap.method("ISToolTipInv", "render", function(vanillaRender, self)
    local item = self.item
    if not item or not instanceof(item, "InventoryItem") then return vanillaRender(self) end
    local own = item:getTooltip()
    local text = ItemTooltip.text(item, own)
    local tp = isTP(item)
    if not text and not (tp and own) then return vanillaRender(self) end
    text = text or getText(own)
    if tp and self.tooltip then
        local font = self.tooltip:getFont()
        text = ItemTooltip.wrap(text, ItemTooltip.wrapWidth(font, item:getDisplayName()), font)
    end
    item:setTooltip(forEngine(text))
    -- Protected so the item's own tooltip is put back even if vanilla's draw fails; the error is raised again after.
    local ok, err = pcall(vanillaRender, self)
    item:setTooltip(own)
    item:getModData().Tooltip = nil
    if not ok then error(err) end
end)

return ItemTooltip
