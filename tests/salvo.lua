-- Stock 2.01. Simultaneous attacks (lanes 1, 4), consecutive frames
-- (lanes 2, 3), and an unobstructed control (lane 5).
package.path='src/?.lua;'..package.path
local W=require('world')
local function scene()
    local w=W.new{stage=-1,player=1,level=1,route=0}
    w.enemies={}
    local function target(x,y,hp)
        local o={x=x,y=y,hp=hp,hitCount=0,circles={},rate=1,inv=0,targets={{x=x,y=y,r=13}}}
        w.enemies[#w.enemies+1]=o
        return o
    end
    return w,target
end
do
    local w,target=scene()
    local back={}
    for lane=1,5 do
        local x=65+74*(lane-1)
        if lane<5 then target(x,267,lane)end
        back[lane]=target(x,140,10000)
    end
    for frame=0,32 do
        for lane=1,5 do
            local split=lane==2 or lane==3
            local n=frame==0 and (split and 2 or 4)or frame==1 and split and 2 or 0
            for i=1,n do w.player:CreatePlayerShot01(65+74*(lane-1),400,15,270,1,1,1)end
        end
        assert(back[5].hp==(frame<16 and 10000 or 9996))
        assert(back[2].hp==(frame<17 and 10000 or 9998))
        w:stepCombat()
        w.tick=w.tick+1
    end
    for i,life in ipairs{10000,9998,10000,10000,9996}do assert(back[i].hp==life,i)end
    assert(#w.allies==0)
end
do
    local w,target=scene()
    target(140,267,1)
    local back=target(140,140,10000)
    w.player:CreatePlayerShot01(140,400,15,270,1,1,1)
    w.player:CreatePlayerShot01(140,400,15,270,1,2,1)
    for i=1,22 do w:stepCombat();w.tick=w.tick+1 end
    assert(back.hp==9999)
end
print('PASS: five lanes, simultaneous hits, next-frame passage and penetration')
