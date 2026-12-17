-- Positions and timings sampled in a separate, instrumented 2.01 copy.
package.path='src/?.lua;'..package.path
local W=require('world')
local B=require('bridge')
local A=B.api
local function arena()
    local w=W.new{stage=-1,level=1,route=0,player=1,testing={safe=true}}
    w.p.hit=0
    return w,w.stage
end
local function step(w,n)
    for i=1,n do w.tick=w.tick+1;w:stepCombat()end
end
local function close(x,v)
    assert(math.abs(x-v)<1e-6,('%.10f vs %.10f'):format(x,v))
end
-- The actor reads its own current position. A newly created dependent
-- sees the original position at Initialize, then the advanced one at tick 1.
do
    local w=arena()
    local p=B.new(w,'script/thc/s_07.dnh','',146,150,2,0)
    local c=setmetatable({parent=p},{__index=A})
    p.born=w.tick
    local seen={}
    function p:MainLoop()seen[#seen+1]=self:GetX()end
    assert(c:GetEnemyX()==146)
    for i=1,4 do
        w:enemyFrame(p)
        assert(seen[i]==144+2*i and c:GetEnemyX()==146+2*i)
        assert(p:GetX()==c:GetEnemyX() and p:GetY()==150)
        w.tick=w.tick+1
    end
    p:SetPosition(197,215)
    w:enemyFrame(p)
    assert(p:GetX()==197 and p:GetY()==215 and p:GetSpeed()==0)
end
-- The Hermite sampler rounds each basis coefficient, then each pair.
for _,v in ipairs{
    {0,0,224,116,400,30,0,0,44,14,97.9108657836914,53.7263412475586},
    {376,56,120,56,0,0,0,0,210,171,144.3251953125,56},
    {89.07,33.08,224,116,320,45,120,90,81,77,223.330017089844,109.378929138184}
}do
    local w=arena()
    local e=B.new(w,'script/thc/s_07.dnh','',v[1],v[2],0,0)
    e:SetMovePositionHermite(unpack(v,3,9))
    for i=1,v[10]do w:move(e)end
    close(e.x,v[11]);close(e.y,v[12])
end
do
    local w,e=arena()
    e:CreateShot01(223.999908447266,380,0,0,17,0)
    assert(e:GetEnemyShotCountEx(224,400,20,A.ALL)==1)
    e:CreateShot01(224.004,380,0,0,17,0)
    assert(e:GetEnemyShotCountEx(224,400,20,A.ALL)==1)
    e:CreateShotA(0,180,90,3.8)
    e:SetShotDataA(0,0,2,-450,0,0,0,17)
    e:FireShot(0)
    local o=w.shots[3]
    step(w,3);assert(o.y==90 and o.age==0)
    step(w,1);close(o.y,88);close(o.angle,-90)
    step(w,1);close(o.y,86);close(o.angle,270)
end
for _,v in ipairs{
    {90,.1,224.5,291.250671386719},
    {236.7,4.655,-56.626960754395,-147.725341796875},
    {1422.2,1.6,392.074768066406,226.447494506836}
}do
    local w,e=arena()
    local id=e:Obj_Create(A.OBJ_SHOT)
    e:Obj_SetAutoDelete(id,false)
    e:Obj_SetPosition(id,224.5,280.25)
    e:Obj_SetAngle(id,v[1]);e:Obj_SetSpeed(id,v[2])
    step(w,110)
    close(e:Obj_GetX(id),v[3]);close(e:Obj_GetY(id),v[4])
end
-- Two independently observed XY launches on either side of the
-- counter boundary. The radius also catches drift in the X component.
for _,v in ipairs{
    {212.4337616,155.9048462,.08269166946,379,0},
    {227.8296356,155.4162598,-.0533682331,382,1}
}do
    local w,e=arena()
    e:CreateShotA(0,v[1],v[2],8)
    e:SetShotDataA_XY(0,0,v[3],-1.6,0,1.6/135,0,10,26)
    e:FireShot(0)
    step(w,v[4]+8)
    assert(e:GetEnemyShotCountEx(224,400,20,A.ALL)==v[5])
end
-- A travelling laser is retired using the two moving endpoints.
for _,v in ipairs{
    {341.2226257324,368.7934570312,4,45,120,0,58},
    {60.1778717041,255.9623260498,4,175,120,10,49},
    {107.8774032593,111.4065551758,5,225,175,10,69},
    {365.7595825195,334.2451171875,5,1111.1500244141,175,0,49},
    {360,240.1000061035,1.5,0,40,0,66},
    {31.999,120,3,0,96,0,1},
    {417,120,3,180,96,0,1}
}do
    local w,e=arena()
    e:CreateLaser01(v[1],v[2],v[3],v[4],v[5],10,17,v[6])
    step(w,v[7]-1);assert(#w.shots==1,v[4])
    step(w,1);assert(#w.shots==0,v[4])
end
do
    local w,e=arena()
    e.x,e.y=140,120
    e:CreateLaserB(0,0,15,158,15)
    e:SetLaserDataB(0,0,10,60,0,0,10,90,0)
    e:SetShotKillTime(0,35);e:FireShot(0)
    step(w,1);close(w.shots[1].x,200);close(w.shots[1].y,120)
    step(w,1);assert(e:GetEnemyShotCountEx(199,130,1,A.ALL)==1)
end
-- A nested shrinking laser can be at zero length before its timer expires.
do
    local w,e=arena()
    for k=0,3 do
        e:CreateLaserA(k,k==0 and 120 or 0,k==0 and 100 or 0,0,12,158,0)
        e:SetLaserDataA(k,0,90,0,5,0,0)
        e:SetLaserDataA(k,30,A.NULL,0,-5,0,0)
        e:SetShotKillTime(k,76)
    end
    for k=2,0,-1 do e:AddShot(10,k,k+1,32)end
    e:FireShot(0)
    for tick=1,104 do
        step(w,1)
        for j,interval in ipairs{{1,76},{11,85},{20,94},{29,103}}do
            local expected=tick>=interval[1]and tick<=interval[2]and 1 or 0
            assert(e:GetEnemyShotCountEx(120,100+(j-1)*32,5,A.ALL)==expected)
        end
    end
end
for _,kind in ipairs{A.OBJ_LASER,A.OBJ_SHOT}do
    local w,e=arena()
    local id=e:Obj_Create(kind)
    e:Obj_SetPosition(id,110,140);e:ObjShot_SetGraphic(id,158)
    if kind==A.OBJ_LASER then e:ObjLaser_SetLength(id,160)end
    step(w,30)
    e:ObjShot_FadeDelete(id)
    local n=kind==A.OBJ_LASER and 11 or 60
    for i=0,n-1 do
        if i==6 then e:Obj_Delete(id)end
        e:Obj_SetPosition(id,110+3*i,140+2*i)
        assert(e:Obj_BeDeleted(id) and e:Obj_GetX(id)==110+3*i)
        assert(#w.shots==1 and not w.shots[1].hit)
        step(w,1)
    end
    assert(#w.shots==0 and not w.lookup[id])
end
-- Shots fired in the first two ticks keep moving during the 25-tick boss hold.
for _,deadline in ipairs{false,true}do
    local w=arena()
    local b=B.new(w,'script/thc/s_07.dnh','',210,180,2,0)
    b.isBoss=true;b.born=0;b.hp=0;b.timeout=deadline;b.bonus=0
    w:id(b);w.boss=b;w.enemies={b}
    b.MainLoop=function()end;b.Finalize=function()end
    B.spawn(b,function(s)
        while true do
            s:CreateShot01(120,180,2,0,17,0)
            coroutine.yield(1)
        end
    end)
    local function frame()
        w.tick=w.tick+1;w:enemyFrame(b);w:stepCombat()
    end
    frame()
    if deadline then assert(b.timeoutClear);frame()end
    assert(b.postEnd==w.tick+25 and #w.shots==0)
    for i=1,24 do
        frame()
        assert(b:GetX()==210 and #w.shots==math.min(2,i))
        close(w.shots[1].x,120+2*i)
    end
    frame()
    assert(b.final and not w.boss and #w.shots==0)
end
print('PASS: emitter order, motion, delays, beam paths, fade handles and closing shots')
