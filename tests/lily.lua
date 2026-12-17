-- Actual 1C stage, two difficulties. Use the real renderer with an inert
-- output device. Lily's warp changes the sprite scale/opacity each tick.
package.path='src/?.lua;'..package.path
local function noop()end
lstg=setmetatable({Color=function(a)return a end,GetFPS=function()return 60 end},{__index=function()return noop end})
local R=require('gfx')
local screen=require('screen')
local S=require('session')
local plane,graphic=R.plane,R.graphic
local bg,flowers,sprite
function R.plane(o,...)
    if o==o.w.stage then flowers=flowers+1 end
    return plane(o,...)
end
function R.graphic(o,...)
    if o.path=='script/thc/lily1s.dnh' then
        local d=o.draw
        if d==o.backgroundDraw then
            assert(d.file:lower():match('bamboo.png$'))
            assert(not bg and (d.sx or 1)==1 and (d.sy or 1)==1)
            bg=d.a
        else sprite=d end
    end
    return graphic(o,...)
end
R.init()
for _,level in ipairs{2,3}do
    local w=S.new{stage=-1,level=level,player=3,route=2,testing={safe=true},seed=897201,graphics=R}.world
    local spell,first,hold,warp,ring
    for i=1,6800 do
        w:step(32)
        local b=w.boss
        if b and b.path=='script/thc/lily1s.dnh'then
            first=first or i
            spell=b
            local t=i-first
            if t<=125 then
                flowers,bg,sprite=0,nil,nil
                R.frame();screen.world(w);R.finish()
                assert(sprite and b.draw==sprite and b.draw~=b.backgroundDraw)
                if sprite.a==0 or (sprite.sy or 1)<.5 then warp=true end
                if t<56 then
                    assert(b.bonus==0 and not bg and flowers>0,t)
                else
                    assert(b.bonus>0 and flowers==0,t)
                    assert(bg==math.min(255,math.floor((t-55)*255/60)),t)
                end
                if t==10 then
                    for _,f in ipairs(w.flares)do
                        if f.typ==10 and f.n==60 and f.alphaStep==4.25 then ring=f end
                    end
                    assert(ring and ring.t==12)
                elseif t==60 then assert(ring.dead)end
            end
            if b.postEnd then hold=hold or i end
        end
        if hold then
            if i>=hold+20 then
                for _,f in ipairs(w.flares)do assert(f.typ~=10 and not(f.typ==1 and f.n>60))end
            end
            if i==hold+25 then assert(spell.final and w.boss~=spell)end
            if i>=hold+64 then
                for _,f in ipairs(w.flares)do assert(f~=spell.exitBurst)end
            end
            if i>=hold+150 then break end
        end
    end
    assert(warp and first and hold and spell.final)
end
print('PASS: both 1C warp transitions, flower field, spell background, ring and shadow lifetimes')
