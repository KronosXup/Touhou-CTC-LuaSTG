-- The stage, spell and rank cursors never replace the original 0-based
-- spell ID. All four machines use the same 2.01 records for an ID.
local P = {}
local Key = require('keys')
local function cycle(i, d, n) return (i - 1 + d) % n + 1 end
local function index(t)
    local set = {}
    for _, i in ipairs(t or {}) do
        set[i] = true
    end
    return set
end

-- The 28 Last Words are in character table order. The two versions of
-- Reimu have different table entries, as do the two teams on 4 and 6.
local names = {
    flandre = 0,
    meirin = 1,
    sakuya = 2,
    remilia = 3,
    devil = 4,
    patchouli = 5,
    mokou = 6,
    kaguya = 7,
    reisen = 8,
    eirin = 9,
    tewia = 10,
    tewib = 10,
    lily = 11,
    medicine = 12,
    ayaa = 13,
    ayab = 13,
    komachi = 14,
    eiki = 15,
    mimaa = 16,
    mimab = 16,
    yukaa = 17,
    yukab = 17,
    shinki = 18,
    alice = 19,
    chenran = 21,
    yukari = 22,
    youmu = 23,
    yuyuko = 24,
    yuyukoyukari = 24,
    reimuw = 25,
    reimux = 25,
    suikaa = 26,
    suikab = 26,
    suikac = 26,
    reimu = 27,
}
local function stages(s)
    local result = {}
    local routes = { s.CL_TTH_SPELL_KOUMA, s.CL_TTH_SPELL_EIYA, s.CL_TTH_SPELL_KAEI, s.CL_TTH_SPELL_LOTUS }
    local function add(label, start, stop, route, single)
        result[#result + 1] = {
            label = label,
            first = start,
            stop = stop,
            route = route or 0,
            single = single,
            groups = {},
            got = 0,
            open = 0,
            total = stop - start,
        }
    end
    for n = 1, 3 do
        local offset = s['CL_TTH_SPELL_STAGE' .. n .. '_HALFWAY_1']
        local nextOffset = n == 3 and routes[2] - routes[1]
            or s['CL_TTH_SPELL_STAGE' .. (n + 1) .. '_HALFWAY_1']
        for r, base in ipairs(routes) do
            add(n .. string.char(64 + r), base + offset, base + nextOffset, r - 1)
        end
    end
    local base = s.CL_TTH_SPELL_YOUMU
    local five = base + s.CL_TTH_SPELL_STAGE5_HALFWAY_1
    local six = base + s.CL_TTH_SPELL_STAGE6_HALFWAY_1
    add('4', base, five)
    add('5', five, six)
    add('6', six, s.CL_TTH_SPELL_EXTRA)
    add('EX', s.CL_TTH_SPELL_EXTRA, s.CL_TTH_SPELL_PHANTASM, 0, 'Extra')
    add('PH', s.CL_TTH_SPELL_PHANTASM, s.CL_TTH_SPELL_LASTWORD, 0, 'Phantasm')
    add('LW', s.CL_TTH_SPELL_LASTWORD, #s.SPELL_PRACTICE_ENEMY_LIST, 0, 'Last Word')
    return result
end

local function lookup(t, id) return (t and t[id + 1]) or 0 end
function P.build(s, storage, remembered)
    local result = storage.result or {}
    local tries = result[s.CL_CD_SPELL_HISTORY_COUNT_TRY]
    local gets = result[s.CL_CD_SPELL_HISTORY_COUNT_GET]
    local scores = result[s.CL_CD_SPELL_HISTORY_HISCORE]
    local locked = index(s.MENU_LOCK_PRACTICE_SPELL_ALL2)
    local hidden = index(s.MENU_LOCK_PRACTICE_SPELL_ALL)
    local list = stages(s)
    local saved
    for stageIndex, st in ipairs(list) do
        local group
        for id = st.first, st.stop - 1 do
            local script = s.SPELL_PRACTICE_ENEMY_LIST[id + 1]
            assert(script, st.label .. ' ' .. id)
            local level = s.SPELL_PRACTICE_LEVEL_LIST[id + 1]
            if not group or script ~= group.script then
                local stem = script:lower():match('([^/\\]+)%.dnh$'):gsub('%d+s$', '')
                if not names[stem] then stem = stem:gsub('l$', '') end
                local actor = st.label == 'LW' and id - st.first or names[stem]
                group = { script = script, actor = assert(actor, script), stem = stem, slots = {}, open = 0 }
                st.groups[#st.groups + 1] = group
            end
            local row = {
                id = id,
                level = level,
                open = not locked[id] and not hidden[id],
                tried = lookup(tries, id),
                got = lookup(gets, id),
                score = lookup(scores, id),
            }
            local slot = st.single and 1 or level + 1
            assert(not group.slots[slot], script)
            group.slots[slot] = row
            if row.open then
                st.open = st.open + 1
                group.open = group.open + 1
                if remembered == id + 1 then
                    saved = { stage = stageIndex, card = #st.groups, rank = slot }
                end
            end
            if row.got > 0 then st.got = st.got + 1 end
        end
        st.boss = st.groups[#st.groups].actor
    end
    return list, saved
end

function P.current(p) return p.scc or p.stages[p.stage] end

local function selectRank(p)
    local st = P.current(p)
    local g = st.groups[p.card]
    p.rank = 1
    if not st.single then
        for d = 0, 3 do
            for _, slot in ipairs({ p.prefer + d, p.prefer - d }) do
                if g.slots[slot] and g.slots[slot].open then
                    p.rank = slot
                    return
                end
            end
        end
    end
end

local function firstOpen(list)
    for i, row in ipairs(list) do
        if row.open > 0 then return i end
    end
    return 1
end

function P.new(s, storage, ship, restore)
    local list, saved = P.build(s, storage, tonumber(storage.selection.spell))
    local stage = saved and saved.stage or firstOpen(list)
    local current = list[stage]
    local p = {
        stages = list,
        stage = stage,
        card = saved and saved.card or firstOpen(current.groups),
        ship = ship,
        age = 0,
        slide = 0,
        depth = 1,
        prefer = 2,
    }
    if saved then
        if not current.single then p.prefer = saved.rank end
        if restore then p.depth = current.single and 2 or 3 end
    end
    selectRank(p)
    return p
end

function P.row(p) return P.current(p).groups[p.card].slots[p.rank] end
function P.move(p, dir)
    local st = P.current(p)
    if p.depth == 1 then
        p.stage = cycle(p.stage, dir, #p.stages)
        p.card = firstOpen(P.current(p).groups)
        selectRank(p)
    elseif p.depth == 2 then
        p.card = cycle(p.card, dir, #st.groups)
        selectRank(p)
    else
        local slots = st.groups[p.card].slots
        local rank = p.rank
        for i = 1, 4 do
            rank = cycle(rank, dir, 4)
            if slots[rank] and slots[rank].open then
                if rank == p.rank then return false end
                p.rank = rank
                p.prefer = rank
                break
            end
        end
    end
    return true
end

function P.key(p, edges)
    local st = P.current(p)
    if Key.held(edges, Key.BACK_OR_QUIT) then
        if p.depth == 1 then return 'exit' end
        if p.scc then
            p.card, p.rank, p.scc = p.scc.previousCard, p.scc.previousRank, nil
        end
        p.depth = p.depth - 1
        p.slide = 0
        return 'back'
    end
    if Key.held(edges, Key.CONFIRM) then
        if p.depth == 1 then
            if st.open == 0 then return 'locked' end
        elseif not P.row(p) or not P.row(p).open then
            return 'locked'
        elseif st.single or p.depth == 3 then
            return 'play'
        end
        p.depth = p.depth + 1
        p.slide = 0
        return 'enter'
    end
    local horizontal, vertical = Key.axes(edges)
    if horizontal ~= 0 then
        p.ship = cycle(p.ship, horizontal, 4)
        p.shipAge = 0
        return 'move'
    elseif vertical ~= 0 and P.move(p, vertical) then
        return 'move'
    end
end

return P
