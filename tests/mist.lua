-- Stage 1C and Spell Practice share the Medicine scripts but have different exits.
package.path='src/?.lua;'..package.path
local Session=require('session')
local A=require('bridge').api
local function step(w,n)
    for i=1,n do w:step(0)end
end
local function mist(w,b)
    local ids={}
    for _,o in ipairs(w.objects)do
        if o.owner==b and (o.texture or ''):lower():find('shot_poison',1,true)then
            assert(not o.dead and w.lookup[o.id]==o)
            ids[#ids+1]=o.id
        end
    end
    return ids
end
local function cleared(w,b,ids)
    assert(#ids>0 and b.final and not w.lookup[b.id])
    assert(#mist(w,b)==0)
    for _,id in ipairs(ids)do assert(not w.lookup[id],'mist still addressable: '..id)end
    for _,o in ipairs(w.objects)do assert(o.owner~=b,'orphaned boss effect')end
end
local function stage(card)
    local w=Session.new{stage=-1,player=1,route=2,level=1,testing={safe=true}}.world
    w.stage.Stage1C=function()end
    step(w,134)
    w:enemy('script/thc/'..card..'.dnh','',224,120,0,0,0,nil,true)
    return w,assert(w.boss)
end
-- A single cloud should still shrink and expire during the attack.
for _,v in ipairs{{'medicine2s',180,40},{'medicinel',160,20}}do
    local w,b=stage(v[1])
    step(w,66)
    b:PoisonMist(160,246)
    local id=assert(mist(w,b)[1])
    local cloud=w.lookup[id]
    local initial=cloud.sx
    step(w,v[2]-1)
    assert(cloud.sx>initial)
    local peak=cloud.sx
    step(w,v[3])
    assert(cloud.sx<peak and w.lookup[id]==cloud)
    step(w,1)
    assert(not w.lookup[id] and w.boss==b)
end
for _,card in ipairs{'medicine2s','medicinel'}do
    for _,exit in ipairs{'defeat','timeout','hit'}do
        if exit~='hit' or card=='medicinel'then
            local w,b=stage(card)
            step(w,420)
            assert(#mist(w,b)>0 and b.lifeEnd==60)
            if exit=='hit'then
                w.options.testing.safe=false
                w:die()
                assert(b.failLast and w.p.death==0 and w.p.lives==3)
                w.options.testing.safe=true
            elseif exit=='timeout'then
                b.limit=1
                step(w,1)
                assert(b.limit==0 and b.hp>0 and not b.timeout)
            else b.hp=0 end
            step(w,59)
            assert(w.boss==b and not b.postEnd)
            step(w,1)
            assert(b.postEnd==w.tick+25 and (not not b.captured)==(exit=='defeat'))
            local ids=mist(w,b)
            assert(#ids>0)
            step(w,24)
            assert(w.boss==b and #mist(w,b)>0)
            local stageFX=w.stage:Obj_Create(A.OBJ_EFFECT)
            local playerFX=w.player:Obj_Create(A.OBJ_EFFECT)
            w.stage:CreateItem(A.ITEM_SCORE,72,85)
            local item=w.items[#w.items]
            step(w,1)
            cleared(w,b,ids)
            assert(w.lookup[stageFX] and w.lookup[playerFX] and not item.dead and item.t==1)
        end
    end
end
-- Practice skips the 60-tick zero-life animation but retains the 25-tick hold.
for _,n in ipairs{117,118,119,120,121,122,123,373}do
    for _,fail in ipairs{false,true}do
        local w=Session.new{stage=7,player=3,route=2,spell=n-1,testing={safe=true}}.world
        step(w,n<121 and 610 or 745)
        local b=assert(w.boss)
        local ids=mist(w,b)
        local lives=w.p.lives
        assert(#ids>0 and b.lifeEnd==0 and b.last,n)
        if fail then
            w.options.testing.safe=false
            w:die()
            assert(b.failLast and w.p.death==0)
        else b.hp=0 end
        step(w,1)
        assert(b.postEnd==w.tick+25 and not b.final)
        step(w,24)
        assert(w.boss==b)
        step(w,1)
        cleared(w,b,ids)
        assert(w.misses==0 and w.p.lives==lives and w.p.respawn==0)
        step(w,260)
        cleared(w,b,ids)
    end
end
print('PASS: Medicine cloud lifetime, boss exits, practice clears and failures')
