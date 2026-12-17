-- Repeatable hit at the 2.01 reference position. Keep Shift and fire held
-- through the border, confirmed miss and return to the playfield.
package.path='src/?.lua;'..package.path
local Session=require('session')
local A=require('bridge').api
local function hit(player,full)
    local w=Session.new{stage=-1,player=player,route=0,level=1}.world
    w.stage.Stage1A=function(e)
        e:SetCommonDataEx(e.FLAN_CDNS,e.FLAN_CD_PLAYER_POWER,64)
        w.data.__THC_TEMP.ITEM_HAKUREI=100
        if full then e:SetCommonDataEx(e.CL_CDNS_TEMP,e.CL_CD_PLAYER_INYAN_GAUGE_DEFAULT,255)end
    end
    for i=1,311 do
        if i==164 then w.p.x,w.p.y=148,328 end
        w:step(i<162 and 0 or i<195 and 16 or 48)
    end
    local p,e=w.p,w.stage
    local grace=p.grace
    assert(p.hit==.5 and p.slow)
    e:CreateShot01(72,120,.5,90,17,0)
    local old=w.shots[#w.shots]
    e:CreateShot01(p.x,p.y,0,0,17,0)
    w:step(48)
    assert(p.death==grace and w.impactShot and w.impactShot.dead)
    assert(#w.shots==1 and w.shots[1]==old and w.misses==0)
    return w,old,grace
end
local function ring(w)
    for _,f in ipairs(w.flares)do if f.typ==7 then return f end end
end
local function options(w)
    local n=0
    for _,o in ipairs(w.objects)do
        if o.owner==w.player and o.kind==A.OBJ_EFFECT and not o.dead then n=n+1 end
    end
    assert(n>=2,'lost options')
end
for _,full in ipairs{false,true}do
    for player=1,4 do
        local w,old,grace=hit(player,full)
        local p=w.p
        assert(grace==(full and 60 or ({16,15,12,15})[player]))
        local f=assert(ring(w))
        assert(f.x==148 and f.y==328)
        for i=1,grace-1 do
            w:step(50)
            assert(p.death==grace-i and p.respawn==0 and p.lives==3)
            assert(not old.missFade and not w.impactShot and w.misses==0)
            assert(p.x==148 and p.y==328 and not not ring(w)==(i<16))
            options(w)
        end
        w:step(50)
        assert(p.death==0 and p.respawn==60 and p.lives==2 and w.misses==1)
        assert(old.missFade and not old.hit and not old.missAlpha)
        local y=old.y
        local fresh,alpha=nil,1
        for t=1,59 do
            if t==32 then
                w.stage:CreateShot01(323,275,0,0,73,0)
                fresh=w.shots[#w.shots]
            end
            w:step(50)
            assert(p.respawn==60-t and p.x==148 and p.y==328 and p.slow)
            assert(not old.dead and old.y==y+.5*t and not old.hit)
            assert(not not ring(w)==(grace+t<16))
            if t>1 then
                assert(old.missAlpha<alpha and old.missAlpha>0)
                alpha=old.missAlpha
            end
            if fresh then
                if t<34 then assert(not fresh.missFade and fresh.hit)
                else assert(fresh.missFade and not fresh.hit and fresh.missAlpha)end
            end
            options(w)
        end
        assert(alpha<.1)
        w:step(48)
        assert(old.clearFrames==1 and fresh.clearFrames==33)
        assert(not old.dead and not fresh.dead)
        assert(p.respawn==0 and p.inv==120 and p.guard==120 and p.hit==.5)
        assert(p.x==224 and p.y==400 and p.slow and p.lives==2)
        w:step(48)
        assert(old.dead and #w.shots==1 and w.shots[1]==fresh)
        for _=1,32 do w:step(48)end
        assert(fresh.dead and #w.shots==0)
        w:step(50)
        assert(p.x==224+p.low and w.misses==1)
    end
end
-- Both early and last-tick X must cancel the pending life loss.
for _,full in ipairs{false,true}do
    for _,late in ipairs{false,true}do
        local w,old,grace=hit(1,full)
        for i=1,(late and grace-1 or 6)do w:step(48)end
        w:step(112)
        assert(w.bomb and w.p.bombs==2 and w.p.death==0 and w.p.inv>0)
        assert(w.p.lives==3 and w.p.x==148 and not old.missFade)
        for i=1,128 do w:step(48)end
        assert(w.misses==0 and w.p.lives==3 and w.p.respawn==0)
    end
end
-- The waiting frames already spent on a rescue are deducted from
-- the next opportunity on the same life. A true miss resets them.
do
    local w=hit(2,false)
    for i=1,5 do w:step(48)end
    w:step(112)
    for i=1,500 do w:step(16)end
    assert(w.p.lives==3 and w.p.grace==10 and w.player.m_nFlanBorderLifeUsedCount==5)
    w.stage:CreateShot01(w.p.x,w.p.y,0,0,17,0)
    w:step(16)
    assert(w.p.death==10)
    for i=1,75 do w:step(16)end
    assert(w.p.lives==2 and w.p.grace==15 and w.player.m_nFlanBorderLifeUsedCount==0)
end
-- In the 2.01 Marisa A trace, the slow deathbomb starts at frame 319.
-- The tint outlasts invincibility, then expires after 360 chargeable ticks.
do
    local w=hit(1,false)
    local e=w.player
    for i=313,959 do
        w:step(i==319 and 112 or 48)
        if i>=319 then
            assert(e.m_nInYanGaugePenalty==math.min(360,959-i),i)
            if i==679 then assert(w.p.inv==0 and e.m_nInYanGaugePenalty==280)end
        end
    end
    w:step(48)
    assert(e.m_nInYanGauge>0)
    w:step(112)
    assert(w.bomb and e.m_nInYanGaugePenalty==0)
end
print('PASS: four machines, miss fade, new shots, deathbombs and Hakurei cooldown')
