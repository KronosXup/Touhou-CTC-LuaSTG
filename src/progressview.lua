local R = require('gfx')
local T = require('text')
local zh = require('language').zh
local V = {}

local notices = zh
        and {
            corrupt = '进度文件有误',
            unreadable = '无法读取进度文件',
            changed = '进度文件已在游戏外变动',
            backup = '找不到主进度文件',
            orphan = '无法读取 save/records.dat.bak',
            keep = '退出后将此文件更名，重启可新建进度文件',
            write = '进度保存失败',
            locked = '本次不保存进度',
            loaded = '已读入上次进度，本次只读',
            restoreMissing = '退出后将 save/records.dat.bak 另存为 records.dat',
            restore = '退出后将原文件更名，再将 save/records.dat.bak 另存为 records.dat',
            move = '退出后将 save/records.dat 更名，重启可新建进度文件',
            check = '请确认 save/records.dat 可以读取，再重启游戏',
            restart = '请保留 save 下的原文件，再重启游戏',
            retry = '请确认 save 可写入且有足够空间，再用 F5 重试',
            short = '进度只读',
            again = '保存失败  F5 重试',
        }
    or {
        corrupt = '記録ファイルが壊れています',
        unreadable = '記録ファイルを読み込めません',
        changed = '記録ファイルが外部で変更されました',
        backup = '記録ファイルが見つかりません',
        orphan = 'save/records.dat.bak を読み込めません',
        keep = '終了後にこのファイルを別の場所に移し、再起動してください',
        write = '記録の保存に失敗しました',
        locked = '今回は保存しません',
        loaded = '予備の記録を使用中。今回は保存しません',
        restoreMissing = '終了後、save/records.dat.bak を records.dat にコピー',
        restore = '終了後に元の記録を移し、save/records.dat.bak を records.dat にコピー',
        move = '終了後に save/records.dat を別の場所に移し、再起動してください',
        check = 'save の読取権限を確認し、再起動してください',
        restart = 'save を別の場所にコピーし、再起動してください',
        retry = 'save の書込権限と空き容量を確認し、F5 で再試行',
        short = '記録の保存停止中',
        again = '保存失敗  F5 再試行',
    }

local advice = {
    write = notices.retry,
    unreadable = notices.check,
    backup = notices.restoreMissing,
    orphan = notices.keep,
    changed = notices.restart,
}

local function noticeLine(text, x, y, maxWidth, color)
    local scale = math.min(1, maxWidth / T.width(text, 16, -1))
    T.print(text, x, y, 16, -1, 255, color, scale)
end

local function confirmExit(u)
    R.fill(0, 0, 640, 480, 222, 0x100a1a)
    local function center(text, y, col, scale)
        local x = 320 - (T.width(text, 16, -1) - 20) * 0.5 * scale
        T.print(text, x, y, 16, -1, 255, col, scale)
    end
    local locked = u.profile and u.profile.lock
    local heading = zh and '进度未保存' or '記録が保存されていません'
    local retry = zh and '重试保存并退出' or '再試行して終了'
    local cancel = zh and '返回标题' or 'タイトルに戻る'
    local discard = zh and '不保存退出' or '保存せずに終了'
    center(heading, 169, 0xffdfac, 1.4)
    for i, text in ipairs({ locked and cancel or retry, discard }) do
        center(text, 204 + i * 33, u.exitChoice == i and 0xffffff or 0x9691be, 1.1)
    end
    center(zh and 'Z 确定   X 返回' or 'Z 決定   X 戻る', 333, 0xc4bddd, 1)
end

local function showBanner(u)
    if u.scene == 'title' then
        local s = u.world.stage
        return not s.m_bMenuFirstFadeIn and s:GetPhase() == s.MENU_PHASE_MAIN
    end
    return u.scene == 'pause' or u.scene == 'lost' or u.scene == 'cleared'
end

function V.draw(u)
    if u.exitChoice then return confirmExit(u) end
    local issue = u.saveIssue
    local message = notices[issue]
    if not message or u.playback then return end
    if u.scene == 'play' then
        if u.world and u.world.status and u.world.renderFrame then
            R.fill(424, 17, 210, 25, 172, 0x181322)
            noticeLine(issue == 'write' and notices.again or notices.short, 439, 29, 184, 0xffdea4)
        end
        return
    end
    if not showBanner(u) then return end
    local backup = u.profile and u.profile.backup
    if issue ~= 'write' then
        message = message .. (zh and '，' or '。') .. (backup and notices.loaded or notices.locked)
    end
    local nextStep = advice[issue] or (backup and notices.restore or notices.move)
    R.fill(0, 0, 640, 53, 212, 0x181322)
    noticeLine(message, 22, 14, 600, 0xffdea4)
    noticeLine(nextStep, 22, 36, 600, 0xffffff)
end

return V
