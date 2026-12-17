-- Confirm the visible row and the action it triggers, including the
-- first polled Z before the translated script has drawn the question.
package.path='src/?.lua;'..package.path
local S=require('session')
local function tap(u,k)
    u:advance(k,1);u:advance(0,1)
end
local function spell()
    return S.new{stage=7,route=0,player=1,spell=3,seed=897201,storage={selection={spell=4,player=1}}}
end
local function result(first)
    local u=spell()
    local w=u.world
    for i=1,740 do u:advance(i>=first and 32 or 16,1)end
    local s=w.stage
    assert(s.m_nSpellPracticeRetryTime==740 and w.spellHit==nil)
    assert(u.recording.sealed and u.recording.count==740)
    for i=1,94 do u:advance(first<=740 and 32 or 0,1)end
    assert(u.scene=='play' and u.world==w and not w.ended and s.m_nSpellPracticeMenuRetry==1)
    u:advance(0,1)
    return u,w,s
end
local function restart(u,w,k)
    tap(u,k or 32)
    assert(u.scene=='play'and u.world~=w and u.request.stage==7 and u.request.spell==3)
    assert(not u.recording.sealed and u.recording.count<=1 and u.player==1)
    u:close()
end
-- Held from the end, pressed on the menu tick, and an ordinary fresh Z.
for _,i in ipairs{735,740,741}do
    local u,w=result(i)
    restart(u,w)
end
do
    local u,w,s=result(741)
    tap(u,8);assert(s.m_nSpellPracticeMenuRetry==0 and s.m_nFlanMenuPrevCursor==0)
    tap(u,8);assert(s.m_nSpellPracticeMenuRetry==2 and s.m_nFlanMenuPrevCursor==1)
    tap(u,8);assert(s.m_nSpellPracticeMenuRetry==1 and s.m_nFlanMenuPrevCursor==2)
    tap(u,4);assert(s.m_nSpellPracticeMenuRetry==2)
    tap(u,32);assert(u.scene=='replay' and u.replayMenu.page=='slots')
    tap(u,64);assert(u.world==w and u.scene=='play'and s.m_nSpellPracticeMenuRetry==2)
    tap(u,4);assert(s.m_nSpellPracticeMenuRetry==0)
    tap(u,32)
    for i=1,200 do u:advance(0,1)end
    assert(u.scene=='practice'and u.spells.ship==1 and u.storage.selection.spell==4)
    u:close()
end
do
    local u,w,s=result(741)
    restart(u,w,40) -- Down + Z confirms the existing selection.
end
do
    local u,w,s=result(741)
    tap(u,8);tap(u,40)
    for i=1,200 do u:advance(0,1)end
    assert(u.scene=='practice') -- NO never enters the save menu.
    u:close()
end
-- A short tap between two logic ticks works like a full tick.
do
    local u,w,s=result(741)
    u:advance(32,.125);u:advance(0,.875);u:advance(0,1)
    assert(u.scene=='play'and u.world~=w and u.request.spell==3)
    u:close()
end
-- Test a successful practice capture as well as collisions.
do
    local u=spell()
    local w=u.world
    u.opts.testing={safe=true};w.options.testing={safe=true}
    local b
    for i=1,4000 do
        u:advance(32,1)
        if w.boss then b=w.boss end
        if w.stage.m_nSpellPracticeRetryTime>=0 then break end
    end
    assert(b and b.captured and w.stage.m_nSpellPracticeMenuRetry==1 and u.recording.sealed)
    u:advance(0,1)
    restart(u,w)
end
print('PASS: YES by default, NO returns to card, Save Replay, hold, boundary, simultaneous and short taps')
