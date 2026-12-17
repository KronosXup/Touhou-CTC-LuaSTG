-- Boundaries sampled from 2.01 at player (224,400), hit 0.5 / graze 40.
-- The four columns are first/last graphic, farthest graze, farthest hit
-- on a 0.25 px grid with a stationary downward-facing shot.
package.path='src/?.lua;'..package.path
local W=require('world')
local A=require('bridge').api
local w=W.new{stage=-1,level=1,route=0,player=1}
local e=w.stage
local function reset()
    w.p.death=0;w.p.inv=0;w.graze=0
    w.shots={};w.flares={};w.lookup={}
end
local function step()
    w.tick=w.tick+1;w:stepCombat()
end
local function contact(pic,angle,offset,hit,graze,kept)
    reset()
    e:CreateShot01(224+offset,400,0,angle,pic,0)
    step()
    assert((w.p.death>0)==hit and (w.graze>0)==graze,
        ('contact %d @ %g, dx %g, death %d graze %d'):format(pic,angle,offset,w.p.death,w.graze))
    if kept then assert(#w.shots==1)end
end
local groups={
    {1,24,20.25,3.25},{25,32,21,6.25},{33,104,20.25,3.25},
    {105,112,21.25,7.25},{113,120,21,6.25},{121,128,20.25,3.25},
    {129,136,21.25,7.25},{137,152,20.25,4.25},{153,161,20.5,5.25},
    {162,164,20.25,3.25},{165,172,27,18.25},{173,180,20.25,3.25},
    {181,184,21,6.25},{185,204,20.25,3.25},{205,208,21.25,7.25},
    {209,212,21,6.25},{213,216,20.25,3.25},{217,222,21.25,7.25},
    {223,224,26.5,17.25},{225,232,21,6.25},{233,248,20.25,3.25},
    {251,253,20.25,3.25},{254,254,20,2.5},{255,255,34.75,28.25}
}
local count=0
for _,g in ipairs(groups)do
    for id=g[1],g[2]do
        contact(id,90,g[3]+.25,false,false)
        contact(id,90,g[3],false,true)
        contact(id,90,g[4]+.25,false,true)
        contact(id,90,g[4],true,false,g[4]>6)
        count=count+1
    end
end
assert(count==253)
for _,id in ipairs{33,40,164,185,188}do
    contact(id,0,6.4,true,false,true)
    contact(id,180,6.4,false,true)
    contact(id,0,23.2,false,true)
    contact(id,180,23.2,false,false)
end
contact(254,0,21.4,true,false,true)
contact(254,180,56.4,true,false,true)
contact(254,180,40,false,true)
contact(254,180,64,false,false)
local function frames(n,death,expected)
    local cursor=1
    for i=0,n-1 do
        local score=w.graze
        step()
        assert((w.p.death>0)==(i==death),'hit at '..i..', expected '..tostring(death))
        assert(w.graze-score==(i==expected[cursor]and 1 or 0),'graze at '..i)
        if w.graze>score then cursor=cursor+1 end
        if w.p.death>0 then break end
    end
    assert(cursor==#expected+1 and (not death or w.p.death>0))
end
for _,delay in ipairs{0,1,5,10,24}do
    reset()
    e:CreateShot01(184,400,2,0,17,delay)
    frames(51,delay+18,{delay+9})
    reset()
    e:CreateLaser01(184,410,2,0,150,18,158,delay)
    frames(120,nil,{delay+29,delay+40,delay+60,delay+80})
end
local function beam(x,y,angle,length,delay)
    reset()
    local id=e:Obj_Create(A.OBJ_LASER)
    e:Obj_SetPosition(id,x,y);e:Obj_SetAngle(id,angle)
    e:ObjLaser_SetLength(id,length);e:ObjLaser_SetWidth(id,16)
    e:ObjLaser_SetSource(id,false);e:ObjShot_SetGraphic(id,158)
    e:ObjShot_SetDelay(id,delay)
    return id
end
beam(224,300,90,180,14)
frames(80,22,{})
beam(234,300,90,180,14)
frames(88,nil,{22,40,60,80})
beam(207,400,0,150,0)
frames(15,nil,{})
beam(206,400,0,150,0)
frames(15,8,{})
for _,life in ipairs{17,18,49,50}do
    reset()
    e:CreateLaserA(0,124,412,200,24,158,0)
    e:SetLaserDataA(0,0,0,0,0,0,0);e:SetShotKillTime(0,life);e:FireShot(0)
    frames(69,nil,life<18 and {}or life<30 and {8}or life<50 and {8,20}or {8,20,40})
end
for _,obj in ipairs{false,true}do
    reset()
    if obj then
        local id=e:Obj_Create(A.OBJ_SINUATE_LASER)
        e:Obj_SetPosition(id,144,412);e:Obj_SetSpeed(id,2)
        e:ObjSinuateLaser_SetLength(id,25);e:ObjSinuateLaser_SetWidth(id,18)
        e:ObjShot_SetGraphic(id,158);e:ObjShot_SetDelay(id,6)
    else
        e:CreateLaserC(0,144,412,18,25,158,6)
        e:SetLaserDataC(0,0,2,0,0,0,0)
        e:SetShotKillTime(0,100);e:FireShot(0)
    end
    frames(132,nil,{43,46,66})
end
assert(e:Collision_Line_Circle(120,100,140,100,49,122,108,.5))
assert(not e:Collision_Line_Circle(120,100,140,100,49,122,109,.5))
print('PASS: 253 shot graphics, oriented contacts, delays, static, moving and curved lasers')
