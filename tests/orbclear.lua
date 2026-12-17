-- Compare the pulse index to the original full scan. Both paths use
-- the real truncation, single precision, flag tests and orb script.
package.path='src/?.lua;'..package.path
local B=require('bridge')
local W=require('world')
local S=require('session')
local A=B.api
local function arena()
    local w=W.new{stage=10,level=0,route=0,player=1,testing={safe=true},seed=897201}
    w.tick=123
    -- false enables lazy indexing during this simulated player callback.
    w.pulseGrid=false
    return w,w.stage,w.player
end
do
    local w,s,p=arena()
    for i=1,80 do s:CreateShot01(65+i,72,0,0,17,0)end
    s:CreateShot01(31.99999999,32,0,0,17,0)
    s:CreateShot01(32,32,0,0,17,0)
    local resistant=w.shots[#w.shots]
    resistant.resist=true
    s:CreateShot01(32,32,0,0,17,0)
    local previous=w.shots[#w.shots]
    previous.dead=true;previous.removedAt=w.tick-1
    assert(p:GetEnemyShotCountEx(32,32,0,A.ALL)==2 and w.pulseGrid)
    assert(p:DeleteEnemyShotImmediatelyInCircle(A.SHOT,32,32,1)==1)
    assert(not resistant.dead and p:GetEnemyShotCountEx(32,32,0,A.ALL)==2)
    assert(p:DeleteEnemyShotImmediatelyInCircle(A.SHOT,32,32,1)==0)
    assert(p:GetEnemyShotCountEx(32,32,0,A.SHOT)==1)
    assert(p:GetEnemyShotCountEx(-64,-64,0,A.ALL)==0)
    -- A shot created or repositioned before the next circle must be visible.
    local id=s:Obj_Create(A.OBJ_SHOT)
    assert(p:GetEnemyShotCountEx(0,0,0,A.ALL)==1)
    s:Obj_SetPosition(id,-32,-64)
    assert(p:DeleteEnemyShotImmediatelyInCircle(A.SHOT,-32,-64,0)==1)
    assert(p:GetEnemyShotCountEx(-32,-64,0,A.ALL)==1)
    s:Obj_SetX(id,192)
    assert(p:GetEnemyShotCountEx(192,-64,0,A.ALL)==1)
    s:Obj_SetY(id,224)
    assert(p:GetEnemyShotCountEx(192,224,0,A.ALL)==1)
    w.tick=w.tick+1;w.pulseGrid=false
    assert(p:GetEnemyShotCountEx(192,224,0,A.ALL)==0)
    assert(p:GetEnemyShotCountEx(32,32,0,A.ALL)==1)
    s:CreateShot01(9200,-9432,0,0,17,0)
    assert(p:GetEnemyShotCountEx(9200,-9432,0,A.ALL)==1)
    assert(p:DeleteEnemyShotImmediatelyInCircle(A.SHOT,9200,-9432,0)==1)
    assert(p:GetEnemyShotCountEx(96,80,200,A.ALL)==81)
    -- Converting to items must keep the order in which shots were created.
    assert(p:DeleteEnemyShotToItemInCircle(A.SHOT,96,72,55)==80)
    for i=1,80 do assert(w.items[i].x==65+i)end
end
do
    local old,s,e=arena()
    local current,t,f=arena()
    old.pulseGrid=nil
    local function number(low,high)return low+(high-low)*old:random()end
    for i=1,2600 do
        local x,y=number(-64,486),number(-80,545)
        s:CreateShot01(x,y,0,0,17,0);t:CreateShot01(x,y,0,0,17,0)
        for _,o in ipairs{old.shots[i],current.shots[i]}do
            if i%13==0 then o.resist=true end
            if i%19==0 then o.dead=true;o.removedAt=123-i%2 end
        end
    end
    for i=1,600 do
        local x,y=number(-86,495),number(-75,550)
        local r=i%21
        local k=i%17==0 and A.ALL or A.SHOT
        assert(e:DeleteEnemyShotImmediatelyInCircle(k,x,y,r+1)==f:DeleteEnemyShotImmediatelyInCircle(k,x,y,r+1))
        assert(e:GetEnemyShotCountEx(x,y,r,A.ALL)==f:GetEnemyShotCountEx(x,y,r,A.ALL))
        assert(e:GetEnemyShotCountEx(x,y,r,k)==f:GetEnemyShotCountEx(x,y,r,k))
    end
    for i,o in ipairs(old.shots)do
        local cmp=current.shots[i]
        assert(o.dead==cmp.dead and o.removedAt==cmp.removedAt and o.resist==cmp.resist)
    end
end
local function run(noIndex,early,keys)
    local u=S.new{stage=10,level=0,player=1,route=0,seed=897201,testing={safe=true}}
    local w=u.world
    local p=w.player
    local stats={erased=0,points=0,calls=0}
    function p:DeleteEnemyShotImmediatelyInCircle(...)
        if noIndex then w.pulseGrid=nil end
        local n=A.DeleteEnemyShotImmediatelyInCircle(self,...)
        stats.erased=stats.erased+n
        return n
    end
    function p:GetEnemyShotCountEx(...)
        if noIndex then w.pulseGrid=nil end
        local n=A.GetEnemyShotCountEx(self,...)
        stats.calls=stats.calls+1
        if n>0 then stats.points=stats.points+1 end
        return n
    end
    local trace={}
    for i=1,1520 do
        local press=(early and (i==1128 or i==1144))or(not early and i==1033)
        u:advance(keys+(press and 128 or 0),1)
        assert(w.pulseGrid==nil)
        if i>=1030 then
            local h=w.stage:GetCommonDataDefaultEx(w.stage.CL_CDNS_TEMP,w.stage.CL_CD_ITEM_HAKUREI,0)
            local values={w.tick,w.seed,w.score,w.graze,w.points,h,p.m_nInYanGauge,#w.shots,#w.allies,
                          #w.items,#w.objects,stats.erased,stats.points,stats.calls}
            for _,b in ipairs(w.shots)do
                values[#values+1]=b.pic
                values[#values+1]=b.x
                values[#values+1]=b.y
            end
            trace[#trace+1]=table.concat(values,',')
        end
    end
    u:close()
    return trace,stats
end
for _,early in ipairs{true,false}do
    local a,stats=run(true,early,early and 0 or 32)
    local b,r=run(false,early,early and 0 or 32)
    for i,v in ipairs(a)do assert(v==b[i],'EX pulse mismatch at tick '..(1029+i))end
    assert(r.calls>0 and r.erased>0 and r.points>0 and r.erased==stats.erased)
    print('PASS',early and 'detonate' or 'single press',r.calls,r.erased,r.points)
end
print('PASS: orb overlap, resistance, flags, position edits, item order and EX parity')
