-- No SCC data is bundled. Run against either an imported build or the base game.
package.path = 'src/?.lua;' .. package.path
local Session, Practice = require('session'), require('spellmenu')
local Key, SCC = require('keys'), require('scc')
local u = Session.new({ testing = { safe = true }, storage = { selection = { spell = 1, player = 2 } } })
local function advance(n)
    for _ = 1, n do
        u:advance(0, 1)
    end
end
local function tap(key)
    u:advance(key, 1)
    u:advance(0, 1)
end
advance(200)
for _, k in ipairs({ Key.DOWN, Key.DOWN, Key.CONFIRM, Key.DOWN, Key.CONFIRM }) do
    tap(k)
end
assert(u.scene == 'practice')
local p = u.spells
local function checkBase()
    local s = u.world.stage
    assert(#s.SPELL_PRACTICE_ENEMY_LIST == 388 and #s.SPELL_PRACTICE_LEVEL_LIST == 388)
    assert(#Practice.build(s, u.storage) == 18)
    assert(p.stages[18].label == 'LW' and p.stages[18].total == 28)
    assert(u.storage.selection.spell == 1)
end
checkBase()
if not SCC.cards then
    assert(#p.stages == 18)
    u:close()
    print('PASS: original 388-card catalogue')
    return
end
local count = assert(({ ['1.00'] = 28, ['2.01'] = 29 })[SCC.version])
assert(#SCC.cards == count and #p.stages == 18)
tap(Key.DOWN)
tap(Key.USER)
assert(p.scc and p.stage == 2 and p.depth == 2 and p.card == 1)
tap(Key.CANCEL)
assert(not p.scc and p.stage == 2 and p.depth == 1)
tap(Key.UP)
tap(Key.USER)
local seen = {}
for i, card in ipairs(SCC.cards) do
    if i > 1 then
        tap(Key.DOWN)
    end
    assert(card.number == 388 + i and not seen[card.path])
    seen[card.path] = true
    assert(Practice.row(u.spells).scc == card)
    tap(Key.RIGHT)
    tap(Key.CONFIRM)
    assert(u.scene == 'play' and u.recording and u.request.scc == card)
    assert(u.recording.h.spell + 1 == card.number and u.recording.h.level == card.level)
    local w = u.world
    checkBase()
    assert(w.storage ~= u.storage and w.storage.result ~= u.storage.result)
    if i == 1 then
        tap(Key.PAUSE)
        tap(Key.RETRY)
        assert(u.world ~= w and u.request.scc == card and u.recording)
        w = u.world
    end
    for _ = 1, 1800 do
        if w.boss and w.stage.m_nCLTTHSpellName >= 0 then
            break
        end
        advance(1)
    end
    local s = w.stage
    assert(w.boss and w.boss.path == card.path, card.number)
    assert(w.boss.m_nLevel == card.level and w.boss.m_bSpellPractice)
    assert(w.boss.arg == (SCC.version == '2.01' and card.number or 0))
    if i == 1 then
        local b = w.boss
        b:MagicCircle(false)
        assert(not b.magicCircle)
        b:MagicCircle(true)
        assert(b.magicCircle)
        b:SetCommonData('scc.test', 29)
        assert(w.player:GetCommonData('scc.test') == 29)
        b:DeleteCommonData('scc.test')
        assert(w.player:GetCommonData('scc.test') == 'NoData')
        assert(w.player:GetCommonDataDefault('scc.test', 42) == 42)
        assert(w.player:GetCommonDataEx('', 'scc.test') == 0)
    end
    assert(s.m_nCLTTHSpellName >= 0 and s.m_aCLTTCValue[s.m_nCLTTHSpellName + 1] == card.bitmap)
    checkBase()
    if card.path:match('/scc_chenran%.dnh$') then
        -- Force the handoff to the second file actor before finishing the boss.
        w.boss:AddLife(-w.boss.hp * 0.5)
        advance(600)
        assert(#w.enemies == 2 and not w.boss.magicCircle)
        w.boss:AddLife(-w.boss.hp * 0.8)
        advance(200)
        assert(w.boss.magicCircle)
    end
    local survival = card.path:match('/scc_reimuw2%.dnh$')
    if not survival then
        w.boss:SetLife(0)
    end
    for _ = 1, survival and 10000 or 900 do
        if s.m_nSpellPracticeRetryTime >= 0 then
            break
        end
        advance(1)
    end
    assert(s.m_nSpellPracticeRetryTime >= 0 and s.m_nSpellPracticeMenuRetry == 1)
    assert(u.recording and u.recording.sealed and u.storage.selection[card.key][1] == 1)
    if survival then
        assert(u.storage.selection[card.key][2] == 1)
    end
    tap(Key.DOWN)
    assert(s.m_nSpellPracticeMenuRetry == 0)
    tap(Key.DOWN)
    assert(s.m_nSpellPracticeMenuRetry == 2)
    tap(Key.CANCEL)
    advance(200)
    assert(u.scene == 'practice' and u.spells.card == i and u.spells.scc and u.spells.stage == 1)
    assert(Practice.row(u.spells).tried == 1)
    assert(not u.storage.result.SPELL_HISTORY_COUNT_TRY)
end
local Profile = require('profile')
local path = os.tmpname()
os.remove(path)
assert(Profile.save(path, u.storage))
local reloaded = Session.new({ path = path })
assert(not reloaded.saveIssue and reloaded.storage.selection.spell == 1)
for _, card in ipairs(SCC.cards) do
    assert(reloaded.storage.selection[card.key][1] == 1)
end
assert(not reloaded.storage.result.SPELL_HISTORY_COUNT_TRY)
reloaded:close()
os.remove(path)
os.remove(path .. '.bak')
tap(Key.CANCEL)
tap(Key.UP)
tap(Key.CONFIRM)
tap(Key.CONFIRM)
advance(300)
assert(u.request.spell == 360 and not u.request.scc and u.recording)
assert(u.world.boss.path == 'script/thc/lw_flandre.dnh')
u:close()
print('PASS: SCC R' .. SCC.version .. ' (' .. count .. '), isolated records, retry and base replay')
