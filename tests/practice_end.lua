-- Regression for practice capture/timeout end visuals.
package.path = 'src/?.lua;' .. package.path
local function noop() end
local calls = {}
local R = setmetatable({
    system = 'system',
    atlas = 'atlas',
    pic = function(...)
        calls[#calls + 1] = { ... }
    end,
}, {
    __index = function()
        return noop
    end,
})
package.loaded.gfx = R
package.loaded.text = { number = noop, print = noop }
local screen = require('screen')
local W = require('world')
local B = require('bridge')
local function bossWorld(timeout, captured, durable)
    local w = W.new({ stage = -1, player = 1, testing = { safe = true } })
    local b = B.new(w, 'script/thc/s_07.dnh', '', 210, 180, 0, 0)
    b.isBoss = true
    b.bonus = 1000
    b.m_bSpellPractice = true
    b.hp = 0
    b.timeout = timeout
    b.lifeEnd = 0
    b.durable = durable
    b.MainLoop = noop
    b.Finalize = noop
    w:id(b)
    w.boss = b
    w.enemies = { b }
    if captured then
        w.tick = 0
        w:finishEnemy(b)
    else
        w.tick = 0
        w:enemyFrame(b)
        w.tick = 1
        w:enemyFrame(b)
    end
    return w, b
end
do
    local w, b = bossWorld(true, false)
    assert(not b.exitBurst, 'timeout must not expand the red spell clock')
    local typ11, typ6 = 0, 0
    for _, f in ipairs(w.flares) do
        if f.typ == 11 then
            typ11 = typ11 + 1
        elseif f.typ == 6 then
            typ6 = typ6 + 1
        end
    end
    assert(typ11 == 1 and typ6 == 0, 'practice timeout white dissolve only')
end
do
    local w, b = bossWorld(false, true)
    assert(b.exitBurst and b.exitBurst.typ == 11, 'capture keeps expanding clock')
    for _, f in ipairs(w.flares) do
        assert(f.typ ~= 6, 'practice capture must replace typ6')
    end
end
do
    local w, b = bossWorld(true, false, true)
    assert(b.captured and b.exitBurst and b.exitBurst.typ == 11, 'survival must expand the clock')
end
-- Practice failLast/failed keeps its original failure presentation.
do
    local w = W.new({ stage = -1, player = 1, testing = { safe = true } })
    local b = B.new(w, 'script/thc/s_07.dnh', '', 210, 180, 0, 0)
    b.isBoss = true
    b.bonus = 1000
    b.m_bSpellPractice = true
    b.hp = 0
    b.timeout = false
    b.lifeEnd = 0
    b.failed = true
    b.failLast = 1
    b.MainLoop = noop
    b.Finalize = noop
    w:id(b)
    w.boss = b
    w.enemies = { b }
    w.tick = 0
    w:finishEnemy(b)
    assert(not b.exitBurst, 'failed practice must not expand the capture clock')
    local typ11, typ6 = 0, 0
    for _, f in ipairs(w.flares) do
        if f.typ == 11 then
            typ11 = typ11 + 1
        elseif f.typ == 6 then
            typ6 = typ6 + 1
        end
    end
    assert(typ11 == 0 and typ6 == 1, 'failed practice keeps original typ6 only')
end
-- Draw profile: long radius ~130 at frame 8, fades and disappears by frame 53.
do
    local w = W.new({ stage = -1, player = 1, testing = { safe = true } })
    local e = w.stage
    e.BackGround = noop
    e.DrawTopObject = noop
    e.DrawBottomObject = noop
    w.objects = {}
    w.enemies = {}
    w.shots = {}
    w.allies = {}
    w.items = {}
    w.flares = {}
    w.status = false
    w.renderFrame = false
    w.player.DrawLoop = noop
    w:burst(224, 240, 20, 53, 11)
    local function paint()
        calls = {}
        screen.world(w)
        local out = {}
        for _, p in ipairs(calls) do
            if p[1] == 'builtin/effect.png' then
                out[#out + 1] = p
            end
        end
        return out
    end
    for frame = 1, 60 do
        w.tick = w.tick + 1
        w:stepCombat()
        local pics = paint()
        if frame == 8 then
            local maxR = 0
            for _, p in ipairs(pics) do
                maxR = math.max(maxR, p[10] * p[6] / 2)
            end
            assert(math.abs(maxR - 128) < 1, 'long radius at frame 8: ' .. maxR)
        elseif frame == 30 then
            assert(#pics >= 2, 'central bloom at frame 30')
        elseif frame >= 53 then
            assert(#pics == 0, 'dissolve finished at frame ' .. frame)
        end
    end
end
print('PASS: practice timeout/capture effects, expanding clock and 53-frame dissolve')
