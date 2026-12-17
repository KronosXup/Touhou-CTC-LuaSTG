package.path='src/?.lua;'..package.path
local Session=require('session')
local function active(ship,noFeedback)
 local u=Session.new({stage=-1,player=ship,seed=7,noFeedback=noFeedback,testing={safe=true}})
 local w=u.world
 for i=1,168 do u:advance(0,1)end
 w.data.__THC_TEMP.ITEM_HAKUREI=100
 w.player.m_nInYanGauge=255
 for i=1,12 do u:advance(0,1)end
 return u,w
end
local function state(w)
 local t=w.data.__THC_TEMP
 local p=w.p
 return table.concat({w.tick,p.x,p.y,p.inv,p.bombs,p.lives,t.ITEM_HAKUREI,w.player.m_nInYanGauge,w.seed,#w.allies,#w.enemies,#w.shots,#w.objects,
     w.bomb and w.bomb.sub or '-',w.score,w.graze,w.nextID,w.nextExtend},':')
end
local n=0
for ship=1,4 do
 for _,mask in ipairs({32,48,64,80,128,146})do
    local s,w=active(ship,false)
    local ref,base=active(ship,true)
    local start=w.tick
    local ids=w.nextID
    s:advance(mask,.125)
    ref:advance(mask,.125)
    local q=assert(w.feedback,ship..'/'..mask)
    if mask<64 then assert(q.volley and #q.allies>0)
    elseif mask<128 then assert(q.guard and q.bomb and q.p.inv>0)
    else assert(q.orb and #q.allies>0 and #q.objects>0)end
    assert(w.tick==start and w.nextID==ids and not w.bomb and w.p.bombs==3 and w.data.__THC_TEMP.ITEM_HAKUREI==100)
    assert(state(w)==state(base))
    s:advance(0,.875);ref:advance(0,.875)
    assert(not w.feedback and w.tick==start+1)
    assert(state(w)==state(base))
    for i=1,300 do
        local key=i==14 and mask>=128 and 128 or 0
        s:advance(key,1);ref:advance(key,1)
        assert(state(w)==state(base),ship..'/'..mask..' mismatch at '..i..' '..state(w)..' ~= '..state(base))
    end
    n=n+1
 end
end
print('PASS',n,'action previews agree with the original actor through 300 simulation ticks')
