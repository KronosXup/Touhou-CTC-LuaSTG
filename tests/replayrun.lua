-- End-to-end recording, including the transition from one stage to
-- another. Use an empty, disposable directory for exported test tapes.
package.path='src/?.lua;'..package.path
local Session=require('session')
local R=require('replay')
local Files=require('savefile')
local stage=tonumber(arg[1]) or 0
local level=tonumber(arg[2]) or 0
local route=tonumber(arg[3]) or 0
local player=tonumber(arg[4]) or 1
local spell=tonumber(arg[5]) or 0
local slot=tonumber(arg[6]) or 1
local dir=arg[7]or os.tmpname()
local maxTicks=tonumber(arg[8])or 198000
if not arg[7]then os.remove(dir)end
Files.mkdir(dir)
local filename=('%s/ctc_%02d.rpy'):format(dir,slot)
assert(not io.open(filename,'rb'),'use a fresh test directory')
local function tap(u,...)
    for _,k in ipairs({...})do u:advance(k,1);u:advance(0,1)end
end
local function digest(w)
    local ship=w.p
    local values={w.tick,w.seed,w.score,w.graze,w.points,w.misses,ship.lives,ship.bombs,ship.inv,
        w.player.m_nInYanGauge or 0,#w.enemies,#w.allies,#w.shots,#w.objects,#w.items,#w.flares,
        w.stage:GetPhase(),w.stage.m_nScenario,w.boss and w.boss.path or '-',
        w.boss and w.boss.hp or 0,w.dialog and w.dialog.text or '-'}
    for _,group in ipairs{w.shots,w.enemies,w.allies}do
        for i=1,#group,math.max(1,math.floor(#group/5))do
            local o=group[i]
            values[#values+1]=('%.7g,%.7g'):format(o.x,o.y)
        end
    end
    return table.concat(values,':')
end
local function draw(w)
    local s=w.stage
    s:BackGround();s:DrawBottomObject()
    for _,e in ipairs(w.enemies)do
        if e.BackGround then e:BackGround()end
        if e.DrawLoop then e:DrawLoop()end
    end
    if w.player.DrawLoop then w.player:DrawLoop()end
    if w.bomb and w.bomb.DrawLoop then w.bomb:DrawLoop()end
    s:DrawTopObject()
end
local testing={safe=not os.getenv('RISK')}
local u=Session.new{stage=stage,level=level,route=route,player=player,spell=spell,replayDir=dir,
    seed=738492,testing=testing}
local w=u.world
local check,mark={},{}
for i=1,maxTicks do
    local key=288
    if i%781==0 then key=key+128 end
    if i%2903==0 then key=key+64 end
    if i%512<39 then key=key+1 elseif i%512<78 then key=key+2 end
    if i%250>=175 then key=key+16 end
    u:advance(key,1)
    assert(u.world==w,'unexpected return to title')
    if w.tick%103==0 then check[w.tick]=digest(w)end
    if w.ended or stage==7 and w.stage.m_nSpellPracticeRetryTime>=0 then break end
    if i%39==0 then draw(w)end
end
check[w.tick]=digest(w)
local origin=u.scene
local finish,x,y=w.tick,w.p.x,w.p.y
local spellDone=u.recording.sealed
if spellDone then
    assert(stage==7)
    for i=1,30 do u:advance(0,1)end
    assert(u.recording.count==finish)
    tap(u,4,32)
elseif origin=='play'then tap(u,512,8,8,32,4,32)
elseif origin=='lost'then tap(u,8,8,32)
elseif origin=='cleared'then tap(u,8,32)
else error(origin)end
assert(u.replayMenu.page=='slots')
for i=2,slot do tap(u,8)end
tap(u,32,32,4,1,32)
assert(u.replayMenu.rows[slot].h.count==finish)
tap(u,64)
if spellDone then
    assert(u.scene=='play'and w.stage.m_nSpellPracticeMenuRetry==2)
    tap(u,2048)
elseif origin=='lost'or origin=='cleared'then
    assert(u.scene==origin);tap(u,64)
end
assert(u.scene=='title')
for _=1,198 do u:advance(0,1)end
tap(u,8,8,8,32)
for i=2,slot do tap(u,8)end
tap(u,32)
local t=u.replayMenu.tape
assert(t.h.count==finish and t.h.player==player and t.h.spell==spell)
for i,r in ipairs(t.marks)do mark[i]=('%d@%d'):format(r.stage,r.frame)end
print('REC',stage,level,route,player,spell,finish,w.score,w.misses,origin,table.concat(mark,','))
io.flush()
local function play()
    u:advance(32,1)
    local sim=u.world
    local prior=sim.tick
    for i=1,250000 do
        if u.scene=='replayEnd'then break end
        assert(u.scene=='play'or u.scene=='seek',u.scene)
        u:advance(0,1)
        if check[sim.tick]and sim.tick~=prior then
            local actual=digest(sim)
            assert(actual==check[sim.tick],('drift %d\n%s\n%s'):format(sim.tick,check[sim.tick],actual))
        end
        if sim.tick~=prior and sim.tick%61==0 and u.scene=='play'then draw(sim)end
        prior=sim.tick
    end
    assert(u.scene=='replayEnd'and u.playback.outcome=='end'and sim.tick==finish)
    assert(sim.p.x==x and sim.p.y==y)
    tap(u,64)
end
play()
if #t.marks>1 and not os.getenv('SKIPSEEK')then
    tap(u,32,4)
    u:advance(32,1);assert(u.scene=='seek')
    u:advance(0,1);u:advance(512,1)
    assert(u.scene=='replay'and not u.playback)
    tap(u,0,32,4)
    play()
end
assert(u.replayMenu.page=='browse'and not u.playback)
if not arg[7]then os.remove(filename);os.remove(dir)end
u:close()
print('PASS',stage,level,route,player,spell,finish,w.score,w.misses,origin,table.concat(mark,','))
