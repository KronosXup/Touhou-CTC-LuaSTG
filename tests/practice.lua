package.path='src/?.lua;'..package.path
local S=require('session')
local P=require('spellmenu')
local function press(u,key,n)
    for i=1,n or 1 do u:advance(key,1)end
    u:advance(0,1)
end
local function open(storage)
    local u=S.new{testing={safe=true},storage=storage}
    press(u,0,200)
    for _,key in ipairs{8,8,32,8,32}do press(u,key)end
    assert(u.scene=='practice' and u.spells.depth==1)
    return u
end
local function go(u,...)
    for _,key in ipairs({...})do press(u,key)end
end
local u=open()
local p=u.spells
local s=u.world.stage
local counts={13,13,13,13,19,19,19,19,23,23,23,23,25,43,44,14,14,28}
local degrees={0,0,0,0}
assert(#p.stages==#counts)
-- Restore every unlocked ID including single-rank EX, PH and Last Word.
for number=1,#s.SPELL_PRACTICE_ENEMY_LIST do
    local page=P.new(s,{selection={spell=number}},1,true)
    local entry=assert(P.row(page),number)
    local stage=page.stages[page.stage]
    assert(entry.id==number-1 and page.depth==(stage.single and 2 or 3), number)
end
for i,level in ipairs(p.stages)do
    assert(level.total==counts[i] and level.open==level.total and level.got==0)
    for _,group in ipairs(level.groups)do
        for slot,v in pairs(group.slots)do
            if not level.single then degrees[slot]=degrees[slot]+1 end
            if v.id<220 then assert(level.route==math.floor(v.id/55))end
        end
    end
end
assert(table.concat(degrees,',')=='70,84,89,89')
go(u,32)
assert(p.card==1 and p.rank==3 and P.row(p).id==0)
press(u,32,34)
assert(p.depth==3 and u.scene=='practice')
go(u,4);assert(p.rank==4)
go(u,8);assert(p.rank==3)
go(u,64,64)
go(u,8,8,8,8,8,8,8,32,4,32)
assert(p.rank==3 and P.row(p).id==195) -- retain Hard across stage changes
go(u,4)
assert(p.stage==8 and p.card==5 and p.rank==2 and P.row(p).id==194)
go(u,4);assert(p.rank==4)
go(u,1,8);assert(p.ship==4 and p.rank==2)
press(u,32,5)
assert(u.scene=='play' and u.request.spell==194 and u.request.route==3 and u.request.level==1)
assert(u.storage.selection.spell==195 and u.storage.selection.player==4)
press(u,0,350)
assert(u.world.boss.path=='script/thc/yukabl.dnh')
assert(u.world.stage.m_nScenario==3 and u.world.stage.m_nSpellPracticeBGStage==2)
local old={selection={player=2,spell=195},result={}}
local v=open(old)
assert(v.spells.ship==2 and v.spells.stage==8 and v.spells.card==5)
go(v,32,32,64,64,64)
assert(v.scene=='title'and v.world.stage:GetPhase()==v.world.stage.MENU_PHASE_PRACTICE)
assert(not old.result.SPELL_HISTORY_COUNT_TRY)
-- Simulate a partially unlocked set without changing the source records.
local storage={selection={spell=196},result={SPELL_HISTORY_COUNT_TRY={[195]=14},SPELL_HISTORY_COUNT_GET={[195]=2},SPELL_HISTORY_HISCORE={[195]=198500}}}
s.MENU_LOCK_PRACTICE_SPELL_ALL={0,1,194+1};s.MENU_LOCK_PRACTICE_SPELL_ALL2={0,1,194+1,196}
local v=P.new(s,storage,1,false)
assert(v.card==2 and v.stages[1].open==11 and v.stages[8].open==17 and v.stages[8].got==1)
v.stage=8;v.card=5;v.rank=2;v.depth=3
assert(P.row(v).score==198500 and P.row(v).tried==14 and P.row(v).got==2)
assert(not P.move(v,1)and v.rank==2)
v.rank=3;assert(P.key(v,32)=='locked')
print('PASS: stage and difficulty, all four machines, rank gaps, hold, locks, IDs, records and return')
