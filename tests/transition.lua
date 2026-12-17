-- A deathbomb in 1C's second spell leaves a partial Hakurei cooldown
-- during Medicine's closing dialogue. Check the actual stage handoff.
package.path='src/?.lua;'..package.path
local Session=require('session')
local s=Session.new{stage=-1,player=3,route=2,level=1,seed=897201,testing={safe=true}}
local w=s.world
local e=w.player
local hit,remaining,atStart,firstVolley
local function sprite()
    local color
    local g=w.graphics
    w.graphics={graphic=function(player)
        local d=player.draw
        if d.file==e.IMAGE_DOT_MARISA then color={d.cr,d.cg,d.cb}end
    end}
    e:DrawLoop()
    w.graphics=g
    return unpack(assert(color))
end
for i=1,22000 do
    local keys=288
    local b=w.boss
    -- At low power a stationary player may time this spell out.
    -- Cover that ending as well as the damage-triggered transition.
    if not hit and b and b.path=='script/thc/medicine2s.dnh' and b.hp>0 and (b.hp<=50 or b.limit<=400) and not b.dying then
        w.options.testing.safe=false
        w.stage:CreateShot01(w.p.x,w.p.y,0,0,17,0)
        hit=i
    end
    if hit and i==hit+6 then
        assert(w.p.death>0)
        keys=keys+64
    end
    s:advance(keys,1)
    if hit then
        w.options.testing.safe=true
        local penalty=e.m_nInYanGaugePenalty
        if i==hit+6 then assert(w.bomb and w.p.death==0 and penalty==360)end
        if w.dialog then
            remaining=remaining or penalty
            assert(remaining>0 and remaining<360 and penalty==remaining)
        end
        local stage=e:GetCommonDataDefaultEx(e.FLAN_CDNS,e.FLAN_CD_STAGE,0)
        if stage==2 then
            if not atStart then
                assert(remaining and not w.dialog)
                assert(not e:GetCommonDataDefaultEx(e.FLAN_CDNS,e.FLAN_CD_BOSS_EVENT_ENABLE,false))
                assert(e.m_bFlanPlayerShotEnable)
                atStart=i
            end
            local expected=math.max(0,remaining-1-(i-atStart))
            assert(penalty==expected,'cooldown stopped after transition')
            for _,o in ipairs(w.allies)do
                if o.created and o.created>=atStart then firstVolley=firstVolley or i end
            end
            local r,g,blue=sprite()
            if penalty>0 then
                assert(r==255 and g==128 and blue==192)
            else
                assert(r==255 and g==255 and blue==255)
                if i>=atStart+remaining+12 then break end
            end
        end
    end
end
assert(hit and atStart and firstVolley and firstVolley-atStart<10)
assert(w.misses==0 and e.m_nInYanGaugePenalty==0 and e.m_nInYanGauge>0)
print('PASS: 1C to 2C, shooting resumes, cooldown and player tint recover in '..remaining..' ticks')
