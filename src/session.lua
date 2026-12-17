-- One 60 Hz simulation, independent input and presentation intervals.
local W = require('world')
local Key = require('keys')
local B = require('bridge')
local Profile = require('profile')
local Feedback = require('feedback')
local Title = require('titlemenu')
local Replay = require('replay')
local ReplayMenu = require('replaymenu')
local RunMenu = require('runmenu')
local band, bor, bnot = bit.band, bit.bor, bit.bnot
local min, floor = math.min, math.floor
local Session = {}
Session.__index = Session
local held = Key.held

local function copyRequest(t)
    return {
        stage = t.STAGE,
        level = t.STAGE_LEVEL or 1,
        route = t.STAGE_SCENARIO or 0,
        spell = t.CUTIN_SPELL_ID or 0,
    }
end

function Session.new(options)
    local o = options or {}
    local storage, profile = o.storage
    if o.path then
        local loaded, state = Profile.load(o.path)
        storage = storage or loaded
        profile = state
    end
    storage = storage or {}
    storage.config = storage.config or {}
    storage.selection = storage.selection or {}
    if storage.result then storage.result.RESUME_ENABLE = nil end
    local self = setmetatable({
        storage = storage,
        opts = o,
        path = o.path,
        graphics = o.graphics,
        audio = o.audio,
        steps = 0,
        clock = 0,
        fraction = 0,
        pending = 0,
        last = 0,
        player = tonumber(o.player or storage.selection.player) or 1,
        opened = o.opened ~= false,
        scene = 'title',
        cursor = 1,
        dirty = false,
        blocked = 0,
        selectAge = 0,
        changeAge = 60,
        seed = o.seed or 4720921,
    }, Session)
    self.profile = profile
    self.saveIssue = profile and profile.lock
    self.replayDir = o.replayDir or Replay.directory(o.path)
    if self.player ~= floor(self.player) or self.player < 1 or self.player > 4 then self.player = 1 end
    self.cursor = self.player
    if o.stage ~= nil then
        self:enter(o)
    else
        self:enter()
    end
    return self
end

function Session:sound(name)
    if self.audio then self.audio.sound({ tick = self.clock, storage = self.storage }, name) end
end

function Session:save()
    if self.discardProgress then return false end
    if not self.path or not self.dirty then
        self.dirty = false
        return true
    end
    if self.profile and self.profile.lock then return false end

    local ok, saved = pcall(Profile.save, self.path, self.storage, self.profile)
    if not ok or not saved then
        self.saveIssue = (self.profile and self.profile.lock) or 'write'
        if not self.saveFailed then print('CTC progress save failed', self.saveIssue) end
        self.saveFailed = true
        return false
    end
    self.saveFailed, self.saveIssue, self.dirty = nil, nil, false
    return true
end

function Session:requestExit()
    if self.world and self.world.dirty then self.dirty = true end
    -- A prior write failure still needs a choice. A read-only session never writes.
    if not self.saveFailed then
        local locked = self.profile and self.profile.lock
        if not self.path or not self.dirty or locked or self:save() then
            self.exit = true
            return
        end
    end
    self.exitChoice = 1
    self:transition()
    self:sound('@cancel')
end

function Session:retrySave()
    if not self:save() then
        if self.exitChoice then self:sound('@cancel') end
        return false
    end
    if self.exitChoice then
        self.exitChoice, self.exit = nil, true
    end
    return true
end

local function cancelExit(self)
    self.exitChoice = nil
    self:transition()
    self:sound('@cancel')
end

function Session:exitInput(edges)
    if held(edges, Key.BACK_OR_QUIT) then return cancelExit(self) end
    if held(edges, Key.CONFIRM) then
        if self.exitChoice == 2 then
            -- Finalizers can mark the profile dirty again during GameExit.
            self.discardProgress = true
            self.exitChoice, self.exit = nil, true
        elseif self.profile and self.profile.lock then
            cancelExit(self)
        else
            self:retrySave()
        end
    elseif held(edges, Key.DIRECTIONS) then
        self.exitChoice = 3 - self.exitChoice
        self:sound('@select')
    end
end

function Session:close()
    ReplayMenu.release(self)
    self.replayMenu = nil
    self.recording = nil
    if self.world then
        local w = self.world
        B.final(w.stage)
        B.final(w.player)
        if w.dirty then self.dirty = true end
        self.world = nil
    end
    if self.audio then self.audio.reset() end
    self:save()
end

function Session:transition()
    -- Held actions belong to the outgoing page.
    self.blocked = band(self.last, Key.TRANSITION)
    self.pending = 0
    self.fraction = 0
    self.chord = nil
    self.changed = true
    self.repeatKey = 0
    self.repeatDelay = 0
end

