-- Native CTC replays. The two supported builds use the same little-endian
-- x64 layout. These are inputs for the simulation, never executable chunks.
local ffi = require('ffi')
local bit = require('bit')
local files = require('savefile')
local Key = require('keys')
local Name = require('replayname')

-- CTCRPY1 bit 9 is the final movement sample, independent of live shortcuts.
local slowFlag = 0x200
assert(Key.GAMEPLAY == slowFlag - 1)

local R = { slots = 25 }
local chunk = 1024
local limit = 60 * 60 * 60 * 3
local signature = 'CTCRPY1\0'
-- Early web recordings combine short volleys with the original step order.
local webTap = 'CTCRPY2\0'
local jpSignature = 'CTCJ201\0'
-- R2 records the state before the player's script and movement.
local r2Signature = 'CTCJ2R2\0'
-- R3 keeps that state layout and delays new top-level enemy scripts one frame.
local actorSignature = 'CTCJ2R3\0'
-- Both sampling modes store the contact position for the completed tick.
local directSignature = 'CTCF001\0'
local tapSignature = 'CTCF015\0'
-- Shot length and pickup affect simulation independently.
local pickupSignature = 'CTCF009\0'
local pickupTapSignature = 'CTCF915\0'
-- Earlier replays must retain their ReimuW0 timer handling.
local duelSignature = 'CTCF916\0'
local syncSignature = 'CTCF919\0'
local reentrySignature = 'CTCF920\0'
local directRules = {
    [reentrySignature] = { enhancedPickup = true, shortVolley = true },
    [directSignature] = {},
    [tapSignature] = { shortVolley = true },
    [pickupSignature] = { enhancedPickup = true },
    [pickupTapSignature] = { enhancedPickup = true, shortVolley = true },
    [duelSignature] = { enhancedPickup = true, shortVolley = true },
    [syncSignature] = { enhancedPickup = true, shortVolley = true },
}
local Frame = ffi.typeof('struct { double x,y; uint32_t seed; uint16_t keys,pressed; }')
local Block = ffi.typeof('$[?]', Frame)
local Header = ffi.typeof([[
struct {
    char signature[8],name[8];
    uint32_t date,seed,count;
    int32_t start;
    uint8_t player,level,route,slow,lives,continues,settings,stages;
    uint16_t spell,clear;
    uint32_t misses;
    double x,y,score;
    struct { uint32_t stage,frame; double score; } mark[6];
    uint32_t dataCRC,headerCRC;
}
]])
local headerSize, stride = ffi.sizeof(Header), ffi.sizeof(Frame)
local crcOffset = ffi.offsetof(Header, 'headerCRC')
assert(ffi.abi('le') and stride == 24 and headerSize == 176)
assert(ffi.sizeof(Header().name) == Name.limit)
local lookup = ffi.new('uint32_t[256]')
for i = 0, 255 do
    local n = i
    for _ = 1, 8 do
        n = bit.bxor(bit.rshift(n, 1), bit.band(n, 1) == 1 and 0xedb88320 or 0)
    end
    lookup[i] = n
end

local function crc(bytes)
    local p = ffi.cast('const uint8_t*', bytes)
    local v = -1
    for i = 0, #bytes - 1 do
        v = bit.bxor(bit.rshift(v, 8), lookup[bit.band(bit.bxor(v, p[i]), 255)])
    end
    return bit.bnot(v) % 4294967296
end

local function path(dir, slot)
    assert(slot >= 1 and slot <= R.slots and slot % 1 == 0)
    return ('%s/ctc_%02d.rpy'):format(dir, slot)
end

function R.directory(records)
    if records then return (records:match('^(.+[/\\])') or '') .. 'replay' end
end

-- The low five bits store display options. Mark gameplay changes only
-- when used, so unrelated runs remain playable on earlier builds.
local orbRules, dialogRules, previousContact = 32, 64, 128
local options =
    { 'CONFIG_BGG', 'CONFIG_BGG_EFFECT', 'CONFIG_BGG_FOG', 'CONFIG_BGG_CLIP', 'CONFIG_FONT_PRERENDER' }
local function first(stage) return stage < 0 and 1 or stage < 6 and stage + 1 or stage end
function R.begin(r, player, seed, config)
    local h = Header()
    ffi.copy(h.signature, signature, 8)
    h.seed, h.start, h.level, h.route, h.player, h.spell = seed, r.stage, r.level, r.route, player, r.spell
    if r.scc then
        -- All SCC scripts share a temporary game slot. Store the catalogue ID instead.
        h.spell, h.level = r.scc.number - 1, r.scc.level
    end
    h.lives, h.continues = config.CONFIG_PLAYER or 3, config.CONFIG_CONTINUE or 1
    for i, k in ipairs(options) do
        local v = config[k]
        if v == nil then v = k ~= 'CONFIG_BGG_CLIP' end
        if v then h.settings = bit.bor(h.settings, 2 ^ (i - 1)) end
    end
    h.stages = 1
    h.mark[0].stage, h.mark[0].frame = first(r.stage), 1
    return { h = h, blocks = {}, count = 0 }
