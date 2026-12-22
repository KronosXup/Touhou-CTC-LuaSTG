-- Save and playback share a 25-row slot list. The title coroutine stays
-- parked at Replay while another, disposable world runs the recording.
local R = require('replay')
local Name = require('replayname')
local W = require('world')
local Key = require('keys')
local RunMenu = require('runmenu')
local B = require('bridge')
local held, dir = Key.held, Key.direction
local M = {}
local function cycle(index, delta, n) return (index - 1 + delta) % n + 1 end
local function accept(u) u:sound('@accept') end
local function back(u) u:sound('@cancel') end
local function move(u) u:sound('@select') end
-- The 2.01 script expects 1 for retry, 0 for leaving. Convert at the
-- menu boundary so the cursor animation and movement both use display rows.
local function retryRow(index)
    if index < 2 then return 1 - index end
    return index
end

function M.spellResult(s, noReplay)
    local source = s.m_aCLTTCValue
    local base = s.CL_TTHBASE_BOOLEAN_YESNO
    local labels = { source[base + 2], source[base + 1] }
    if not noReplay then
        local save = s:CreateTexText32Cache('Save Replay')
        labels[3] = source[save + 1]
    end
    local rows = s:AddTexTextHandleList(labels)
    local draw, moveCursor, key = s.__DrawMenu, s.MoveMenuCursorTHC, s.GetKeyStateEx
    s.m_nSpellPracticeMenuRetry = 1
    s.GetKeyStateEx = function(e, k)
        if k == e.VK_SHOT and e.m_nSpellPracticeRetryTime >= 0 then
            -- The script polls Z before drawing Retry for the first time.
            -- A shot on that tick or held over from the fight cannot confirm.
            if e.m_nSpellPracticeRetryTime == e.m_nFlanCount then return e.KEY_FREE end
            return e:GetKeyState(k)
        end
        return key(e, k)
    end
    s.MoveMenuCursorTHC = function(e, cursor, count, locks)
        if count ~= 2 or e.m_nSpellPracticeRetryTime < 0 then return moveCursor(e, cursor, count, locks) end
        -- Simultaneous Z and direction confirm the currently visible row.
        if e:GetKeyState(e.VK_SHOT) == e.KEY_PUSH then return cursor end
        return retryRow(moveCursor(e, retryRow(cursor), #labels, locks))
    end
    s.__DrawMenu = function(e, id, x, y, bx, by, dx, dy, dk, k, start, desc, count, cursor, ...)
        if start == base and e.m_nSpellPracticeRetryTime >= 0 then
            start, count, cursor = rows, #labels, retryRow(cursor)
        end
        return draw(e, id, x, y, bx, by, dx, dy, dk, k, start, desc, count, cursor, ...)
    end
end

local function page(u, id)
    u.replayMenu.page = id
    u:transition()
end

local function slots(u)
    if not R.prepare(u.recording, u.world) then return false end
    u.replayMenu.rows = R.list(u.replayDir)
    page(u, 'slots')
    return true
end

function M.openSave(u)
    if not RunMenu.canSave(u) then
        back(u)
        return
    end
    u.replayMenu = { origin = u.scene, slot = 1, yes = false, name = R.lastName(u.storage) }
    u.replayMenu.toCards = u.scene == 'pause' and u.request.stage == 7
    if u.scene == 'play' and u.audio then u.audio.pause(true) end
    u.scene = 'replay'
    if u.replayMenu.origin == 'pause' then
        page(u, 'confirm')
    else
        slots(u)
    end
    accept(u)
end

function M.browse(u)
    u.replayMenu = { slot = 1, rows = R.list(u.replayDir) }
    u.scene = 'replay'
    page(u, 'browse')
    accept(u)
end

function M.release(u)
    if not u.playback then return end
    B.final(u.world.stage)
    B.final(u.world.player)
    u.world, u.playback = u.playback.title, nil
    if u.audio then u.audio.reset() end
end

local function returnToList(u)
    M.release(u)
    u.scene = 'replay'
    u.replayMenu.tape = nil
    page(u, 'browse')
    if u.audio and u.world.music ~= 0 then u.audio.music(u.world, u.world.music) end
    back(u)
end

local function play(u)
    local m = u.replayMenu
    local tape = m.tape
    local target = tape.marks[m.stage].frame
    local opts = R.options(tape, u.storage.config, u.opts.testing)
    M.release(u)
    if u.audio then u.audio.reset() end
    if target == 1 then
        opts.graphics, opts.audio = u.graphics, u.audio
    end
    local title = u.world
    u.world = W.new(opts)
    u.playback = { title = title, tape = tape, target = target }
    u.scene = target == 1 and 'play' or 'seek'
    u:transition()
end

local function finish(u, outcome)
    u.scene = 'replayEnd'
    u.cursor = 1
    u.playback.outcome = outcome
    if u.audio then u.audio.pause(true) end
    u:transition()
end

local function advanceReplay(u, keys, span)
    local w = u.world
    local speed = held(keys, Key.SKIP) and 4 or 1
    u.fraction = u.fraction + span * speed / (1 + (w.slow or 0))
    while u.fraction >= 1 - 1e-8 do
        u.fraction = u.fraction - 1
        local result = R.step(u.playback.tape, w)
        if u.audio then u.audio.tick(w) end
        if result then return finish(u, result) end
    end
end

-- Rebuild the stage from the start. Bound each batch so X can cancel.
local function seek(u)
    local p, w = u.playback, u.world
    local stop = os.clock() + 0.009
    for i = 1, 480 do
        local result = R.step(p.tape, w)
        if result then return finish(u, result) end
        if w.tick >= p.target - 1 then
            w.graphics, w.audio = u.graphics, u.audio
            if w.audio and w.music ~= 0 then w.audio.music(w, w.music) end
            u.scene = 'play'
            u:transition()
            return
        end
        if i % 10 == 0 and os.clock() >= stop then return end
    end
end

function M.playbackInput(u, keys, edges, span)
    if held(edges, Key.QUIT) then return returnToList(u) end
    if held(edges, Key.RETRY) then return play(u) end
    if u.scene == 'play' then
        if held(edges, Key.PAUSE) then return u:pause() end
        return advanceReplay(u, keys, span)
    end
    if u.scene == 'seek' then
        if held(edges, Key.BACK) then return returnToList(u) end
        return seek(u)
    end
    if held(edges, Key.BACK) then
        if u.scene ~= 'pause' then return returnToList(u) end
        u:unpause()
        back(u)
    elseif held(edges, Key.CONFIRM) then
        local action = RunMenu.rows(u)[u.cursor].action
        if action == 'resume' then
            u:unpause()
            accept(u)
        elseif action == 'list' then
            returnToList(u)
        elseif action == 'replay' then
            play(u)
        end
    else
        RunMenu.move(u, edges)
    end
end

local function erase(u, m)
    if #m.name > 0 then
        m.name = m.name:sub(1, -2)
    else
        page(u, 'slots')
    end
    back(u)
end

local function commitName(u, m)
    local row = R.save(u.replayDir, m.slot, m.name, u.recording)
    if not row then
        m.error, m.failed = 'save', true
        back(u)
        return
    end
    m.rows[m.slot], m.failed = row, nil
    u.storage.selection.replayName = m.name
    u.dirty = true
    u:save()
    page(u, 'slots')
    accept(u)
end

local function keyboard(u, m, edges)
    if held(edges, Key.BACK) then return erase(u, m) end
    if held(edges, Key.CONFIRM) then
        local key = Name.key(m.x, m.y)
        if key == 'finish' then return commitName(u, m) end
        if key == 'backspace' then return erase(u, m) end
        if #m.name >= Name.limit then return back(u) end
        m.name = m.name .. key
        if #m.name == Name.limit then
            m.x, m.y = Name.columns, Name.rows
        end
        accept(u)
    elseif held(edges, Key.DIRECTIONS) then
        m.x = cycle(m.x, dir(edges, Key.LEFT, Key.RIGHT), Name.columns)
        m.y = cycle(m.y, dir(edges, Key.UP, Key.DOWN), Name.rows)
        move(u)
    end
end

local function cancelSave(u)
    u.scene = u.replayMenu.origin
    if u.scene == 'play' and u.audio then u.audio.pause(false) end
    u.replayMenu = nil
    u:transition()
    back(u)
end

local function leaveSlots(u, m)
    if m.origin then
        -- After a write error the run is still recoverable, even from Pause.
        if m.failed or m.origin ~= 'pause' then return cancelSave(u) end
        u:transition()
        u:enter(nil, m.toCards)
    else
        u.scene = 'title'
        u.replayMenu = nil
        u.world.keys, u.world.oldkeys = 0, 0
        u:transition()
    end
    back(u)
end

local function chooseSlot(u, m)
    if m.origin then
        if #m.name > 0 then
            m.x, m.y = Name.columns, Name.rows
        else
            m.x, m.y = 1, 1
        end
        page(u, 'name')
    else
        if not m.rows[m.slot] then return back(u) end
        m.tape = R.load(u.replayDir, m.slot, true)
        if not m.tape then
            m.error = 'load'
            return back(u)
        end
        m.stage = 1
        page(u, 'stage')
    end
    accept(u)
end

function M.input(u, edges)
    local m = u.replayMenu
    local cancel = held(edges, Key.BACK_OR_QUIT)
    local confirm = held(edges, Key.CONFIRM)
    if m.error then
        if cancel or confirm then
            m.error = nil
            back(u)
        end
    elseif m.page == 'confirm' then
        if cancel or confirm and not m.yes then
            cancelSave(u)
        elseif confirm then
            if not slots(u) then return cancelSave(u) end
            accept(u)
        elseif held(edges, Key.DIRECTIONS) then
            m.yes = not m.yes
            move(u)
        end
    elseif m.page == 'name' then
        keyboard(u, m, edges)
    elseif m.page == 'stage' then
        if cancel then
            m.tape = nil
            page(u, 'browse')
            back(u)
        elseif confirm then
            play(u)
        elseif held(edges, Key.DIRECTIONS) then
            m.stage = cycle(m.stage, dir(edges, Key.PREVIOUS, Key.NEXT), #m.tape.marks)
            move(u)
        end
    elseif cancel then
        leaveSlots(u, m)
    elseif confirm then
        chooseSlot(u, m)
    elseif held(edges, Key.VERTICAL) then
        m.slot = cycle(m.slot, dir(edges, Key.UP, Key.DOWN), R.slots)
        move(u)
    end
end

return M
