package.path = 'src/?.lua;' .. package.path
local S = require('session')
local total = 0
local function probe(ship, mode, kind, y, dx, dy, focus, leave, full, block)
    local u = S.new({
        stage = -1,
        player = ship,
        level = 1,
        route = 0,
        seed = 897201,
        reference = mode ~= 'legacy',
        direct = mode ~= 'legacy',
        wholeStep = mode ~= 'legacy',
        enhancedPickup = mode == 'boost',
    })
    local w = u.world
    local e = w.stage
    e.Stage1A = function()
        coroutine.yield(1900)
    end
    for i = 1, 188 do
        u:advance(0, 1)
    end
    e:SetCommonDataEx(e.FLAN_CDNS, e.FLAN_CD_PLAYER_POWER, full and 128 or 0)
    w.p.y = y
    if block == 'freeze' then
        w.freezePlayer = true
    elseif block == 'miss' then
        w.p.death = 55
    elseif block == 'respawn' then
        w.p.respawn = 55
    end
    local item = assert(e['ITEMEX_' .. kind])
    local get = e.ItemGet
    local count, at, n = 0, nil, 0
    local created, obj = false, e.ObjItem
    function e:ObjItem(...)
        created = true
        return obj(self, ...)
    end
    function e:ItemGet(k, ...)
        count = count + 1
        at = n
        return get(self, k, ...)
    end
    e:SetItemQueue(item, w.p.x + dx, y + dy, 1, 270, 0)
    for j = 1, block and 16 or 70 do
        n = j
        local keys = (focus and 16 or 0) + (leave and created and 8 or 0)
        for _ = 1, 8 do
            u:advance(keys, 0.125)
        end
    end
    assert(count <= 1, 'duplicate collection')
    total = total + 1
    return at,
        table.concat(
            {
                at or -1,
                w.p.lives,
                w.p.bombs,
                w.points,
                w.score,
                w.data.__THC_TEMP.ITEM_HAKUREI or 0,
                e:GetCommonDataDefaultEx(e.FLAN_CDNS, e.FLAN_CD_PLAYER_POWER, 0),
            },
            ','
        )
end
for i = 1, 4 do
    local function same(want, ...)
        local time, a = probe(i, 'boost', ...)
        local _, b = probe(i, 'legacy', ...)
        assert(a == b, 'old vs new ' .. a .. ' / ' .. b)
        assert((time ~= nil) == want, 'ship ' .. i .. ' ' .. tostring((...)) .. ' ' .. tostring(time))
        return time
    end
    for _, k in ipairs({ 'SCORE', 'POWER', 'POWER_BIG', 'POWER_FULL', 'SCORE_SMALL', 'BOMB', 'EXTEND' }) do
        same(true, k, 127, 150, 195, false, false)
        same(false, k, 128, 150, 195, false, false)
        same(true, k, 127, 155, 23, false, true)
        same(true, k, 356, 47.9, 0, true)
        same(false, k, 356, 48, 0, true)
        same(false, k, 356, 42, 0, false)
        same(true, k, 356, 21.9, 0, false)
        same(false, k, 356, 22, 0, false)
    end
    assert(not probe(i, 'standard', 'SCORE', 127, 150, 195, false))
    assert(not probe(i, 'standard', 'SCORE', 356, 42, 0, true))
    same(true, 'SCORE', 127, 150, 195, false, false, true)
    for _, block in ipairs({ 'freeze', 'miss', 'respawn' }) do
        assert(not probe(i, 'boost', 'SCORE', 127, 105, 15, true, false, false, block))
    end
    for _, k in ipairs({ 'HAKUREI', 'SCORE_STAR' }) do
        for _, y in ipairs({ 127, 360 }) do
            for _, low in ipairs({ true, false }) do
                local t, a = probe(i, 'boost', k, y, 38, 0, low)
                local t0, b = probe(i, 'standard', k, y, 38, 0, low)
                assert(t and t > 20 and t == t0 and a == b, k .. ' ' .. a .. ' vs ' .. b)
            end
        end
    end
end
print(
    'PASS',
    total,
    'collection trials across four ships including score, power, bomb, lives, Hakurei, star and protected states'
)
