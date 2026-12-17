-- Cross-check independent systems exposed by the 2.01 route & target probes.
package.path='src/?.lua;'..package.path
local Session=require('session')
local A=require('bridge').api
local function arena(p)
    local w=Session.new{stage=-1,player=p or 1,route=0,level=1,testing={safe=true}}.world
    w.stage.Stage1A=function(s)s:SetCommonDataEx(s.FLAN_CDNS,s.FLAN_CD_PLAYER_POWER,128)end
    for i=1,136 do w:step(0)end
    return w,w.stage
end
do
    local w,e=arena()
    local first=e:CreateEnemyBossFromFile('script/thc/youmua.dnh',224,0,0,0,0)
    local duplicate=e:CreateEnemyBossFromFile('script/thc/youmud.dnh',224,0,0,0,0)
    assert(duplicate==-1 and #w.enemies==1 and w.boss.id==first)
    w.boss.hp=0
    w:finishEnemy(w.boss)
    assert(w.boss.path=='script/thc/youmu1s.dnh')
end
do
    local w,e=arena()
    local function enemy()
        local id=e:CreateEnemyFromFile('script/thc/s_07.dnh',224,120,0,0,0)
        local o=w.lookup[id]
        o.Finalize=function(v)v.atEnd=v:GetLife()end
        return o
    end
    local a=enemy();local original=a.hp
    a:VanishEnemy();w:finishEnemy(a)
    assert(original>0 and a.atEnd==original)
    local b=enemy()
    b.hp=0;w:finishEnemy(b)
    assert(b.atEnd==0)
end
do
    local w,e=arena()
    local laser=e:Obj_Create(A.OBJ_LASER)
    local shot=e:Obj_Create(A.OBJ_SHOT)
    e:ObjShot_SetGraphic(shot,17)
    e:Obj_SetPosition(laser,415,15);e:Obj_SetAngle(laser,90)
    e:ObjLaser_SetLength(laser,450);e:ObjLaser_SetWidth(laser,30)
    e:Obj_SetPosition(shot,415,411)
    assert(e:Collision_Obj_Obj(shot,laser) and e:Collision_Obj_Obj(laser,shot))
    e:Obj_SetPosition(shot,365,411)
    assert(not e:Collision_Obj_Obj(shot,laser))
end
-- Radius 13 static target, power 128. Aim straight ahead, then offset.
-- The expected values are mean damage per tick, not a scripted multiplier.
local cases={
    {512,{1.686,1.637,4.200,4.200}},
    {520,{3.303,3.303,.600,.757}},
    {513,{3.400,3.100,3.875,3.411}},
    {517,{.600,1.233,3.165,2.758}}
}
for p,case in ipairs(cases)do
    local w,e=arena(p)
    local b=w.lookup[e:CreateEnemyFromFile('script/thc/s_07.dnh',224,120,0,0,0)]
    b.MainTask=function()end
    b:SetLife(99999);b:SetDamageRate(100,100)
    local life,lasers={},{}
    for t=0,1040 do
        if t==310 then b:SetX(256)elseif t==560 then b:SetX(224)elseif t==810 then b:SetX(235)end
        w:step((t>=60 and 32 or 0)+(t>=case[1]and 16 or 0))
        for _,o in ipairs(w.allies)do if o.laser then lasers[o.id]=true end end
        life[t]=b.hp
    end
    if p==4 then
        local count=0;for _ in pairs(lasers)do count=count+1 end
        assert(count==2,'beam was destroyed on contact')
    end
    for i,t in ipairs{{160,300},{360,520},{640,800},{850,1030}}do
        local rate=(life[t[1]]-life[t[2]])/(t[2]-t[1])
        assert(math.abs(rate-case[2][i])<.09,'machine '..p..' sample '..i..' damage '..rate)
    end
end
do
    local u=Session.new{stage=7,player=1,spell=120,level=0,testing={safe=true}}
    local w,first=u.world,nil
    for i=1,5000 do
        w:step(0)
        if w.boss then first=first or w.tick
        elseif first then
            assert(w.tick-first==3807,'spell timer and closing hold')
            print('PASS: stage 5 exclusivity, retreat, barrier reflection, 16 fire samples and spell duration')
            return
        end
    end
    error('missing practice end')
end
