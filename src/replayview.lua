local G, T = require('gfx'), require('text')
local lang = require('language')
local R, Name = require('replay'), require('replayname')
local zh = lang.zh
local gold, white, dull, grey = 0xfff261, 0xfffcff, 0xb4acbc, 0x8a819b
local levels = { 'Easy', 'Normal', 'Hard', 'Lunatic' }
local bg = 'script/thc/image/system/logobg.png'
local V = {}
local function ascii(str, x, y, dx, color, alpha)
    for i = 1, #str do
        local ch = str:sub(i, i)
        if ch ~= ' ' then T.ui(ch, x, y, 16, 0, alpha or 255, color) end
        x = x + dx
    end
end

local function centered(str, x, y, pt, c, a)
    local first = str:match('^[%z\1-\127\194-\244][\128-\191]*')
    local gap = pt == 16 and -1 or -2
    T.ui(str, x - (T.width(str, pt, gap) - lang.glyph(first, pt)[4]) / 2, y, pt, gap, a or 255, c)
end

local function label(h, stage)
    if h.start == -1 and h.clear == 1 then return 'All' end
    if stage == 7 then return ('#%03d'):format(h.spell + 1) end
    if stage == 10 then return 'EX' end
    if stage == 11 then return 'PH' end
    return (h.start < 0 and 'St' or 'Pr') .. stage .. (stage <= 3 and string.char(65 + h.route) or '')
end

local function rank(h)
    if h.start == 10 then return 'Extra' end
    if h.start == 11 then return 'Phantasm' end
    if h.start == 7 and h.spell >= 388 then return 'ALW' end
    if h.start == 7 and h.spell >= 360 then return 'LW' end
    if h.start == 7 and h.spell >= 332 then return h.spell < 346 and 'EX' or 'PH' end
    return levels[h.level + 1]
end

local function row(i, r, y, selected, wide)
    local color = selected and gold or r and white or dull
    local alpha = selected and 255 or r and 232 or 205
    local x = wide and 47 or 53
    local function put(str, offset) ascii(str, x + offset, y, wide and 9 or 8.5, color, alpha) end
    put(('No.%02d'):format(i), 0)
    if r and r.invalid then
        put('Read Error', 55)
        return
    end
    local h = r and r.h
    put(r and r.name or '--------', wide and 61 or 53)
    local ship = h and 'Marisa' .. string.char(64 + h.player) or '-------'
    local stage = h and label(h, r.stage) or 'St-'
    if wide then
        put(r and r.date or '--/--/-- --:--', 148)
        put(ship, 291)
        put(h and rank(h) or '------', 373)
        put(stage, 457)
        put(
            h and ('%02d:%02d'):format(math.floor(h.count / 3600), math.floor(h.count / 60) % 60) or '--:--',
            511
        )
    else
        put(r and r.date:sub(1, 8) or '--/--/--', 131)
        put(ship, 211)
        put(h and rank(h):sub(1, 1) or '-', 280)
        put(stage, 307)
    end
end

local function slots(m, wide)
    for i = 1, R.slots do
        row(i, m.rows[i], (wide and 88 or 68) + (i - 1) * (wide and 15 or 14.5), i == m.slot, wide)
    end
    if not wide then
        local back = zh and '返回' or '戻る'
        if m.origin == 'pause' and not m.failed then
            back = m.toCards and (zh and '返回选卡' or 'スペル選択に戻る') or (zh and '返回标题' or 'タイトルに戻る')
        end
        T.ui('X  ' .. back, 54, 37, 16, -1, 228, dull)
    end
end

local special = { [' '] = '□', backspace = 'BS', finish = zh and '终' or '終' }
local function keyboard(u, m)
    local h = u.recording.h
    local name = m.name .. (#m.name < Name.limit and '_' or '')
    row(
        m.slot,
        { name = name, h = h, date = os.date('%y/%m/%d', h.date), stage = h.mark[h.stages - 1].stage },
        224,
        false,
        false
    )
    for j = 1, Name.rows do
        for i = 1, Name.columns do
            local key = Name.key(i, j)
            local label = special[key] or key
            local c = i == m.x and j == m.y and gold or dull
            local x, y = 224 + (i - (Name.columns + 1) / 2) * 19, 310 + (j - 1) * 17
            if label == '□' then
                G.fill(x - 5, y - 4, 10, 10, 255, c)
                G.fill(x - 4, y - 3, 8, 8, 255, 0x191527)
            elseif label == 'BS' then
                ascii(label, x - 4, y, 8, c)
            else
                T.ui(label, x, y, 16, 0, 255, c)
            end
        end
    end
end

local function stage(m)
    local r = m.tape
    row(m.slot, r, 88, false, true)
    local h = r.h
    local count = h.start == -1 and 6 or 1
    for i = 1, count do
        local mark = r.marks[i]
        local text
        if h.start == 7 then
            text = (r.scc and 'ALW No.%03d' or 'Spell No.%03d'):format(h.spell + 1)
        elseif h.start >= 10 then
            text = rank(h)
        else
            local n = mark and mark.stage or i
            text = 'Stage ' .. n .. (n <= 3 and string.char(65 + h.route) or '')
        end
        local c = i == m.stage and gold or mark and white or grey
        T.ui(text, 188, 133 + 26 * i, 16, -1, 255, c)
        ascii(mark and ('%010d'):format(mark.score) or '----------', 349, 133 + 26 * i, 10, c)
    end
    if h.start == 7 then
        local line = r.scc and r.scc.bitmap or lang.table('tth_menu').TEX_TEXT_CACHE[764 + h.spell]
        local width = 0
        for i = 1, #line[4] do
            width = width + line[4][i] - line[6][i] - 2
        end
        local scale = math.min(1, 520 / math.max(width, 1))
        T.ttc(line, 320 - (width - line[4][1]) * 0.5 * scale, 231, -2, 255, white, scale)
    end
    centered(('Score   %010d'):format(h.score), 320, 387, 24, gold)
end

function V.browse(u)
    local m = u.replayMenu
    G.pic(bg, 320, 240, 0, 0, 640, 480, 255, 0, 1, 1, G.rgb(255, 0x835e72))
    centered('Replay', 320, 35, 48, 0xffedc3)
    if m.page == 'stage' then
        stage(m)
    else
        slots(m, true)
    end
    if m.error then centered(zh and '读取失败' or '読み込み失敗', 320, 65, 16, 0xffb4bb) end
end

function V.save(u)
    local m = u.replayMenu
    if m.page == 'confirm' then
        G.fill(32, 16, 384, 448, 146)
        T.ui(
            zh and '确定结束本局？' or '本当によろしいですか？',
            zh and 262 or 221,
            234,
            16,
            -1,
            255,
            white
        )
        T.ui(zh and '是' or 'はい', 290, 269, 16, -1, 255, m.yes and white or grey)
        T.ui(zh and '否' or 'いいえ', 290, 297, 16, -1, 255, m.yes and grey or white)
    else
        G.fill(32, 16, 384, 448, 209)
        if m.page == 'name' then
            keyboard(u, m)
        else
            slots(m, false)
        end
        if m.error then centered(zh and '保存失败' or '保存失敗', 224, 269, 16, 0xffb4bb) end
    end
end

function V.seek(u)
    G.fill(0, 0, 640, 480, 255)
    local percent = math.floor(100 * u.world.tick / u.playback.target)
    T.ui(('Now Loading... %d%%'):format(percent), 375, 429, 24, -2, 230, white)
end

return V
