package.path='src/?.lua;'..package.path
local Session=require('session')
local B=require('bridge')
local A=B.api
local function tap(s,key,n)
    for i=1,n or 1 do s:advance(key,1)end
    s:advance(0,1)
end
local function start(storage)
    local s=Session.new({storage=storage,testing={safe=true}})
    assert(s.scene=='title'and s.world and not s.selection)
    tap(s,0,154)
    assert(s.world.stage:GetPhase()==1)
    return s
end
local function path(s,...)
    for _,key in ipairs({...})do tap(s,key)end
end
local function check(s,mode,stage,level,row)
    assert(s.scene=='select'and s.selection and s.world.stage:GetPhase()==row,mode)
    local r=s.selection
    assert(r.mode==mode and r.stage==stage and r.level==level, r.mode..' '..r.stage..' '..r.level)
    local tick=s.world.tick
    local prior=s.cursor
    tap(s,2)
    assert(s.lastCursor==prior and s.cursor==prior%4+1 and s.changeAge<=1)
    assert(s.world.tick==tick)
    tap(s,64,42)
    assert(s.scene=='title'and s.world.stage:GetPhase()==row and not s.selection)
    tap(s,32,28)
    assert(s.scene=='select'and s.cursor==s.player and s.selectAge>=28)
    tap(s,512,30)
    assert(s.scene=='title'and s.world.stage:GetPhase()==row and not s.exit)
    tap(s,32)
end
local speeds={{3.9,1.7},{3.6,1.4},{5.7,2.2},{4.7,2.5}}
for p=1,4 do
    local store={}
    local s=start(store)
    tap(s,32,64)
    assert(s.world.stage:GetPhase()==2 and s.scene=='title')
    path(s,8,32)
    check(s,'story',-1,2,2)
    for i=2,p do tap(s,2)end
    assert(s.selection.route==p-1)
    path(s,32)
    assert(s.scene=='play'and s.request.stage==-1 and s.request.level==2)
    local w=s.world
    assert(w.playerNo==p and w.stage.m_nScenario==p-1)
    assert(w.p.high==speeds[p][1]and w.p.low==speeds[p][2])
    tap(s,0,142);path(s,512,8,8,32)
    assert(s.scene=='replay'and not s.replayMenu.yes and s.player==p)
    path(s,64)
    assert(s.scene=='pause'and s.cursor==3 and s.world==w)
    path(s,512,2048)
    assert(s.scene=='title'and s.player==p)
    s:close()
    local next=start(store)
    path(next,32,32);assert(next.cursor==p)
end
do
    local s=start()
    path(s,32,128,2,2,32)
    check(s,'story',-1,1,15)
    assert(s.selection.route==2)
    path(s,1,32)
    assert(s.player==4 and s.world.stage.m_nScenario==2)
end
for ex=0,1 do
    local s=start();path(s,8,32)
    if ex==1 then tap(s,8)end
    tap(s,32);check(s,'extra',10+ex,ex,3)
    path(s,2,32)
    assert(s.scene=='play'and s.request.stage==10+ex and s.player==2)
end
do
    local s=start();path(s,8,8,32,32,4,32,8,8,32)
    check(s,'stage',5,3,2)
    path(s,64,64)
    assert(s.world.stage:GetPhase()==8 and s.world.stage.m_nMenuCursorStage==5)
    path(s,32,32,1,32)
    assert(s.scene=='play'and s.request.stage==5 and s.player==4)
end
do
    local s=start();path(s,8,8,32,8,32,4,32,4)
    assert(s.scene=='practice' and s.spells.depth==2 and s.spells.card==28)
    path(s,1,32)
    assert(s.scene=='play'and s.request.spell==387 and s.player==4)
    tap(s,0,410)
    assert(s.world.boss.path=='script/thc/lw_reimu.dnh',s.world.boss.path)
end
do
    local s=start();path(s,8,8,32,8,32,2,2,32)
    assert(s.scene=='practice' and s.spells.ship==3 and s.spells.depth==2)
    path(s,64,512)
    assert(s.world.stage:GetPhase()==4 and not s.exit and s.scene=='title')
    path(s,512)
    assert(s.world.stage:GetPhase()==1 and not s.exit)
    tap(s,512);assert(s.exit)
end
do
    local s=Session.new({stage=-1,testing={safe=true}})
    local w=s.world
    local e=w.player
    for _,g in ipairs({0,160})do
        for _,n in ipairs({0,1,12})do
            w.graze=g;w.score=0
            local magic=e:Obj_Create(A.OBJ_SPELL)
            e:Obj_SetPosition(magic,230,185)
            for i=1,n do w.stage:CreateShot01(224,180,0,0,17,0)end
            e:ObjSpell_SetIntersecrionCircle(magic,224,180,24,1,true)
            e:ObjSpell_SetIntersecrionCircle(magic,226,180,24,1,true)
            w:stepCombat()
            assert(w.score==n*100,'X cancel score '..w.score)
            e:Obj_Delete(magic)
        end
    end
end
do
    -- Visit every reachable spell using actual menu keypresses.
    local P=require('spellmenu')
    local s=start()
    path(s,8,8,32,8,32)
    local e=s.world.stage
    local ids={}
    local p=s.spells
    for stage,st in ipairs(p.stages)do
        assert(p.depth==1 and p.stage==stage)
        tap(s,32)
        for card,g in ipairs(st.groups)do
            assert(p.card==card and p.depth==2)
            if not st.single then tap(s,32)end
            local count=0
            for _ in pairs(g.slots)do count=count+1 end
            for i=1,count do
                local row=P.row(p)
                assert(row.open and not ids[row.id])
                assert(row.level==e.SPELL_PRACTICE_LEVEL_LIST[row.id+1])
                assert(e.SPELL_PRACTICE_ENEMY_LIST[row.id+1]==g.script)
                ids[row.id]=true
                if not st.single then tap(s,8)end
            end
            if not st.single then tap(s,64)end
            tap(s,8)
        end
        assert(p.card==1)
        path(s,64,8)
    end
    for id=0,387 do assert(ids[id],id)end
    assert(p.stage==1 and not s.storage.result.SPELL_HISTORY_COUNT_TRY)
end
do
    -- Leave actual hit detection enabled for the retry and progress checks.
    local storage={}
    local s=Session.new({storage=storage})
    tap(s,0,173)
    path(s,8,8,32,8,32,4,32,4,1,32)
    for pass=1,2 do
        local w=s.world
        local lives=w.p.lives
        for i=1,4950 do
            s:advance(pass==1 and 32 or 0,1)
            if w.stage.m_nSpellPracticeRetryTime>=0 then break end
        end
        assert(w.stage.m_nSpellPracticeRetryTime>=0 and w.p.lives==lives)
        assert(w.stage.m_nSpellPracticeMenuRetry==1)
        if pass==1 then
            tap(s,0)
            tap(s,32)
            tap(s,0,123)
            assert(s.scene=='play'and s.world~=w and s.request.spell==387 and s.player==4)
        else
            path(s,8,32);tap(s,0,174)
            assert(s.scene=='practice'and s.spells.stage==18 and s.spells.card==28)
        end
    end
    s:close()
    local again=start(storage)
    path(again,8,8,32,8,32,32)
    assert(again.spells.ship==4 and again.spells.card==28 and storage.result.SPELL_HISTORY_COUNT_TRY[388]==2)
end
print('PASS: title, four machines, route override, both Extras, stage/spell practice, cancel, held buttons, persistent choice, X cancels')
