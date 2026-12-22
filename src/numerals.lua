-- The Latin sheet remains in use for counters, dates, track numbers and scores.
local digits = require('zh.numerals')
local N = {}
local glyph, slot, letter = {}, {}, {}

local function slotKey(page, x, y)
    if page == 20 then page = 8 end
    if x < 0 or (page ~= -1 and page ~= 8) then return end
    return (page * 1024 + y) * 1024 + x
end

local function register(cell, number)
    glyph[cell] = number
    slot[slotKey(cell[1], cell[2], cell[3])] = number
end

-- Replace only digits inside a translated label. Keep the seven TTH columns
-- and all line break markers. The first cell is drawn at its centre.
local function replace(row, gap)
    if not row or not row[1] then return end
    local pages, xs, ys = row[1], row[2], row[3]
    local function number(i)
        if pages[i] then return slot[slotKey(pages[i], xs[i], ys[i])] end
    end
    for i = 1, #pages do
        local item = number(i)
        if item then
            local following = number(i + 1)
            for j = 1, 7 do row[j][i] = item[j] end
            row[6][i] = gap + (following and 3 or 2)
            if i == 1 then
                row[4][i] = item[4] + 4
                row[6][i] = row[6][i] + 4
            end
        end
    end
end

function N.install(lang, media)
    local path = 'art/zh/numerals.png'
    lang.files[22] = path
    media[path] = {256, 64}
    for c, cell in pairs(lang.inline) do
        if c:match('[A-Za-z]') then
            letter[cell] = true
            letter[lang.glyph(c, 16)] = true
            letter[lang.glyph(c, 24)] = true
        end
    end
    for c, pair in pairs(digits) do
        register(lang.glyph(c, 24), pair[1])
        register(lang.glyph(c, 16), pair[1])
        register(lang.inline[c], pair[1])
        lang.forms.dialogue[pair[1]] = pair[2]
        lang.forms.caption[pair[1]] = pair[2]
    end
    for _, id in ipairs{'menu', 'spell', 'kouma', 'eiya', 'kaei', 'lotus', 'exph', 'ed'} do
        local rows = lang.table('tth_' .. id).TEX_TEXT_CACHE
        replace(rows[511+1], -2)
        replace(rows[530+1], -2)
        if id == 'menu' then
            replace(rows[665+1], -2)
            for i = 1151, 1576 do replace(rows[i+1], i < 1189 and -2 or -1) end
        elseif id == 'ed' then
            replace(rows[580+1], -1)
        end
    end
end

function N.line(list, han)
    local mixed = false
    for _, cell in ipairs(list) do
        if han[cell] then mixed = true; break end
    end
    if not mixed then return end
    local i = 1
    while i <= #list do
        if glyph[list[i]] then
            local first = i
            repeat i = i + 1 until not glyph[list[i]]
            -- Keep F5, 1P and other keyboard or player labels intact.
            if not letter[list[first-1]] and not letter[list[i]] then
                list.adj = list.adj or {}
                for j = first, i-1 do
                    list[j] = glyph[list[j]]
                    list.adj[j] = j == i-1 and 1 or 0
                end
            end
        else
            i = i + 1
        end
    end
end
return N
