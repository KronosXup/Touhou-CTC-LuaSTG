-- Genuine 1A through the first lines and score panel, then the next
-- stage's opening exchange. Check frame, subframe and playback controls.
package.path='src/?.lua;'..package.path
local Session=require('session')
local Replay=require('replay')
local World=require('world')
local function run(stage)
    return Session.new{stage=stage,player=1,level=1,route=0,seed=897201,testing={safe=true}}
end
local function advanceTo(u,name)
    for i=1,30000 do
        local d=u.world.dialog
        if d and d.path:find(name,1,true)then return d end
        u:advance(288,1)
    end
    error('missing '..name)
end
local function release(u)
    for i=1,8 do u:advance(0,1)end
end
local function pulse(u)
    u:advance(32,.125)
    u:advance(0,.875)
end
local function mash(u,num,extra)
    for i=1,num do
        u:advance((i%6<3 and 32 or 0)+(extra or 0),1)
    end
end
local function watch(u,d)
    for i=1,90 do u:advance(32,1)end
    assert(d.line==1 and u.world.dialog==d,d.path)
    local start=u.world.p.x
    mash(u,72,1)
    assert(d.line==1 and u.world.dialog==d and u.world.p.x<start)
    release(u);pulse(u)
    assert(d.line==2 and u.world.dialog==d,d.path)
end
local u=run(-1)
local w=u.world
local d=advanceTo(u,'meirin99.dnh')
watch(u,d)
local change=w.tick
assert(d.eventStep==1)
mash(u,84)
assert(w.stage.m_nTTHStageResultStage>=0 and w.dialog==d and d.line==2)
local score=w.score
for i=1,7 do u:advance(0,1)end
pulse(u);assert(w.dialog==d)
release(u);pulse(u)
assert(not w.dialog)
local endOfStage=w.tick
local nextLine=advanceTo(u,'remilia0.dnh')
watch(u,nextLine)
local first=w.tick
-- After the protected opening the script controls ordinary Z spacing.
local step=nextLine.line
for i=1,5 do u:advance(0,1)end
pulse(u);assert(nextLine.line>step)
local directory=os.tmpname()
os.remove(directory)
assert(Replay.prepare(u.recording,w)and Replay.save(directory,1,'TEST',u.recording))
local t=assert(Replay.load(directory,1,true))
local sim=World.new(Replay.options(t,{},u.opts.testing))
local result
for tick=1,w.tick do
    result=Replay.step(t,sim)
    if tick==change then assert(sim.dialog and sim.dialog.eventStep==1)end
    if tick==change+84 then assert(sim.dialog and sim.score==score)end
    if tick==endOfStage then assert(not sim.dialog)end
    if tick==first then assert(sim.dialog and sim.dialog.line==2)end
end
assert(result=='end' and sim.score==w.score and sim.tick==w.tick)
os.remove(directory..'/ctc_01.rpy');os.remove(directory)
u:close()
print('PASS: story, mash, hold, score, new dialogue, movement and replay',change,endOfStage,first)
-- Explicit Ctrl keeps its original timings. In stage practice protect
-- the following clear menu against taps carried across the last line.
local v=run(0)
local old=advanceTo(v,'meirin99.dnh')
for i=1,1000 do
    v:advance(288,1)
    if v.scene=='cleared'then break end
end
assert(v.scene=='cleared'and v.recording and v.cursor==1)
mash(v,60)
assert(v.scene=='cleared')
release(v);v:advance(32,.125)
assert(v.scene=='title')
v:close()
print('PASS: Ctrl, stage-practice clear and fresh tap')