end

-- Legacy recordings store the already integrated position. CTCJ2R2 and
-- CTCJ2R3 store the state before the tick and run the player callback
-- before moving, so a volley sees the same position while recording and
-- playing. CTCJ2R2 replays with its old same-frame enemy start.
function R.push(t, w, keys, pressed)
    t.bytes = nil
    local n = t.count
    if n >= limit then
        t.full = true
        return
    end
    local i = n % chunk
    if i == 0 then
        t.block = Block(chunk)
        t.blocks[#t.blocks + 1] = t.block
    end
    local f, p = t.block[i], w.p
    f.x, f.y, f.seed = p.x, p.y, w.seed
    f.keys = bit.band(keys, Key.GAMEPLAY) + (p.slow and slowFlag or 0)
    f.pressed = bit.band(pressed or 0, Key.GAMEPLAY)
    t.count = n + 1
end

function R.mark(t, w)
    local h = t.h
    if t.ready and (h.start ~= -1 or h.stages >= 6) then return end
    local s = w.stage
    if s.m_nFlanLoadResourcePercentage ~= -1 then return end
    local stage = w.data[s.FLAN_CDNS][s.FLAN_CD_STAGE]
    if not t.ready then t.ready = stage == h.mark[0].stage end
    if h.start == -1 and h.stages < 6 and stage == h.stages + 1 then
        local m = h.mark[h.stages]
        m.stage, m.frame, m.score = stage, t.count, w.score
        h.stages = h.stages + 1
    end
end

function R.lastName(storage)
    local name = storage.selection.replayName
    return Name.valid(name) and name or ''
end

local function body(t)
    local result = {}
    for i, v in ipairs(t.blocks) do
        result[i] = ffi.string(v, math.min(chunk, t.count - (i - 1) * chunk) * stride)
    end
    return table.concat(result)
end

local function position(x, y) return x >= -4096 and x <= 4096 and y >= -4096 and y <= 4096 end
local function parse(raw, size)
    assert(raw and #raw == headerSize)
    local id = raw:sub(1, 8)
    assert(id == signature or id == webTap or id == jpSignature or id == r2Signature or id == actorSignature or directRules[id])
    local h = Header()
    ffi.copy(h, raw, headerSize)
    assert(h.headerCRC == crc(raw:sub(1, crcOffset)))
    if id == webTap then assert(h.settings < 128) end
    assert(h.count > 0 and h.count <= limit and size == headerSize + h.count * stride)
    assert(h.player >= 1 and h.player <= 4 and h.route <= 3)
    local card
    if h.spell < 388 then
        assert(h.level <= 3)
    else
        local cards = require('scc').cards
        card = cards and cards[h.spell - 387]
        -- R1.00 and R2.01 reuse the same numbers with different levels.
        assert(h.start == 7 and card and card.number == h.spell + 1 and card.level == h.level)
    end
    assert(h.start >= -1 and h.start <= 5 or h.start == 7 or h.start == 10 or h.start == 11)
    assert(
        h.lives >= 1
            and h.lives <= 7
            and h.continues <= 6
            and h.slow <= 1
            and h.clear <= 1
    )
    assert(position(h.x, h.y) and h.score >= 0 and h.score < 1e16)
    local name = ffi.string(h.name, Name.limit):gsub('%z+$', '')
    assert(Name.valid(name) and h.stages >= 1 and h.stages <= (h.start == -1 and 6 or 1))
    local marks = {}
    for i = 0, h.stages - 1 do
        local m = h.mark[i]
        assert(m.stage == first(h.start) + i and m.frame <= h.count and m.score >= 0 and m.score < 1e16)
        assert(i == 0 and m.frame == 1 or i > 0 and m.frame > h.mark[i - 1].frame)
        marks[i + 1] = { stage = m.stage, frame = m.frame, score = m.score }
    end
    return {
        h = h,
        scc = card,
        name = name,
        marks = marks,
        stage = marks[#marks].stage,
        date = os.date('%y/%m/%d %H:%M', h.date),
    }
end

local function read(file, full)
    local size = assert(file:seek('end'))
    assert(file:seek('set', 0))
    local tape = parse(file:read(headerSize), size)
    if not full then return tape end
    local h = tape.h
    local data = assert(file:read(h.count * stride))
    assert(#data == h.count * stride and crc(data) == h.dataCRC)
    local frames = Block(h.count)
    ffi.copy(frames, data, #data)
    for i = 0, h.count - 1 do
        local f = frames[i]
        assert(f.keys < slowFlag * 2 and f.pressed < slowFlag and position(f.x, f.y))
    end
    tape.frames = frames
    return tape
end

function R.load(dir, slot, full)
    if not dir then return end
    local file = io.open(path(dir, slot), 'rb')
    if not file then return end
    local ok, tape = pcall(read, file, full)
    file:close()
    if ok then return tape end
    return nil, 'invalid'
end

function R.list(dir)
    local rows = {}
    for i = 1, R.slots do
        local tape, err = R.load(dir, i)
        rows[i] = tape or (err and { invalid = true } or nil)
    end
    return rows
end

function R.prepare(t, w)
    local h = t.h
    if t.full or t.count == 0 then return false end
    h.date = os.time()
    if t.sealed then return true end
    if w.options and w.options.direct then
        local id
        if w.beamContactSkipped then
            id = reentrySignature
        elseif (w.options.clearPlus and w.orbUsed) or w.beamCutUsed then
            id = syncSignature
        elseif w.fsdStartupHandled and w.options.enhancedPickup and w.options.shortVolley then
            id = duelSignature
        elseif w.options.enhancedPickup then
            id = w.options.shortVolley and pickupTapSignature or pickupSignature
        else
            id = w.options.shortVolley and tapSignature or directSignature
        end
        ffi.copy(h.signature,id,8)
    elseif w.options and w.options.reference then
        ffi.copy(h.signature,w.jp201 and actorSignature or jpSignature,8)
    end
    if w.orbUsed then h.settings = bit.bor(h.settings, orbRules) end
    if w.dialogShieldUsed then h.settings = bit.bor(h.settings, dialogRules) end
    if w.options.previousContact then h.settings = bit.bor(h.settings, previousContact) end
    h.count, h.slow = t.count, w.p.slow and 1 or 0
    h.x, h.y, h.score, h.misses = w.p.x, w.p.y, w.score, w.misses
    h.clear = w.ended == 'clear' and 1 or 0
    return true
end

local function write(dir, slot, name, t)
    assert(dir and Name.valid(name) and t.h.count == t.count and t.count > 0)
    local h = t.h
    ffi.fill(h.name, Name.limit)
    ffi.copy(h.name, name, #name)
    -- Only flatten and checksum a recording when the player commits it.
    if not t.bytes then
        t.bytes = body(t)
        h.dataCRC = crc(t.bytes)
    end
    h.headerCRC = crc(ffi.string(h, crcOffset))
    local raw = ffi.string(h, headerSize)
    local info = parse(raw, #raw + #t.bytes)
    local target = path(dir, slot)
    files.mkdir(dir)
    local file = assert(io.open(target .. '.tmp', 'wb'))
    local ok = file:write(raw, t.bytes)
    local closed = file:close()
    if not ok or not closed or not files.commit(target) then
        os.remove(target .. '.tmp')
        error('cannot commit replay')
    end
    return info
end

function R.save(...)
    local ok, value = pcall(write, ...)
    if ok then return value end
    print('CTC replay save failed', value)
end

-- The playback world has no link to the real profile. Music and sound
-- follow the viewer. The starting resources and stage options follow the run.
function R.options(tape, user, testing)
    local h = tape.h
    local id = ffi.string(h.signature, 8)
    local rules = directRules[id]
    local config = {
        CONFIG_BGM = user.CONFIG_BGM,
        CONFIG_SE = user.CONFIG_SE,
        CONFIG_PLAYER = h.lives,
        CONFIG_CONTINUE = h.continues,
    }
    for i, k in ipairs(options) do
        config[k] = bit.band(h.settings, 2 ^ (i - 1)) ~= 0
    end
    return {
        seed = h.seed,
        stage = h.start,
        level = h.level,
        route = h.route,
        spell = tape.scc and 0 or h.spell,
        scc = tape.scc,
        player = h.player,
        storage = { config = config },
        testing = testing,
        reference = id ~= signature and id ~= webTap,
        direct = rules ~= nil,
        enhancedPickup = rules and rules.enhancedPickup or false,
        shortVolley = id == webTap or (rules and rules.shortVolley) or false,
        legacyFSD = id ~= duelSignature and id ~= syncSignature and id ~= reentrySignature,
        clearPlus = id == syncSignature or id == reentrySignature,
        cutMissLaser = id == syncSignature or id == reentrySignature,
        fixReentry = id == reentrySignature,
        firstReference = id == jpSignature,
        legacySpawn = id == r2Signature,
        legacyOrb = bit.band(h.settings, orbRules) == 0,
        legacyDialogHits = bit.band(h.settings, dialogRules) == 0,
        previousContact = bit.band(h.settings, previousContact) ~= 0,
    }
end

function R.step(tape, w)
    local h = tape.h
    if w.ended or w.tick >= h.count then return 'error' end
    local f = tape.frames[w.tick]
    w.p.x, w.p.y, w.seed, w.p.slow = f.x, f.y, f.seed, f.keys >= slowFlag
    w:step(bit.band(f.keys, Key.GAMEPLAY), w.options.direct or not w.jp201, f.pressed)
    if w.tick < h.count and w.ended then return 'error' end
    if w.tick == h.count then
        -- The pause can interrupt the interval *after* the last whole tick.
        w.p.x, w.p.y, w.p.slow = h.x, h.y, h.slow ~= 0
        if w.score ~= h.score or w.misses ~= h.misses then return 'error' end
        return 'end'
    end
end

return R
