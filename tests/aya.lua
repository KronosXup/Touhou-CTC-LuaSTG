-- Measurements from the 2.01 stage 2C probes, in logical frames.
package.path='src/?.lua;'..package.path
local Session=require('session')
local A=require('bridge').api
local function setup()
    local w=Session.new{stage=1,level=1,player=3,route=2,testing={safe=true}}.world
    w.stage.Stage2C=function()end
    for i=1,230 do w:step(0)end
    return w,w.stage
end
local function check(x,y)assert(math.abs(x-y)<.01,x..' vs '..y)end
-- These three scripts use the names x and y for the source rectangle.
-- A draw (including a second draw before the next tick) must not move them.
for _,kind in ipairs{'o_04','o_06','o_09'}do
    local w,e=setup()
    e:SetCommonDataEx(e.CL_CDNS_TEMP,e.CL_CD_BOSS_X,196)
    e:SetCommonDataEx(e.CL_CDNS_TEMP,e.CL_CD_BOSS_Y,124)
    local actor=w.lookup[e:CreateEnemyFromFile('script/thc/'..kind..'.dnh',-18,16,0,0,0)]
    local poses={[2]={196,124},[130]={191.7228,122.7320},[150]={153.0708,75.406},[179]={112.2411,-26.4926}}
    local long=kind=='o_09'
    for tick=1,480 do
        w:step(0)
        local x,y=actor.x,actor.y
        actor:DrawLoop();actor:DrawLoop()
        assert(actor.x==x and actor.y==y,kind..' moved while drawing')
        -- The 2.01 probe labels the first DoMove iteration zero.
        local pose=poses[tick-1]
        if not long and pose then check(x,pose[1]);check(y,pose[2])end
        if tick>=(long and 211 or 191)then assert(x== -65535 and y== -65535)end
        if tick==410 and kind=='o_04'then
            local count,out=0,0
            for _,o in ipairs(w.shots)do
                if o.owner==actor and o.script then
                    count=count+1
                    if o.x<0 or o.x>448 or o.y>496 then out=out+1 end
                end
            end
            assert(count==23 and out>0,'returning pattern was clipped')
        end
    end
end
-- The nonspells and the two spells use separate TenguShot implementations.
for _,kind in ipairs{'ayab1','ayab2','ayab3s','lw_aya'}do
    for _,direction in ipairs{0,180,-90,90}do
        local w,e=setup()
        local id=e:CreateEnemyBossFromFile('script/thc/'..kind..'.dnh',224,120,0,0,0)
        local b=w.lookup[id]
        b.MainTaskTHC=function()end
        b:CreateShotFromScript('TenguShot',224,165,-2,direction,0,0)
        local main=w.shots[#w.shots]
        local ids,peak={},0
        for tick=1,220 do
            w:step(0)
            local tails=0
            for _,o in ipairs(w.shots)do
                if o.owner==main and o.id then
                    assert(not main.final and not o.hit)
                    ids[o.id]=true;tails=tails+1
                end
            end
            peak=math.max(peak,tails)
            if direction==0 and (kind=='ayab1' or kind=='ayab2')then
                if tick==67 then check(main.angle,180);check(main.x,415.6)end
                if tick==109 then assert(not main.final and #main.m_aobjBlur==6)end
                if tick==115 then assert(#main.m_aobjBlur==0)end
                -- End is the last draw. The script finalizes on the
                -- next update, after the last trail has already gone.
                if tick==125 then assert(main.endRequested and not main.hit and tails==0)end
                if tick==126 then assert(main.final)end
            end
        end
        assert(peak>=6 and main.final and #main.m_aobjBlur==0,kind)
        for child in pairs(ids)do assert(w.lookup[child]==nil)end
    end
end
-- A normal clear remains visible and moving for 60 ticks. Immediate
-- clears (including the player's local safety radius) are distinct.
do
    local w,e=setup()
    e:CreateShot01(100,120,.5,0,17,0)
    local shot=w.shots[1]
    e:DeleteEnemyShot(A.CHILD)
    for i=1,59 do
        w:step(0)
        assert(not shot.hit and not shot.dead and shot.x==100+i*.5)
        if i==35 then e:DeleteEnemyShot(A.CHILD)end
    end
    assert(shot.missAlpha<.1)
    w:step(0)
    assert(shot.dead and #w.shots==0)
    e:CreateShot01(100,120,0,0,17,0)
    e:DeleteEnemyShotImmediatelyInCircle(A.SHOT,100,120,3)
    w:step(0)
    assert(#w.shots==0)
end
print('PASS: 3 midboss exits, 23 returning emitters, 4 TenguShot variants on 4 edges, 60-tick fades')
