-- Traditional Preservation core: records the weather into lime's settling ledger (Lime), so milk of lime settles by
-- the place it stands in, as every fluid kind's age counts (FluidAgeing).
if isClient() then return end

local Lime = require "TraditionalPreservationCore/Lime"
local Weather = require "TraditionalPreservationCore/Weather"

Weather.onReading(function(now, climate)
    Lime.recordWeather(now, climate:getTemperature())
end)
