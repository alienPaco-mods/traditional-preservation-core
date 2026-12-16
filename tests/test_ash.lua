-- Checks the Stone Hearth's ash (Fire.gatherAsh, ashToNext, dropAsh): a Wood Ash for every 20 hours of fuel burned,
-- banked hours at a third, counted from the record so time away gives what watching gives; dropped into the firebox
-- while it has room, the rest waiting in the pit up to 20. Run from TraditionalPreservationCore: luajit tests/test_ash.lua
local H = dofile("tests/harness.lua")
local check, near = H.check, H.near
package.path = "42/media/lua/shared/?.lua;" .. package.path
H.installClock(100)
H.installModData()
H.installEvents()

local Fire = require "TraditionalPreservationCore/Fire"

-- A firebox: holds weight up to capacity, as vanilla's hasRoomFor.
local function firebox(capacity, weight)
    local box = { capacity = capacity, weight = weight or 0, added = {} }
    function box:hasRoomFor(_, more) return self.weight + more <= self.capacity end
    function box:AddItem(fullType)
        table.insert(self.added, fullType)
        self.weight = self.weight + Fire.ASH_WEIGHT
    end
    return box
end

-- A fire watched hour by hour, against the same fire looked at once at the end.
local function burn(record, now, mode, ends)
    Fire.logFire(record, now, mode, ends)
    Fire.gatherAsh(record)
end

local watched, away = {}, {}
burn(watched, 0, Fire.STOKED, 30)
burn(away, 0, Fire.STOKED, 30)
for hour = 1, 30 do burn(watched, hour, Fire.STOKED, 30) end
burn(away, 30, Fire.STOKED, 30)
check("a fire from before starts with no ash", near(Fire.ashToNext({ stokedHours = 500 }), 0))
check("30 stoked hours: one Wood Ash in the pit, half way to the next", watched.ashPit == 1 and near(Fire.ashToNext(watched), 0.5))
check("looked at once after 30 hours: the same as watched", away.ashPit == 1 and near(Fire.ashToNext(away), 0.5))

local banked = {}
burn(banked, 0, Fire.BANKED, 100)
burn(banked, 60, Fire.BANKED, 100)
check("60 banked hours burn 20 hours of fuel: one Wood Ash", banked.ashPit == 1 and near(Fire.ashToNext(banked), 0))

local out = {}
burn(out, 0, Fire.STOKED, 10)
burn(out, 50, nil, nil)
check("a fire that went out at 10 hours counts 10, not 50", near(Fire.fuelBurned(out), 10) and (out.ashPit or 0) == 0
    and near(Fire.ashToNext(out), 0.5))

local long = {}
burn(long, 0, Fire.STOKED, 1000)
burn(long, 1000, Fire.STOKED, 1000)
check("1000 hours with nowhere to drop: the pit stops at 20", long.ashPit == Fire.ASH_PIT_MOST)

local box = firebox(15, 14)
check("a firebox with 1 weight of room takes 2 Wood Ash", Fire.dropAsh(long, box) == 2 and #box.added == 2
    and box.added[1] == Fire.WOOD_ASH and long.ashPit == 18)
check("a full firebox takes none; the pit keeps them", Fire.dropAsh(long, box) == 0 and long.ashPit == 18)
box.weight = 0
check("room again: the pit empties into it", Fire.dropAsh(long, box) == 18 and long.ashPit == nil)
check("nothing waiting: nothing drops", Fire.dropAsh(long, firebox(15)) == 0)
check("no firebox: the pit keeps its ash", Fire.dropAsh({ ashPit = 3 }, nil) == 0)

H.done()
