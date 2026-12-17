local G = require('gfx')
local T = require('text')
local Menu = require('runmenu')
local zh = require('language').zh
local V = {}

function V.pause(u)
    G.fill(32, 16, 384, 448, 160)
    for i, row in ipairs(Menu.rows(u)) do
        local selected = u.cursor == i
        local alpha = Menu.enabled(u, row) and 255 or 90
        T.print(
            row.label,
            selected and 68 or 72,
            258 + 28 * (i - 1),
            16,
            -1,
            alpha,
            selected and 0xffffff or 0xadaad4
        )
    end
end

function V.lost(u)
    local age = u.clock - u.lostAt
    G.fill(0, 0, 640, 480, math.min(153, age * 12.75))
    if age <= 12 then return end
    local fade = math.min(255, (age - 12) * 21.25)
    for i, row in ipairs(Menu.rows(u)) do
        local x
        if row.action == 'title' then
            x = zh and 202 or 168
        elseif zh or row.action == 'save' then
            x = 234 - T.width(row.label, 24, -2) * 0.5
        else
            x = 136
        end
        local alpha = Menu.enabled(u, row) and fade or fade * 0.35
        T.print(row.label, x, 218 + 44 * (i - 1), 24, -2, alpha, u.cursor == i and 0xffffff or 0x8181d0)
    end
end

local function choices(u, title)
    G.fill(32, 16, 384, 448, 180)
    T.print(title, 70, 222, 24, -1, 255, 0xfffcff)
    for i, row in ipairs(Menu.rows(u)) do
        local selected = u.cursor == i
        T.print(
            row.label,
            selected and 75 or 80,
            233 + i * 32,
            16,
            -1,
            255,
            selected and 0xfffcff or 0x8a819b
        )
    end
end

function V.cleared(u)
    local stage = u.request.stage
    choices(u, stage >= 0 and stage < 6 and 'Stage Clear' or 'All Clear')
end

function V.viewer(u)
    if u.scene == 'play' then
        T.print('Replay', 444, 470, 12, -1, 199, 0xffedc3)
    elseif u.scene == 'pause' then
        choices(u, 'Pause')
    else
        choices(u, u.playback.outcome == 'error' and 'Replay Error' or 'Replay End')
    end
end

return V
