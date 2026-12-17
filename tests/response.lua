-- Guard the optimized controls independently of the stage script clocks.
package.path='src/?.lua;'..package.path
local S=require('session')
local function start(ship)
    local s=S.new{stage=-1,player=ship,route=0,level=1,seed=12345,testing={safe=true}}
    local w=s.world
    w.stage.Stage1A=function()coroutine.yield(420)end
    for _=1,168 do s:advance(0,1)end
    w.data.__THC_TEMP.ITEM_HAKUREI=200
    w.player.m_nInYanGauge=255
    for _=1,11 do s:advance(0,1)end
    return s,w
end
local samples,presses=0,0
for ship,speeds in ipairs{{3.9,1.7},{3.6,1.4},{5.7,2.2},{4.7,2.5}}do
    for _,hz in ipairs{60,120,240,320,480}do
        local s,w=start(ship)
        local x,y=w.p.x,w.p.y
        for i=1,2*hz do
            local key=({2,18,22,6,4,1,17,25,8,0})[math.floor((i-1)*10/hz)%10+1]
            local slow=bit.band(key,16)~=0
            local dx=bit.band(key,2)/2-bit.band(key,1)
            local dy=bit.band(key,8)/8-bit.band(key,4)/4
            local step=speeds[slow and 2 or 1]*60/hz/math.sqrt(math.max(1,dx*dx+dy*dy))
            s:advance(key,60/hz)
            x=math.max(44,math.min(404,x+step*dx))
            y=math.max(32,math.min(448,y+step*dy))
            assert(math.abs(w.p.x-x)<1e-7 and math.abs(w.p.y-y)<1e-7)
            assert(w.p.high==speeds[1] and w.p.low==speeds[2] and w.p.hit==.5 and w.p.slow==slow)
            samples=samples+1
        end
    end
    for offset=0,7 do
        for _,key in ipairs{32,48,64,80,128,146}do
            local s,w=start(ship)
            if offset>0 then s:advance(key==48 and 16 or 0,offset/8)end
            local tick=w.tick
            s:advance(key,1/8)
            local fx=w.feedback
            if key<64 then assert(fx and fx.volley or w.allies[1])
            elseif key<128 then assert(fx and fx.guard or w.bomb)
            else assert(fx and fx.orb or w.allies[1] and w.allies[1].pic==253)end
            for i=2,8 do s:advance(0,1/8)end
            assert(w.tick==tick+1 and w.p.lives==3)
            if key<64 then assert(w.allies[1] and w.allies[1].pic==1)
            elseif key<128 then
                local name=key==64 and w.player.PLAYER_SPELL_FUNCTION_FASTMOVE or w.player.PLAYER_SPELL_FUNCTION_SLOWMOVE
                assert(w.p.bombs==2 and w.bomb and w.bomb.sub==name)
            else assert(w.allies[1]and w.allies[1].pic==253)end
            presses=presses+1
        end
    end
end
assert(samples==9760 and presses==192)
print('PASS: 9760 movement samples and 192 taps across all ships')
