-- A partial input sample can precede the next script tick. Draw the first frame
-- of the original player action in isolated state, without touching the active
-- actor's tasks, objects, score, random sequence, timers or available resources.
local F = {}
local B = require('bridge')
local Key = require('keys')
local held = Key.held
local copy = require('world').copy

local function shadow(w, keys)
    local q = setmetatable(copy(w), getmetatable(w))
    q.audio = nil
    q.graphics = nil
    q.frameInput = nil
    q.feedback = nil
    q.boss = nil
    q.bomb = nil
    q.p = copy(w.p)
    q.keys = keys
    q.oldkeys = 0
    q.data = {}
    q.storage = {}
    for key, area in pairs(w.data) do
        q.data[key] = copy(area)
    end
    for key, area in pairs(w.storage) do
        q.storage[key] = copy(area)
    end
    q.enemies = {}
    q.shots = {}
    q.allies = {}
    q.objects = {}
    q.items = {}
    q.lookup = {}
    q.flares = {}
    q.scripts = {}
    q.effects = {}
    q.queue = {}
    q.drawState = {}
    local e = setmetatable(copy(w.player), getmetatable(w.player))
    e.w = q
    q.player = e
    e.tasks = {}
    e.spareTasks = nil
    e.plans = {}
    e.targets = {}
    e.draw = {}
    e.circles = {}
    B.playerKeys(e, keys)
    q.p.slow = e.m_bFlanKeySlow
    e.m_bFlanKeyUp = held(keys, Key.UP)
    e.m_bFlanKeyDown = held(keys, Key.DOWN)
    e.m_bFlanKeyLeft = held(keys, Key.LEFT)
    e.m_bFlanKeyRight = held(keys, Key.RIGHT)
    q.elapsed = 0
    return q, e
end

function F.sample(w, keys, pressed)
    if w.freezePlayer or w.dialog or w.p.respawn > 0 or not w.stage.m_bResume then return end
    local e, p = w.player, w.p
    local last = w.boss and w.boss.last
    local disabled = not e.m_bFlanPlayerShotEnable or w.forbidShot or p.death > 0
    local bomb = held(pressed, Key.BOMB) and not w.forbidBomb and not w.bomb and not last and p.bombs > 0
    local volley = held(pressed, Key.SHOT) and not disabled and not e.m_bFranPlayerShot
    local sent = held(pressed, Key.USER) and not disabled and not last and not w.bomb and not bomb
    local orb
    if sent then
        for _, o in ipairs(w.allies) do
            if o.owner == e and o.pic == e.US_BLANK64 and o.damage == 0.1 and not o.dead then
                orb = o
                break
            end
        end
        if not orb and (e.m_nInYanGauge <= 254 or (e.seenHakurei or 0) <= 0) then sent = false end
    end
    if not (bomb or volley or sent) then return end
    local q, actor = shadow(w, keys)
    if bomb then
        actor:SpellCard()
        q.guard = q.bomb ~= nil
    elseif sent then
        if orb then
            actor:InYanShockWave(orb.x, orb.y, orb.age)
        else
            actor:InYanShot()
        end
        q.orb = true
    end
    if volley then
        actor:onShot(actor.m_nFlanCount, actor:GetPhase(), actor.m_nFlanPhaseCount, actor.m_nFlanPrevPhase)
        q.volley = true
    end
    w.feedback = q
end

return F
