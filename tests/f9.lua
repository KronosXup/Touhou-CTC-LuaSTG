-- F9 uses the last movement sample at a tick boundary, but latches actions.
package.path = 'src/?.lua;' .. package.path
local Session = require('session')
local Key = require('keys')
local Replay = require('replay')
local ffi = require('ffi')

local function play(ship, short)
    local s = Session.new({
        player = ship,
        stage = -1,
        level = 1,
        route = 0,
        seed = 897201,
        reference = true,
        direct = true,
        wholeStep = true,
        enhancedPickup = true,
        shortVolley = short,
        clearPlus = true,
        cutMissLaser = true,
        fixReentry = true,
    })
    s.world.stage.Stage1A = function()
        coroutine.yield(2000)
    end
    for _ = 1, 188 do
        s:advance(0, 1)
    end
    assert(s.scene == 'play' and s.world.tick == 188)
    return s
end

for ship = 1, 4 do
    for _, short in ipairs({ true, false }) do
        for phase = 1, 8 do
            local session = play(ship, short)
            local p, actor = session.world.p, session.world.player
            local shot, calls, frame = actor.BasicShot, {}, 0
            function actor:BasicShot(...)
                -- The feedback preview uses a temporary actor. Count live volleys only.
                if self == actor then
                    calls[#calls + 1] = frame
                end
                return shot(self, ...)
            end
            local x = p.x
            for tick = 1, 31 do
                frame = tick
                for sample = 1, 8 do
                    local tap = tick == 1 and sample == phase
                    local mask = tap and (Key.SLOW + Key.SHOT + Key.RIGHT) or Key.SLOW
                    session:advance(mask, 0.125)
                    if tick == 1 and sample < 8 then
                        assert(#calls == 0 and p.x == x)
                    end
                end
            end
            assert(#calls == (short and 3 or 6) and calls[1] == 1)
            local moved = phase == 8 and p.low or 0
            assert(math.abs(p.x - x - moved) < 1e-6)
        end
    end
end

-- Use the least recent format that preserves each recording's decisions.
local session = play(4, true)
local t, w = session.recording, session.world
local function format(name, legacy, clear, reentry)
    assert(Replay.prepare(t, w))
    assert(ffi.string(t.h.signature, 7) == name)
    local opts = Replay.options(t, {})
    assert(opts.shortVolley and opts.enhancedPickup and opts.direct)
    assert(opts.legacyFSD == legacy and opts.clearPlus == clear and opts.fixReentry == reentry)
end
format('CTCF915', true, false, false)
w.fsdStartupHandled = true
format('CTCF916', false, false, false)
w.beamCutUsed = true
format('CTCF919', false, true, false)
assert(Replay.options(t, {}).legacyOrb)
w.beamCutUsed, w.orbUsed = false, true
format('CTCF919', false, true, false)
assert(not Replay.options(t, {}).legacyOrb)
w.beamContactSkipped = true
format('CTCF920', false, true, true)
print('PASS: F9 movement, taps, legacy volleys and replay rules')