function Session:enter(request)
    self:close()
    local r = request or {}
    self.scene = r.stage ~= nil and 'play' or 'title'
    self.changed = true
    self.pending = 0
    self.cursor = 1
    self.selection = nil
    self.titleConfirm = nil
    self.spells = nil
    self.returnPractice = nil
    self.seed = B.nextSeed(self.seed)
    self.storage.selection.player = self.player
    self.dirty = true
    if self.storage.result then self.storage.result.RESUME_ENABLE = nil end
    self.request = { stage = r.stage, level = r.level or 1, route = r.route or 0, spell = r.spell or 0 }
    if self.scene == 'play' then
        self.recording = Replay.begin(self.request, self.player, self.seed, self.storage.config)
    end
    local w = W.new({
        audio = self.audio,
        graphics = self.graphics,
        player = self.player,
        storage = self.storage,
        stage = r.stage,
        level = r.level,
        route = r.route,
        spell = r.spell,
        testing = self.opts.testing,
        seed = self.seed,
        trace = self.opts.trace,
    })
    self.world = w
    if self.scene == 'play' then
        if r.stage == 7 then
            self.request.level = w.stage.SPELL_PRACTICE_LEVEL_LIST[(r.spell or 0) + 1]
            ReplayMenu.spellResult(w.stage)
        end
        self:save()
    end
end

function Session:pause()
    if self.scene ~= 'play' then return end
    self.scene = 'pause'
    self.cursor = 1
    self.pending = 0
    self.world.feedback = nil
    if self.audio then self.audio.pause(true) end
end

function Session:unpause()
    self.scene = 'play'
    self.pending = 0
    if self.audio then self.audio.pause(false) end
end

function Session:reset()
    self.fraction = 0
    self.pending = 0
    self.last = 0
    self.chord = nil
    self.titleConfirm = nil
end

function Session:menu(edges)
    local paused = self.scene == 'pause'
    if paused and held(edges, Key.BACK) then
        self:unpause()
        self:sound('@cancel')
        return
    end
    if held(edges, Key.RETRY) then return self:enter(self.request) end
    if held(edges, paused and Key.QUIT or Key.BACK_OR_QUIT) then return self:enter() end
    if not held(edges, Key.CONFIRM) then return RunMenu.move(self, edges) end

    local action = RunMenu.rows(self)[self.cursor].action
    if action == 'save' then return ReplayMenu.openSave(self) end
    if action == 'resume' then
        self:unpause()
    elseif action == 'continue' then
        if self.world:revive() then
            self.recording = nil
            self:unpause()
        else
            self:enter(self.request)
        end
    elseif action == 'title' then
        self:enter()
    elseif action == 'retry' then
        self:enter(self.request)
    end
    self:sound('@accept')
end

-- Require a Z release on the first line and the stage result. Ctrl still skips.
local releaseTicks = 8
function Session.dialogInput(w, keys, pushed)
    local d = w.dialog
    if not d or not d.line or held(keys, Key.SKIP) then return keys, pushed end
    -- The 99 event reaches step 1 one line before the score panel appears.
    local result = d.eventStep == 1 and d.path:sub(-6) == '99.dnh'
    if d.confirmResult ~= result then
        d.confirmResult = result
        d.confirmQuiet = 0
    end
    if d.confirmQuiet >= releaseTicks then return keys, pushed end
    if not held(keys, Key.CONFIRM) then
        if not result or w.stage.m_nTTHStageResultStage >= 0 then d.confirmQuiet = d.confirmQuiet + 1 end
        return keys, pushed
    end
    d.confirmQuiet = 0
    -- Leave a continuous hold intact. A new edge during the guard
    -- must be suppressed in both the sampled and the latched masks.
    if not held(w.keys, Key.CONFIRM) then keys = band(keys, bnot(Key.CONFIRM)) end
    return keys, band(pushed or 0, bnot(Key.CONFIRM))
end

local function finishRun(self, w)
    if w.ended == 'lost' then
        self.scene = 'lost'
        self.lostAt = self.clock
        self.cursor = 1
        self.pending = 0
        if self.audio then self.audio.pause(true) end
    elseif w.ended == 'clear' and self.request.stage ~= 7 and RunMenu.canSave(self) then
        self.scene = 'cleared'
        self.cursor = 1
        self.clearQuiet = 0
        self:save()
        self:transition()
        if self.audio then self.audio.pause(true) end
    else
        local result = self.storage.result or {}
        if result.RESUME_ENABLE == 1 then
            self:enter(copyRequest(result))
        else
            local practice = self.request.stage == 7 and w.stage.m_nSpellPracticeRetryTime >= 0
            self:enter()
            self.returnPractice = practice
        end
    end
end

