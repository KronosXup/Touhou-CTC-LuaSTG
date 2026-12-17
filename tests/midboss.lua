-- Render the real title-independent stage scripts. Check paint calls and
-- timing separately: living invisible enemies still produce the right counts.
package.path='src/?.lua;'..package.path
local function noop()end
local modes={}
lstg=setmetatable({
    Color=function(a)return a end,
    GetFPS=function()return 60 end,
    SetTextureSamplerState=function(f,m)modes[f]=m end,
},{__index=function()return noop end})
local R=require('gfx')
local screen=require('screen')
local Session=require('session')
local black,actor,rings,maps,clocks,clockSprites,kedama
local function reset()
    black,actor,rings,maps,clocks,clockSprites,kedama=0,0,0,0,0,0,0
end
reset()
local fill,graphic,plane,clock=R.fill,R.graphic,R.plane,R.spellClock
local atlas='script/thc/image/char/dot/zako_kedama.png'
function R.fill(x,y,w,h,a,c)
    if x==32 and y==16 and w==384 and h==448 and a==255 and (not c or c==0)then black=black+1 end
    return fill(x,y,w,h,a,c)
end
function R.graphic(e,...)
    if e.isBoss and e.postEnd then actor=actor+1 end
    return graphic(e,...)
end
function R.plane(e,...)
    if e==e.w.stage then maps=maps+1 end
    return plane(e,...)
end
function R.spellClock(e)
    if e.bonus>0 then clocks=clocks+1 end
    return clock(e)
end
function lstg.RenderTexture(f,mode,v)
    if f=='builtin/effect.png' and mode=='mul+add' and v[4]==0 then rings=rings+1 end
    if f=='builtin/magiccircle.png' then clockSprites=clockSprites+1 end
    if f==atlas then
        assert(modes[f]=='linear+wrap','transparent right edge of kedama sheet')
        kedama=kedama+1
    end
end
local function paint(w)
    R.frame();screen.world(w);R.finish()
end
local function world(route,level,stage)
    return Session.new{stage=stage or -1,player=route+1,route=route,level=level,
        seed=897201,graphics=R,testing={safe=true}}.world
end
R.init()
-- Parent damage changes the order in which power items are collected.
-- Synchronise to the actual defeat, then check all 25 exit frames.
for _,t in ipairs{{3,1,'mimaa1'},{1,1,'mokou1'},{2,1,'lily1'},{3,2,'mimaa1s'}}do
    local w=world(t[1],t[2])
    for i=1,4500 do
        w:step(32)
        if w.boss and w.boss.postEnd then break end
    end
    local b=w.boss
    assert(b and b.path=='script/thc/'..t[3]..'.dnh' and b.postEnd==w.tick+25,t[3])
    local spell=t[2]==2
    assert((b.bonus>0)==spell and b.exitBurst and b.exitBurst.typ==9,b.path)
    for dt=0,24 do
        assert(w.boss==b and not b.final and not b.dead)
        reset();paint(w)
        assert(black==(spell and 1 or 0),b.path..' wrong backdrop')
        assert(actor>0,b.path..' lost midboss sprite')
        if not spell and t[1]==3 then assert(maps>0,b.path..' lost bamboo')end
        if dt>=4 then assert(rings>0,b.path..' missing rings')end
        if spell then assert(clocks==1 and (dt>4 or clockSprites>0))end
        local age=b.exitBurst.t
        paint(w)
        assert(b.exitBurst.t==age and b.postEnd==w.tick+25-dt)
        w:step(32)
    end
    assert(b.final and w.boss~=b and not w.lookup[b.id])
    reset();paint(w);assert(black==0 and actor==0)
    for i=1,40 do w:step(32)end
    for _,f in ipairs(w.flares)do assert(f~=b.exitBurst)end
end
-- In native 3D (no shooting), four rotating white kedama enter from the
-- left. The script reads the 32px cell at x=128 on a 128px sheet.
local w=world(3,1,2)
for i=1,520 do w:step(0)end
assert(#w.enemies==4)
reset();paint(w)
assert(kedama==4)
for _,e in ipairs(w.enemies)do
    assert(e.path=='script/thc/g_02.dnh' and e.draw.l==128 and e.draw.r==160 and e.draw.t==0)
end
print('PASS: 1B/C/D nonspell and 1D Hard spell exits, redraws, 3D kedama sampler and draw count')
