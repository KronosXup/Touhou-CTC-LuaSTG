-- Keep the original title suspended while choosing a ship or a spell.
local Key = require('keys')
local Practice = require('spellmenu')
local SCC = require('scc')
local ReplayMenu = require('replaymenu')
local zh = require('language').zh
local band, bor, bnot = bit.band, bit.bor, bit.bnot
local held = Key.held
local M = {}

local function unlock(s)
    if s.m_nFlanLoadResourcePercentage ~= -1 or s:GetPhase() < 1 then return end
    if not s.opened then
        -- Change menu availability only. Capture counts come from the profile.
        s.opened = true
        s.MENU_LOCK_MAIN, s.MENU_LOCK_LEVEL_EX = {}, {}
        s.MENU_LOCK_STAGE, s.MENU_LOCK_MUSIC = {}, {}
        s.MENU_LOCK_PRACTICE = {}
        s.MENU_LOCK_PRACTICE_SPELL_ALL, s.MENU_LOCK_PRACTICE_SPELL_ALL2 = {}, {}
        s.m_anMenuSpellRelease = {}
        for i = 1, s.CL_SPELL_TOTAL do
            s.m_anMenuSpellRelease[i] = s.CL_SPELL_HISTORY_RELEASE_LEVEL_COMMENT
        end
        local phase = s.GosubPhase
        s.GosubPhase = function(e, id)
            if
                id == e.MENU_PHASE_LAUNCH
                and e:GetPhase() == e.MENU_PHASE_LEVEL
                and held(e.w.keys, Key.USER)
            then
                id = e.MENU_PHASE_SCENARIO
            end
            if id == e.MENU_PHASE_SCENARIO then e.MENU_LOCK_SCENARIO = {} end
            return phase(e, id)
        end
    end
    if #s.MENU_LOCK_LEVEL > 0 then s.MENU_LOCK_LEVEL = {} end
end

local function installReplay(s)
    if s.replayRow or s:GetPhase() ~= s.MENU_PHASE_MAIN or s.m_bMenuFirstFadeIn then return end
    local row = 3
    local function insert(base, item)
        local labels = {}
        for i = 1, s.MENU_SIZE_MAIN do
            labels[i] = s.m_aCLTTCValue[base + i]
        end
        table.insert(labels, row + 1, s.m_aCLTTCValue[item + 1])
        return s:AddTexTextHandleList(labels)
    end
    s.CL_TTHBASE_MENU_MAIN = insert(s.CL_TTHBASE_MENU_MAIN, s:CreateTexText48Cache('Replay'))
    s.CL_TTHBASE_DESCRIPTION_MAIN = insert(
        s.CL_TTHBASE_DESCRIPTION_MAIN,
        s:CreateTexText16Cache(
            zh and '观看保存的游戏回放' or '保存したリプレイを再生します。'
        )
    )
    s.MENU_SIZE_MAIN = s.MENU_SIZE_MAIN + 1
    s.replayRow = row

    -- The extra row shifts the cursor but the script still uses its original phase IDs.
    local phase, draw = s.GosubPhase, s.__DrawMenu
    s.GosubPhase = function(e, id)
        if e:GetPhase() == e.MENU_PHASE_MAIN and id > e.MENU_PHASE_LEVEL + row then id = id - 1 end
        return phase(e, id)
    end
    s.__DrawMenu = function(e, id, x, y, bx, by, ...)
        if id == e.MENU_PHASE_MAIN then by = by - y end
        return draw(e, id, x, y, bx, by, ...)
    end
end

local function locked(list, index)
    for i = 1, #list do
        if list[i] == index then return true end
    end
    return false
end

local function modeFor(stage)
    if stage == -1 then return 'story' end
    if stage == 7 then return 'spell' end
    if stage >= 10 then return 'extra' end
    return 'stage'
end

local function selection(s, phase, player)
    if phase == s.MENU_PHASE_LEVEL_EX then
        local id = s.m_nMenuCursorLevelEx
        if locked(s.MENU_LOCK_LEVEL_EX, id) then return end
        return { mode = 'extra', stage = id + 10, level = id, route = 0, spell = 0, routeFixed = true }
    end
    local fixed = phase == s.MENU_PHASE_SCENARIO
    if not fixed and phase ~= s.MENU_PHASE_LEVEL then return end
    local level = s.m_nMenuCursorLevel
    if locked(s.MENU_LOCK_LEVEL, level) then return end
    if fixed and locked(s.MENU_LOCK_SCENARIO, s.m_nMenuCursorScenario) then return end
    local stage = s.m_bMenuPractice and s.m_nMenuCursorStage or -1
    return {
        mode = modeFor(stage),
        stage = stage,
        level = level,
        spell = 0,
        routeFixed = fixed,
        route = fixed and s.m_nMenuCursorScenario or player - 1,
    }
end

local function openPractice(u, restore)
    -- The picker parks the title script between LoadMusic and PlayMusic.
    local w = u.world
    if u.audio and w.music == 0 and w.nextMusic then u.audio.music(w, w.nextMusic, true) end
    u.spells = Practice.new(u.world.stage, u.storage, u.player, restore)
    if restore and u.lastSCC then
        local p, origin = u.spells, u.sccOrigin
        if origin then p.stage, p.card, p.rank = origin.stage, origin.card, origin.rank end
        SCC.open(p, u.storage.selection, u.lastSCC)
    end
    u.scene = 'practice'
    u:transition()
    if not restore then u:sound('@accept') end