function Session:logic(keys, pushed)
    local w = self.world
    local s = w.stage
    if self.scene == 'title' then
        keys, pushed = Title.beforeTick(self, keys, pushed)
    end
    -- Replays store inputs after the dialogue guard.
    if self.scene == 'play' and w.dialog then
        keys, pushed = Session.dialogInput(w, keys, pushed)
    end
    local t = self.recording
    if t and not t.sealed then Replay.push(t, w, keys, pushed) end
    w:step(band(keys, Key.GAMEPLAY), true, pushed)
    if t and not t.sealed then
        Replay.mark(t, w)
        if self.request.stage == 7 and s.m_nSpellPracticeRetryTime >= 0 and Replay.prepare(t, w) then
            -- A long wait at Retry is not part of the performance.
            t.sealed = true
        end
    end
    self.steps = self.steps + 1
    if self.audio then self.audio.tick(w) end
    if self.scene == 'title' then Title.afterTick(self) end
    if w.dirty then
        self.dirty = true
        w.dirty = nil
        if not w.ended then self:save() end
    end
    if w.ended then finishRun(self, w) end
end

local function repeatDirections(self, keys, edges, span)
    self.selectAge = self.selectAge + span
    self.changeAge = self.changeAge + span
    local direction = band(keys, Key.DIRECTIONS)
    if direction ~= self.repeatKey then
        self.repeatKey, self.repeatDelay = direction, 21
    elseif direction ~= 0 then
        self.repeatDelay = self.repeatDelay - span
        if self.repeatDelay <= 0 then
            self.repeatDelay = 5
            return bor(edges, direction)
        end
    end
    return edges
end

local function menuInput(self, keys, physical, edges, span)
    local scene = self.scene
    if scene == 'select' or scene == 'practice' or scene == 'replay' then
        edges = repeatDirections(self, keys, edges, span)
        if scene == 'select' then return Title.selectInput(self, edges) end
        if scene == 'practice' then return Title.practiceInput(self, edges, span) end
        return ReplayMenu.input(self, edges)
    end
    if scene == 'cleared' and self.clearQuiet then
        -- A held Z is blocked by transition(), but still resets the release timer.
        if held(physical, Key.CONFIRM) then
            self.clearQuiet = 0
            edges = band(edges, bnot(Key.CONFIRM))
        elseif held(edges, Key.DIRECTIONS) or self.clearQuiet + span >= releaseTicks then
            self.clearQuiet = nil
        else
            self.clearQuiet = self.clearQuiet + span
        end
    end
    self:menu(edges)
end

-- Movement uses every sample. Short presses survive until the next 60 Hz tick.
local function simulate(self, keys, edges, span)
    if self.scene == 'play' and held(edges, Key.BOMB_OR_USER) then self.chord = band(keys, Key.MOVEMENT) end
    self.pending = bor(self.pending, band(edges, Key.GAMEPLAY))
    local dt = span / (1 + (self.world.slow or 0))
    if
        self.scene == 'play'
        and self.fraction + dt < 1 - 1e-8
        and held(edges, Key.ACTIONS)
        and not self.opts.noFeedback
    then
        Feedback.sample(self.world, keys, band(self.pending, Key.ACTIONS))
    end
    while dt > 1e-8 do
        local part = min(dt, 1 - self.fraction)
        if self.scene == 'play' then self.world:playerInput(keys, part) end
        if self.world.feedback then self.world.feedback.elapsed = self.world.feedback.elapsed + part end
        self.fraction = self.fraction + part
        dt = dt - part
        if self.fraction >= 1 - 1e-8 then
            self.fraction = 0
            local pushed = self.pending
            local sample = bor(keys, pushed)
            self.pending = 0
            if self.chord ~= nil then
                if held(sample, Key.BOMB_OR_USER) then
                    sample = bor(band(sample, bnot(Key.MOVEMENT)), self.chord)
                end
                self.chord = nil
            end
            local w = self.world
            self:logic(sample, pushed)
            if w ~= self.world or w.ended or self.scene == 'practice' then break end
        end
    end
end

function Session:advance(keys, span)
    local physical = keys
    self.blocked = band(keys, self.blocked or 0)
    keys = band(keys, bnot(self.blocked))
    local edges = band(keys, bnot(self.last))
    self.last = keys
    self.clock = self.clock + span

    if self.exit then return end
    if self.exitChoice then return self:exitInput(edges) end
    if self.playback then return ReplayMenu.playbackInput(self, keys, edges, span) end

    if self.scene == 'title' then
        keys, edges = Title.input(self, keys, edges)
        if not keys then return end
    elseif self.scene == 'play' then
        if held(edges, Key.PAUSE) then return self:pause() end
        if held(edges, Key.QUIT) then return self:enter() end
        if held(edges, Key.RETRY) then return self:enter(self.request) end
        if
            held(edges, Key.CONFIRM)
            and self.recording
            and self.recording.sealed
            and self.world.stage.m_nSpellPracticeMenuRetry == 2
        then
            return ReplayMenu.openSave(self)
        end
    else
        return menuInput(self, keys, physical, edges, span)
    end
    simulate(self, keys, edges, span)
end

return Session
