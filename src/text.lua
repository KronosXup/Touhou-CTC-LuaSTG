-- Static labels and live dialogue use the same font pages.
local A = require('bridge').api
local R = require('gfx')
local language = require('language')
local menu = language.table('tth_menu').TEX_TEXT_CACHE
local sheets = { [-1] = 'lib/thccl/image/font/font.png' }
for n, v in ipairs(language.files) do
    sheets[n - 1] = v
end
for n, v in pairs(require('scc').pages) do
    sheets[n - 1] = v
end
local cache, size = {}, 0
local function glyphs(text, pt, style)
    local inline = style == 'dialogue' and language.inline
    local key = text .. '/' .. pt .. (inline and '/d' or '')
    if cache[key] then
        return cache[key]
    end
    local cells = {}
    local lastLatin
    for ch in text:gsub('\\n', '\n'):gmatch('[%z\1-\127\194-\244][\128-\191]*') do
        local letter = inline and inline[ch]
        if inline and #cells > 0 and (letter or lastLatin) then
            cells.adj = cells.adj or {}
            cells.adj[#cells] = letter and lastLatin and -1 or 1
        end
        cells[#cells + 1] = letter or language.glyph(ch, pt)
        lastLatin = letter
    end
    if language.numerals and text:find('%d') then
        language.numerals.line(cells, language.isHan)
    end
    size = size + 1
    if size > 800 then
        cache = {}
        size = 0
    end
    cache[key] = cells
    return cells
end
local function draw(list, x, y, gap, alpha, color, scale, lead, form, offsets, ui)
    local k = scale or 1
    local start = x
    local c = R.rgb(alpha or 255, color or 0xffffff)
    local prev
    for i, v in ipairs(list) do
        local f, u, t, w, h, kerning, base = unpack(v)
        local space = 0
        if u == -1 then
            space = w + (prev and prev[4] * 0.5 or 0)
        elseif u == -2 then
            x = start
            y = y + (h - 6 + (lead or 0)) * k
        else
            if f == -1 and prev and prev[1] ~= -1 then
                x = x + 4 * k
            end
            local move = offsets and offsets[i]
            local px, py = x, y + base * k
            if ui and not form and language.isHan[v] then
                py = y
            end
            if move then
                px, py = px + move[1], py + move[2]
            end
            if form and f >= 0 then
                -- Retain the original pen advance and snap the same top-left corner.
                local page, l, top, sw, sh = unpack(assert(form[v]))
                R.pic(
                    sheets[ui and page < 9 and page + 12 or page],
                    px + (sw - w * k) * 0.5,
                    py + (sh - h * k) * 0.5,
                    l,
                    top,
                    sw,
                    sh,
                    alpha,
                    0,
                    1,
                    1,
                    c
                )
            else
                R.pic(sheets[ui and f >= 0 and f < 9 and f + 12 or f], px, py, u, t, w, h, alpha, 0, k, k, c)
            end
            space = w * 0.5
        end
        if i < #list then
            space = space + list[i + 1][4] * 0.5
        end
        if list.adj then
            space = space + (list.adj[i] or 0)
        end
        x = x + math.max(0, space - kerning + (gap or 0)) * k
        prev = v
    end
    return x
end
local T = {}
-- Measure in screen coordinates, including the spacing between scripts.
function T.width(text, pt, gap, style)
    local list = glyphs(text, pt, style)
    local w = 0
    for i, g in ipairs(list) do
        if i > 1 and g[1] == -1 and list[i - 1][1] ~= -1 then
            w = w + 4
        end
        w = w + g[4]
        if list.adj then
            w = w + (list.adj[i] or 0)
        end
        if i < #list then
            w = w - g[6] + (gap or 0)
        end
    end
    return w
end
function T.print(text, x, y, pt, gap, alpha, color, scale, lead, style)
    local ui = language.title and (style == 'name' or style == 'caption' or (not style and language.ui[text]))
    local form = style and style ~= 'name' and language.forms and assert(language.forms[style])
    local shifts = style and language.spacing and language.spacing[style]
    return draw(
        glyphs(tostring(text), pt or 16, style),
        x,
        y,
        gap,
        alpha,
        color,
        scale,
        lead,
        form,
        shifts and shifts[text],
        ui
    )
end
function T.ui(text, x, y, pt, gap, alpha, color, scale, lead)
    return draw(
        glyphs(tostring(text), pt or 16, nil),
        x,
        y,
        gap,
        alpha,
        color,
        scale,
        lead,
        nil,
        nil,
        language.title ~= nil
    )
end
local runs = setmetatable({}, { __mode = 'k' })
function T.ttc(row, x, y, gap, alpha, color, scale, lead, offsets)
    if not row or not row[1] then
        return
    end
    local t = runs[row]
    if not t then
        t = {}
        for i = 1, #row[1] do
            t[i] = { row[1][i], row[2][i], row[3][i], row[4][i], row[5][i], row[6][i], row[7][i] }
        end
        runs[row] = t
    end
    return draw(t, x, y, gap, alpha, color, scale, lead, nil, offsets)
end
function T.label(index, x, y, gap, alpha, color, scale, lead)
    local sizes = language.spacing and language.spacing.practice[index]
    local offsets = sizes and sizes[math.floor((scale or 1) * 100000 + 0.5)]
    return T.ttc(menu[index + 1], x, y, gap, alpha, color, scale, lead, offsets)
end
function T.number(value, x, y, a, scale)
    local text = tostring(value)
    local size = scale or 1
    for i = 1, #text do
        local id = text:byte(i) - 48
        if id >= 0 and id <= 9 then
            R.pic('builtin/font.png', x, y, 36 * id, 0, 32, 32, a, 0, 0.375 * size, 0.75 * size, nil, A.ADD)
        end
        x = x + 12 * size
    end
end
return T
