-- Run the real draw order on a tiny display spy. No player, projectile or
-- texture is added to game data. The charge samples come from 2.01.
package.path='src/?.lua;'..package.path
local draws={}
local R={system='system',atlas='atlas',rgb=function(a,n)return n end,rgba=function()end}
local function noop()end
R.fill=noop;R.clip=noop;R.ortho=noop;R.frame=noop;R.endUnderlay=noop;R.startUnderlay=noop
R.pic=function(...)draws[#draws+1]={...}end
package.loaded.gfx=R
package.loaded.text={number=noop,print=noop}
local screen=require('screen')
local function record(id)draws[#draws+1]={id}end
local p={x=110.25,y=200.375,lives=3,bombs=3,focus=0,slow=true,inv=0,respawn=0,death=0}
local s={BackGround=noop,DrawTopObject=noop,DrawBottomObject=noop}
local w={status=true,p=p,player={DrawLoop=function()record('actor')end},
  stage=s,drawState={},enemies={},objects={},flares={},allies={{pic=1,x=143,y=170,angle=270,age=0,delay=0,ally=true}},
  shots={{pic=15,x=148,y=130,angle=270,age=0,delay=0}},items={},
  graze=0,points=0,score=0,nextExtend=100,tick=200,bomb={DrawLoop=function()record('bomb')end}}
screen.world(w)
local player,spell,ally,enemy,focus
for i,t in ipairs(draws)do
    if t[1]=='actor' then player=i end
    if t[1]=='bomb' then spell=i end
    if t[1]=='atlas' and t[2]==143 then ally=i end
    if t[1]=='atlas' and t[2]==148 then enemy=i end
    if t[1]=='art/focus.png' and t[4]==27 and t[5]==27 then
        assert(t[2]==p.x and t[3]==p.y and t[8]==255 and t[6]==10 and t[7]==10 and t[10]==1 and t[11]==1)
        focus=i
    end
end
assert(player<spell and spell<ally and ally<enemy and enemy<focus)
for _,k in ipairs{{5,21},{10,30},{15,37},{20,48},{25,57},{30,66},{35,75},{40,84},{60,96},{80,96},{120,96}}do
    R.bullet(w,{pic=15,x=120,y=120,age=1,angle=0,delay=k[1]-1})
    local glow=draws[#draws]
    assert(glow[1]=='builtin/shot.png' and glow[5]==223)
    -- Bright diameter of the non-black part of the 32 px charge sprite.
    assert(math.abs(28.6*glow[10]-k[2])<2.5)
end
-- Repainting a partial sample must not redraw a lost ship. Options,
-- existing volleys and the hit effect are independent of the ship.
R.effect=function(o)record(o.name)end
w.objects={{layer=3,vertex={1,2,3},name='option'}}
w.flares={{typ=7,x=p.x,y=p.y,r=96,angle=96,t=9,n=17}}
R.fadingAtlas='fading'
w.shots[1].missAlpha=.5
local function repaint(death,respawn,guard)
    p.death,p.respawn=death,respawn
    w.feedback=guard and {guard=true,objects={},allies={}}or nil
    draws={}
    screen.world(w)
    local actor,dot,satellite,rings,fade=false,false,false,{},false
    for _,t in ipairs(draws)do
        if t[1]=='actor'then actor=true end
        if t[1]=='option'then satellite=true end
        if t[1]=='art/focus.png' and t[4]==27 and t[5]==27 then dot=true end
        if t[1]=='builtin/effect.png'then
            assert(t[10]>t[11] and t[8]>0 and t[8]<255)
            rings[#rings+1]=t[9]
        end
        if t[1]=='fading' and t[2]==148 and t[8]==127.5 then fade=true end
    end
    assert(satellite and #rings==2 and rings[1]~=rings[2] and fade)
    assert(actor==dot)
    return actor
end
assert(not repaint(9,0))
assert(not repaint(0,59))
assert(repaint(9,0,true))
assert(repaint(0,0))
print('PASS: focus, sprite visibility, deathbomb feedback, options, hit rings and shot draw order')