end

function M.practiceInput(u, edges, span)
    local p = u.spells
    p.age, p.slide = p.age + span, p.slide + span
    p.shipAge = (p.shipAge or 30) + span
    if SCC.cards and p.depth == 1 and held(edges, Key.USER) and not held(edges, Key.BACK_OR_QUIT) then
        u.sccOrigin = {stage=p.stage, card=p.card, rank=p.rank}
        SCC.open(p, u.storage.selection, u.lastSCC)
        u:transition()
        return u:sound('@accept')
    end
    local action = Practice.key(p, edges)
    if not action then return end
    if action == 'move' then return u:sound('@select') end
    if action == 'locked' then return u:sound('@cancel') end
    u:transition()
    if action == 'exit' then
        u.scene, u.spells = 'title', nil
        u.world.keys, u.world.oldkeys = 0, 0
    elseif action == 'play' then
        local card = Practice.row(p)
        u.player = p.ship
        if not card.scc then u.world.stage:SetResumeSpell(card.id) end
        u:enter({ stage = 7, route = Practice.current(p).route, level = card.level, spell = card.id, scc = card.scc })
    end
    u:sound((action == 'back' or action == 'exit') and '@cancel' or '@accept')
end

function M.selectInput(u, edges)
    local request = u.selection
    if held(edges, Key.BACK_OR_QUIT) then
        u.scene, u.cursor, u.selection = 'title', 1, nil
        u:transition()
        u.world.keys, u.world.oldkeys = 0, 0
        u:sound('@cancel')
    elseif held(edges, Key.CONFIRM) then
        u.player = u.cursor
        local s = u.world.stage
        if request.stage == 7 then
            s:SetResumeSpell(request.spell)
        else
            s:SetResume(request.route, request.stage, request.level, request.mode == 'stage')
        end
        u:transition()
        u:enter(request)
        u:sound('@accept')
    else
        local step = Key.direction(edges, Key.PREVIOUS, Key.NEXT)
        if step == 0 then return end
        u.lastCursor = u.cursor
        u.cursor = (u.cursor - 1 + step) % 4 + 1
        u.changeAge = 0
        if not request.routeFixed then request.route = u.cursor - 1 end
        u:sound('@select')
    end
end

-- Return the keys for the script, or nil when a desktop menu handled the input.
function M.input(u, keys, edges)
    local s = u.world.stage
    local phase = s:GetPhase()
    if held(edges, Key.PAUSE_OR_QUIT) then
        if phase == s.MENU_PHASE_MAIN or phase == s.PROGRESS_PHASE or phase == 0 then
            u:requestExit()
            return
        end
        edges = bor(edges, Key.CANCEL)
    end
    local chooseRoute = u.opened and phase == s.MENU_PHASE_LEVEL and held(edges, Key.USER)
    if held(edges, Key.CONFIRM) and not chooseRoute then
        if phase == s.MENU_PHASE_MAIN and s.m_nMenuCursorMain == s.replayRow then
            ReplayMenu.browse(u)
            return
        end
        if
            phase == s.MENU_PHASE_PRACTICE
            and s.m_nMenuCursorPractice == s.CL_TTH_MENU_PRACTICE_SPELL
            and not locked(s.MENU_LOCK_PRACTICE, s.m_nMenuCursorPractice)
        then
            openPractice(u, false)
            return
        end
        local request = selection(s, phase, u.player)
        if request then
            u.scene, u.selection = 'select', request
            u.cursor, u.lastCursor = u.player, u.player
            u.selectAge, u.changeAge = 0, 60
            u:transition()
            u:sound('@accept')
            return
        end
    end
    -- The original script repeats directions. Z, X and C require a new press.
    return bor(band(keys, bnot(Key.ACTIONS)), band(edges, Key.ACTIONS)), edges
end

function M.beforeTick(u, keys, pushed)
    local s = u.world.stage
    local phase = s:GetPhase()
    -- Carry one early Z through the loading screen and logo.
    if s.m_bMenuFirstFadeIn and (phase == s.PROGRESS_PHASE or phase == 0) then
        if held(keys, Key.CONFIRM) then u.titleConfirm = true end
        if held(keys, Key.CANCEL) then u.titleConfirm = nil end
        keys = band(keys, bnot(Key.CONFIRM))
    elseif u.titleConfirm then
        u.titleConfirm = nil
        if phase == s.MENU_PHASE_MAIN and not held(keys, Key.CANCEL) then
            keys, pushed = bor(keys, Key.CONFIRM), bor(pushed or 0, Key.CONFIRM)
        end
    end
    if u.opened and phase == s.MENU_PHASE_LEVEL and held(keys, Key.USER) then
        keys = bor(keys, Key.CONFIRM)
    end
    return keys, pushed
end

function M.afterTick(u)
    local s = u.world.stage
    if u.opened then unlock(s) end
    installReplay(s)
    if u.returnPractice and s:GetPhase() == s.MENU_PHASE_MAIN then
        u.returnPractice = nil
        s.m_nMenuCursorMain = s.CL_TTH_MENU_MAIN_PRACTICE
        openPractice(u, true)
    end
end

return M
