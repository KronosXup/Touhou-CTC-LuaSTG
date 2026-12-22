-- Each row supplies both the visible label and the action confirmed by Z.
local Key = require('keys')
local zh = require('language').zh
local M = {}

local function row(action, chinese, japanese) return { action = action, label = zh and chinese or japanese } end

local title = row('title', '返回标题', 'タイトルに戻る')
local retry = row('retry', '重新开始', '最初からやり直す')
local save = row('save', '保存 Replay', 'リプレイを保存する')
local quit = row('title', '返回标题', '終了する')
local list = row('list', '返回列表', 'リプレイ選択に戻る')
local replay = row('replay', '重新播放', 'もう一度再生する')

local pause = {
    row('resume', '继续游戏', '再開'),
    title,
    row('save', '保存 Replay 并退出', 'リプレイを保存して終了'),
    retry,
}
local practice = {
    pause[1],
    row('practice', '返回符卡选择', 'スペル選択に戻る'),
    row('save', '保存 Replay 并返回选卡', 'リプレイを保存してスペル選択に戻る'),
    title,
    retry,
}
local cleared = { title, save, retry }
local lost = { row('continue', '续关', 'Continueする'), quit, save }
local noContinues = { retry, quit, save }
local replayPause = { row('resume', '继续回放', '再開'), list, replay }
local replayEnd = { list, replay }

function M.rows(u)
    if u.playback then return u.scene == 'pause' and replayPause or replayEnd end
    if u.scene == 'lost' then return u.world.continues < u.world.continueLimit and lost or noContinues end
    if u.scene == 'cleared' then return cleared end
    -- The pause menu also stays visible under the save confirmation.
    if u.request and u.request.stage == 7 then return practice end
    return pause
end

function M.canSave(u)
    local tape = u.recording
    return tape and tape.ready and not tape.full
end

function M.enabled(u, entry) return entry.action ~= 'save' or M.canSave(u) end

function M.move(u, edges)
    local step = Key.direction(edges, Key.PREVIOUS, Key.NEXT)
    if step == 0 then return end
    local rows = M.rows(u)
    local nextRow = u.cursor
    repeat
        nextRow = (nextRow - 1 + step) % #rows + 1
        if nextRow == u.cursor then return end
    until M.enabled(u, rows[nextRow])
    u.cursor = nextRow
    u:sound('@select')
end

return M
