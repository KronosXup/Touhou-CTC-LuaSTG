-- 2.01 probes. One call to stepCombat represents one simulation tick.
package.path='src/?.lua;'..package.path
local B,W=require('bridge'),require('world')
local A=B.api
local function world()
    local w=W.new{stage=-1,player=1,testing={safe=true}}
    w.stage.Stage1A=function()end
    return w,w.stage
end
local function close(x,y)
    assert(math.abs(x-y)<.001,tostring(x)..' vs '..tostring(y))
end
do
    local w,e=world()
    e:CreateShotA(0,224,120,10)
    e:SetShotDataA(0,0,12,0,0,-.4,0,17)
    e:SetShotDataA(0,30,A.NULL,A.NULL,.36,0,0,17)
    e:FireShot(0)
    local shot=w.shots[1]
    for i=1,40 do w:stepCombat()end
    close(shot.x,398)
    close(shot.speed,0);close(shot.angle,0)
    w:stepCombat();close(shot.angle,.36)
    local o=e:Obj_Create(A.OBJ_SHOT)
    e:Obj_SetPosition(o,145,70);e:ObjShot_SetGraphic(o,17)
    e:ObjShot_FadeDelete(o)
    assert(e:Obj_BeDeleted(o))
    for i=1,60 do w.tick=w.tick+1;w:stepCombat()end
    assert(#w.shots==1)
    e:CreateShot01(140,90,0,0,17,0)
    assert(e:GetEnemyShotCountEx(140.75,90.3,.5,A.ALL)==1)
    assert(e:GetEnemyShotCountEx(142.3,90.3,2,A.ALL)==1)
end
-- Branches are inserted out of order intentionally. The inner plan
-- has no direct FireShot call, but must still dispatch in chronological order.
do
    local w,e=world()
    for i=0,3 do
        e:CreateLaserA(i,i==0 and 120 or 0,i==0 and 100 or 0,0,12,158,5)
        e:SetLaserDataA(i,0,90,0,5,0,0);e:SetShotKillTime(i,76)
    end
    for i=2,0,-1 do e:AddShot(10,i,i+1,32)end
    e:FireShot(0)
    local changes={[11]=2,[20]=3,[29]=4,[77]=3,[86]=2,[95]=1,[104]=0}
    local expected=1
    for i=1,110 do
        w:stepCombat()
        expected=changes[i]or expected
        assert(#w.shots==expected,'beam branches at '..i)
    end
end
do
    local w,e=world()
    e:CreateLaserA(0,224,220,70,14,158,0)
    e:SetLaserDataA(0,0,90,0,0,0,0);e:SetShotKillTime(0,6)
    for i,t in ipairs{5,3}do
        e:CreateShotA(1,0,0,10)
        e:SetShotDataA(1,0,0,0,0,-1/60,1.7,17)
        e:AddShot(t,0,1,64)
    end
    e:FireShot(0)
    for i=1,34 do
        w:stepCombat()
        if i==4 then assert(#w.shots==2)end
    end
    assert(#w.shots==2)
    close(w.shots[1].x,224);close(w.shots[1].y,319.7)
    close(w.shots[2].y,316.3)
end
-- TimeStop called within the enemy callback freezes the current tick,
-- then the requested number of ticks. No catch-up step at release.
do
    local w,e=world()
    for _=1,165 do w:step(0)end
    local id=e:Obj_Create(A.OBJ_SHOT)
    e:Obj_SetPosition(id,224,120);e:ObjShot_SetGraphic(id,17);e:Obj_SetSpeed(id,2)
    for i=1,6 do w:step(0)end
    close(e:Obj_GetX(id),236)
    local main=e.MainLoop
    e.MainLoop=function(o)o:TimeStop(12,1,1,1);o.MainLoop=main end
    for _=1,13 do w:step(0);close(e:Obj_GetX(id),236)end
    w:step(0);close(e:Obj_GetX(id),238)
end
-- A script spawning an enemy at speed 3 on tick t sees spawn X
-- in the first MainTask, not two steps along the requested trajectory.
do
    local w,e=world()
    for _=1,165 do w:step(0)end
    local observed,main={},e.MainLoop
    e.MainLoop=function(o)
        local a=w.lookup[o:CreateEnemyFromFile('script/thc/s_07.dnh',176,128,3,0,1)]
        a.MainTask=function(actor)
            for _=1,5 do observed[#observed+1]=actor.x;coroutine.yield(1)end
        end
        o.MainLoop=main
    end
    for i=1,5 do
        w:step(0)
        assert(#observed==i)
        close(observed[i],176+3*(i-1))
    end
end
-- Aya fires a row on the first tick with zero speed. The 2.01
-- single-precision accumulator stops these two durations differently.
for _,duration in ipairs{44,59}do
    local w,e=world()
    e:SetPosition(142,120);e:SetSpeed(0)
    e:SetMovePositionHermite(208,120,132,0,0,0,duration)
    for _=1,duration-1 do w:move(e)end
    assert(e:GetSpeed()>0)
    local prev=e.x
    w:move(e)
    if duration==44 then
        assert(e:GetSpeed()>0 and e.x>prev)
        prev=e.x
        w:move(e)
    end
    assert(e:GetSpeed()==0 and e.x==prev)
end
print('PASS: Hermite stop tick, segmented shots, nested beams, clock, spatial queries, spawn order')
