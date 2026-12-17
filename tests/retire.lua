-- 2.01 scripted deletion, fade and ordinary miss probes.
package.path='src/?.lua;'..package.path
local W=require('world')
local A=require('bridge').api
local function empty()
    local w=W.new{stage=-1,player=1,level=1,route=0}
    local e=w.stage
    e.Stage1A=function()end
    for i=1,311 do w:step(0)end
    return w,e
end
do
    local w,e=empty()
    local main,actor,ended=e.MainLoop
    e.MainLoop=function(o)
        local id=o:CreateEnemyFromFile('script/thc/s_07.dnh',90,114,2,0,0)
        actor=w.lookup[id]
        actor.MainTask=function(b)coroutine.yield(20);b:VanishEnemy()end
        actor.Finalize=function(b)ended={b:GetX(),b.w.tick}end
        o.MainLoop=main
    end
    for i=1,21 do w:step(0)end
    assert(actor.x==130 and not ended and not actor.dead)
    local left=w.tick
    w:step(0)
    assert(ended[1]==132 and ended[2]==left+1 and actor.final)
end
do
    local w,e=empty()
    e:CreateShotA(0,385,120,0)
    e:SetShotDataA(0,0,5,0,0,0,0,17)
    e:SetShotKillTime(0,28);e:FireShot(0)
    local s=w.shots[1]
    for i=1,6 do w:step(0)end
    e:DeleteEnemyShot(A.ALL)
    for i=1,59 do
        w:step(0)
        assert(not s.dead and s.x==415+5*i and not s.hit)
    end
    w:step(0);assert(s.dead)
end
-- Hit on tick 25. The first sweep removes pellet handles before
-- tick 44. The first surviving emission is on tick 100, one tick
-- before the ship reappears. Check both delayed and ordinary fire.
for _,delay in ipairs{0,20}do
    local w,e=empty()
    local ids={}
    for tick=0,225 do
        if tick>=14 and tick<220 then
            local id=e:Obj_Create(A.OBJ_SHOT)
            e:Obj_SetPosition(id,63+(tick-14)%45,82+math.floor((tick-14)/45)*6)
            e:ObjShot_SetGraphic(id,17);e:ObjShot_SetDelay(id,delay)
            ids[tick]=id
        end
        if tick==25 then e:CreateShot01(224,400,0,0,17,0)end
        if tick==43 then assert(not e:Obj_BeDeleted(ids[14]))end
        if tick==44 then assert(e:Obj_BeDeleted(ids[41])and not e:Obj_BeDeleted(ids[42]))end
        if tick==45 then assert(e:Obj_BeDeleted(ids[42]))end
        if tick==102 then assert(e:Obj_BeDeleted(ids[99])and not e:Obj_BeDeleted(ids[100]))end
        if tick==103 then assert(#w.shots==62)end
        w:step(0)
    end
    assert(w.misses==1 and w.p.lives==2)
    assert(#w.shots==120 and w.lookup[ids[100]] and not w.lookup[ids[99]])
end
do
    local w,e=empty()
    local function make(kind,override)
        local id=e:Obj_Create(kind)
        e:Obj_SetPosition(id,96,136);e:Obj_SetAngle(id,90)
        e:ObjShot_SetGraphic(id,158)
        if override~=nil then e:ObjShot_SetBombResist(id,override)end
        if kind==A.OBJ_LASER then e:ObjLaser_SetLength(id,130);e:ObjLaser_SetWidth(id,18)end
        return w.lookup[id]
    end
    local item=make(A.OBJ_SHOT,true)
    local persistent=make(A.OBJ_LASER)
    local short=make(A.OBJ_LASER,false)
    local normal=make(A.OBJ_SHOT)
    e:CreateLaser01(96,136,1,90,64,18,158,0)
    local moving=w.shots[#w.shots]
    for tick=0,115 do
        if tick==25 then e:CreateShot01(224,400,0,0,17,0)end
        if tick==44 then
            assert(short.clearFrames==10 and normal.clearFrames==59)
            assert(e:Obj_BeDeleted(short.id) and not short.dead)
        end
        if tick==53 then assert(short.clearFrames==1)end
        if tick==54 then assert(short.dead and not normal.dead)end
        if tick==103 then assert(moving.dead and normal.dead)end
        w:step(0)
    end
    assert(not persistent.dead and not persistent.clearFrames and w.lookup[persistent.id])
    assert(not item.dead and item.hit and not item.clearFrames)
end
print('PASS: retreat position, offscreen fade, 412 spawns across two misses, immune and vulnerable lasers')
