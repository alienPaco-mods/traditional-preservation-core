-- Traditional Preservation core: the Base Ledger's desk (ROADMAP section 12). Its window, every TP station and the
-- stored food and fluids within 30 tiles as the player last saw them, comes later; for now the desk keeps out of a
-- door's front, as every TP station does.
local Tiles = require "TraditionalPreservationCore/Tiles"
local UI = require "TraditionalPreservationCore/UI"

local BaseLedgerUI = {}

UI.keepDoorsFree(Tiles.LEDGERS)

return BaseLedgerUI
