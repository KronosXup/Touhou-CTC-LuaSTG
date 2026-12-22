-- Verify the label under the cursor against what pressing Z actually does.
package.path = 'src/?.lua;' .. package.path
local function noop() end
local printed = {}
package.loaded.gfx = { fill = noop }
package.loaded.text = {
    width = function(s) return #s end,
    print = function(text, x, y, pt, gap, alpha, color)
        printed[#printed + 1] = { text = text, alpha = alpha, color = color }
    end,
}
package.loaded.text.ui = package.loaded.text.print
local Session = require('session')
local screen = require('screen')
local zh = require('language').zh
screen.world = noop

local function start(scene, canContinue)
    local u = Session.new({ stage = 0, seed = 7253, testing = { safe = true } })
    u:advance(0, 180)
    assert(u.recording.ready)
    u:pause()
    u.scene = scene
    u.lostAt = u.clock - 40
    u.world.continueLimit = canContinue and 1 or 0
    return u
end

local function draw(u)
    printed = {}
    screen.draw(u)
    return printed
end

local function check(scene, index, cn, ja, expected)
    local u = start(scene, expected == 'continue')
    local world = u.world
    u.cursor = index
    local label = draw(u)[index + (scene == 'cleared' and 1 or 0)]
    assert(label.text == (zh and cn or ja), label.text)
    assert(label.alpha == 255 and (label.color == 0xffffff or label.color == 0xfffcff))
    u:advance(40, 1) -- Z and Down select the visible row before moving.
    if expected == 'retry' then
        assert(u.scene == 'play' and u.world ~= world and u.request.stage == 0)
    elseif expected == 'continue' then
        assert(u.scene == 'play' and u.world == world and world.continued and not u.recording)
    elseif expected == 'resume' then
        assert(u.scene == 'play' and u.world == world and not world.continued)
    elseif expected == 'title' then
        assert(u.scene == 'title' and u.world ~= world)
    else
        assert(u.scene == 'replay' and u.replayMenu.page == expected and u.replayMenu.origin == scene)
    end
    u:close()
end

check('pause', 1, '继续游戏', '再開', 'resume')
check('pause', 2, '返回标题', 'タイトルに戻る', 'title')
check('pause', 3, '保存 Replay 并退出', 'リプレイを保存して終了', 'confirm')
check('pause', 4, '重新开始', '最初からやり直す', 'retry')
check('lost', 1, '续关', 'Continueする', 'continue')
check('lost', 1, '重新开始', '最初からやり直す', 'retry')
check('lost', 2, '返回标题', '終了する', 'title')
check('lost', 3, '保存 Replay', 'リプレイを保存する', 'slots')
check('cleared', 1, '返回标题', 'タイトルに戻る', 'title')
check('cleared', 2, '保存 Replay', 'リプレイを保存する', 'slots')
check('cleared', 3, '重新开始', '最初からやり直す', 'retry')

for _, scene in ipairs({ 'pause', 'lost' }) do
    local u = start(scene)
    u.recording = nil
    u.cursor = 2
    assert(draw(u)[3].alpha < 100)
    u:advance(8, 1)
    assert(u.cursor == (scene == 'pause' and 4 or 1))
    u:advance(4, 1)
    assert(u.cursor == 2)
    u:advance(0, 1)
    u:advance(12, 1)
    assert(u.cursor == 1) -- Up has priority over Down.
    u:close()
end

-- A replay owns a temporary world. Returning to the list restores the title.
local function viewer(paused, index, cn, ja, expected)
    local u = start('pause')
    local title = Session.new()
    local tape = { h = u.recording.h, marks = { { frame = 1 } } }
    u.replayMenu = { page = 'stage', tape = tape, stage = 1 }
    u.playback = { title = title.world, tape = tape, outcome = 'end' }
    u.scene = paused and 'pause' or 'replayEnd'
    u.cursor = index
    local text = draw(u)[1 + index]
    assert(text.text == (zh and cn or ja) and text.color == 0xfffcff)
    local world = u.world
    u:advance(40, 1)
    if expected == 'list' then
        assert(u.scene == 'replay' and u.replayMenu.page == 'browse' and u.world == title.world)
    elseif expected == 'resume' then
        assert(u.scene == 'play' and u.world == world)
    else
        assert(u.scene == 'play' and u.world ~= world and u.world.tick == 0)
    end
    u:close()
end
viewer(true, 1, '继续回放', '再開', 'resume')
for _, paused in ipairs({ true, false }) do
    local first = paused and 2 or 1
    viewer(paused, first, '返回列表', 'リプレイ選択に戻る', 'list')
    viewer(paused, first + 1, '重新播放', 'もう一度再生する', 'restart')
end
print('PASS: menu labels, selected actions, disabled rows and replay return')
