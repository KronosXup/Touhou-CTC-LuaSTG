-- Optional SCC scripts use a separate namespace and a disposable practice world.
local B = require('bridge')
local lang = require('language')
local M = { pages = {} }

local function installed(file)
    local f = io.open(file, 'rb')
    if not f then
        return false
    end
    f:close()
    return true
end
if not installed('src/compiled/scc/index.lua') then
    return M
end

local data = require('compiled.scc.index')
local translations = lang.zh and installed('src/zh/scc.lua') and require('zh.scc') or {}
local japanese = require('fontdb')
M.version, M.cards = data.version, data.cards
for path, entry in pairs(require('compiled.scc.packages')) do
    assert(path:match('^script/thc/scc_%w+%.dnh$') and not B.units[path], path)
    B.units[path] = entry
end

-- Older Chinese builds may lack the Japanese glyphs used by the add-on.
local function cache(text, jp)
    local row = { {}, {}, {}, {}, {}, {}, {} }
    local width, prev = 0
    for c in text:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
        local glyph = jp and (japanese[16][c] or japanese[c]) or lang.glyph(c, 16)
        for j = 1, 7 do
            row[j][#row[j] + 1] = glyph[j]
        end
        local page = glyph[1]
        if jp and page >= 0 then
            row[1][#row[1]] = page + 9
        end
        if prev then
            width = width - prev[6] - 2
        end
        if page == -1 and prev and prev[1] ~= -1 then
            width = width + 4
        end
        width, prev = width + glyph[4], glyph
    end
    return row, width
end

if lang.zh then
    for i = 1, 3 do
        M.pages[9 + i] = 'lib/thccl/image/font/sjis16_' .. i .. '.png'
    end
end
for _, card in ipairs(M.cards) do
    local translated = translations[card.number]
    if translated then
        card.title = translated.title
    end
    card.bitmap, card.width = cache(card.title, lang.zh and not translated)
    if translated and lang.title then
        lang.title(card.bitmap)
    end
    card.description = translated and translated.description
        or ((M.version == '1.00') == lang.zh and data.description or '')
    card.key = 'SCC.' .. M.version .. '.' .. card.number
    -- SCC's roster contains two teams. CTC's last boss has index 27.
    card.actors = card.actor == 21 and { 20, 21 }
        or card.actor == 25 and { 24, 22 }
        or { card.actor > 25 and card.actor - 1 or card.actor }
end

local function stats(selection, card)
    local row = selection[card.key]
    if type(row) == 'table' then
        for i = 1, 3 do
            if type(row[i]) ~= 'number' or row[i] < 0 then
                return 0, 0, 0
            end
        end
        return row[1], row[2], row[3]
    end
    return 0, 0, 0
end

function M.open(p, selection, restore)
    local total = #M.cards
    local stage =
        { label = 'SCC', single = 'Another Last Word', open = total, total = total, got = 0, groups = {} }
    stage.previousCard, stage.previousRank = p.card, p.rank
    p.scc, p.card, p.rank, p.depth, p.slide = stage, 1, 1, 2, 0
    for i, card in ipairs(M.cards) do
        local tried, got, score = stats(selection, card)
        local row = { scc = card, level = card.level, open = true, tried = tried, got = got, score = score }
        stage.groups[i] = { script = card.path, actor = card.actors[1], open = 1, slots = { row } }
        if got > 0 then
            stage.got = stage.got + 1
        end
        if restore == card then
            p.card = i
        end
    end
end

function M.stage(w, card)
    local s = w.stage
    if w.jp201 then
        s.__SetSlowKeyStateDelayLoop = function() end
    end
    -- Use one private slot in the temporary 400-entry FLAN arrays, irrespective
    -- of the SCC catalogue number. No base game ID or profile row is borrowed.
    local n = #s.SPELL_PRACTICE_ENEMY_LIST + 1
    local index = n - s.CL_TTH_SPELL_LASTWORD
    assert(n <= s.CL_SPELL_TOTAL)
    w.sccID = n - 1
    local t = w.storage.result
    t.CUTIN_SPELL_ID = w.sccID
    local previous = { stats(w.sccSelection, card) }
    for i, key in ipairs({
        s.CL_CD_SPELL_HISTORY_COUNT_TRY,
        s.CL_CD_SPELL_HISTORY_COUNT_GET,
        s.CL_CD_SPELL_HISTORY_HISCORE,
    }) do
        t[key] = s:CreateArray(s.CL_SPELL_TOTAL, 0)
        t[key][n] = previous[i]
    end
    local original, music, create = s.SpellPracticeInitialize, s.PlayMusicEx, s.CreateEnemyBossFromFile
    function s:CreateEnemyBossFromFile(path)
        -- R2 identifies the leading actor by the SCC number (notably #409).
        return create(self, path, -100, -100, 0, 0, M.version == '2.01' and card.number or 0)
    end
    function s:PlayMusicEx(track, ...)
        return music(self, track == 37 and card.music or track, ...)
    end
    function s:SpellPracticeInitialize()
        -- SCC starts without the ordinary practice graze bonus.
        if w.options.reference then
            w.graze = 0
        end
        -- FLAN consults the extra row while loading but still enumerates 388 entries.
        setmetatable(self.SPELL_PRACTICE_ENEMY_LIST, { __index = { [n] = card.path } })
        setmetatable(self.SPELL_PRACTICE_LEVEL_LIST, { __index = { [n] = card.level } })
        for _, list in ipairs({ self.LASTWORD_LOAD_LIST_GRAPHIC, self.LASTWORD_LOAD_LIST_GRAPHIC_BG }) do
            local resources = {}
            for _, actor in ipairs(card.actors) do
                resources = B.cat(resources, list[actor + 1])
            end
            list[index] = resources
        end
        original(self)
        w.loadingSCC = nil
        setmetatable(self.SPELL_PRACTICE_ENEMY_LIST, nil)
        setmetatable(self.SPELL_PRACTICE_LEVEL_LIST, nil)
        self.LASTWORD_LOAD_LIST_GRAPHIC[index], self.LASTWORD_LOAD_LIST_GRAPHIC_BG[index] = nil, nil
        for i, file in pairs(M.pages) do
            self.m_aszCLFontImageSjis16[i] = file
        end
        self.CL_TTHBASE_SPELL_NAME = self:AddTexTextHandleList({ card.bitmap }) - w.sccID
    end
end

function M.boss(e)
    local w = e.w
    local cutin, finish = e.PushCLCutInQueueEnemy, e.onFinalize
    e.m_bDrawSpellBGLight = not e:GetCommonDataDefaultEx(e.CL_CDNS_CONFIG, e.CL_CD_CONFIG_BGG_EFFECT, true)
    function e:PushCLCutInQueueEnemy(image)
        cutin(self, image, w.sccID)
    end
    function e:onFinalize(...)
        finish(self, ...)
        -- SCC ends on the boss. A separate file actor (Chen) must not keep Retry waiting.
        self:DeleteAllEnemyWithoutBoss()
        local t = w.data[self.CL_CDNS_RESULT]
        local n = w.sccID + 1
        local card = w.options.scc
        w.sccSelection[card.key] = {
            t[self.CL_CD_SPELL_HISTORY_COUNT_TRY][n],
            t[self.CL_CD_SPELL_HISTORY_COUNT_GET][n],
            t[self.CL_CD_SPELL_HISTORY_HISCORE][n],
        }
        w.dirty = true
    end
end
return M
