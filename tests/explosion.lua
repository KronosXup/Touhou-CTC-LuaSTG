-- Timings and radius checked against Explosion01 on a black 2.01 playfield.
package.path='src/?.lua;'..package.path
local function noop()end
local calls={}
local R=setmetatable({system='system',atlas='atlas',pic=function(...)calls[#calls+1]={...}end},
    {__index=function()return noop end})
package.loaded.gfx=R
package.loaded.text={number=noop,print=noop}
local screen=require('screen')
local W=require('world')
local w=W.new{stage=-1,player=1,testing={safe=true}}
local e=w.stage
e.BackGround=noop;e.DrawTopObject=noop;e.DrawBottomObject=noop
w.objects={};w.enemies={};w.shots={};w.allies={};w.items={};w.flares={}
w.status=false;w.renderFrame=false;w.player.DrawLoop=noop
local function paint()
    calls={};screen.world(w)
    local out={}
    for _,pic in ipairs(calls)do
        if pic[1]=='builtin/effect.png'then out[#out+1]=pic end
    end
    return out
end
for _,q in ipairs{
    {126,146,12.75,.05,20},{302,146,8.5,.05,30},{224,198,17,.12,15},
    {224,198,2,.2,15},{224,198,4.25,.15,60},{224,198,5,.03,60},
    {413.375,340.75,25.5,.1,10},{-12,4,17,.15,15},
}do
    local x,y,drop,growth,life=unpack(q)
    e:Explosion01(unpack(q))
    for n=0,life+2 do
        w.tick=w.tick+1;w:stepCombat()
        local pics=paint()
        if n>0 and n<=life and 255-n*drop>0 then
            assert(#pics==1)
            local p=pics[1]
            assert(p[2]==x and p[3]==y and p[4]==0 and p[5]==0)
            assert(math.abs(p[10]-n*growth)<1e-6 and p[10]==p[11])
            assert(p[8]==math.floor(255-drop*n))
            assert(paint()[1][8]==p[8])
        else assert(#pics==0)end
    end
    assert(#w.flares==0)
end
-- No long-lived top-edge circles after a wave of shadow explosions.
for i=1,80 do e:Explosion01(338+i,90+i,8.5,.05,30)end
w:burst(200,108,16,61,9)
for n=1,31 do w:stepCombat()end
assert(#w.flares==1 and w.flares[1].typ==9)
print('PASS: Explosion01 position, duration, fade, growth, redraws and independent exit rings')
