package.path='src/?.lua;'..package.path
local W=require('world')
local Session=require('session')
local function close(a,b)assert(math.abs(a-b)<1e-7,('%s != %s'):format(a,b))end
local function active(player)
    local s=Session.new({stage=-1,level=1,route=0,player=player or 1,seed=151})
    for i=1,168 do s:advance(0,1)end
    return s,s.world
end
local ids={17,41,9,33,49,73,113}
local function inject(w,kind,x,y,angle)
    w.stage:CreateShot01(w.p.x+x,w.p.y+y,0,angle or 0,ids[kind],0)
end
local function contact(kind,x,y,a,hit,graze)
    local _,w=active()
    inject(w,kind,x,y,a);w:step(0)
    assert((w.p.death>0)==hit and w.graze==graze,('kind %s x %.3f y %.3f angle %d got %s %s'):format(kind,x,y,a,w.p.death,w.graze))
end
local function footprint()
    for _,i in ipairs({1,2,3,5,6})do
        contact(i,3.375,0,0,true,0);contact(i,3.5,0,0,false,1)
        contact(i,20.25,0,0,false,1);contact(i,20.5,0,0,false,0)
    end
    for _,i in ipairs({4,7})do
        contact(i,6.375,0,0,true,0);contact(i,6.5,0,0,false,1)
    end
    contact(4,0,6.375,0,false,1);contact(4,0,6.375,90,true,0)
    contact(7,21.015625,0,0,false,1);contact(7,21.046875,0,0,false,0)
    local counts={}
    for k=1,7 do
        local _,w=active()
        for i=0,56 do
            local d,a=28-i*.25,math.rad(i*11)
            inject(w,k,d*math.cos(a),d*math.sin(a),0)
        end
        w:step(0);counts[k]=w.graze;w:step(0)
        assert(counts[k]==w.graze)
    end
    assert(table.concat(counts,',')=='26,26,26,30,26,26,29',table.concat(counts,','))
end
local function charge()
    for _,t in ipairs({{16,0,0},{16.5,0,1},{254,16,0},{254,0,1},{254.5,16,3},{255,0,3}})do
        local _,w=active()
        w.player.m_nInYanGauge=t[1];w.graze=2
        for i=1,130 do w:step(t[2])end
        local v=w.data.__THC_TEMP.ITEM_HAKUREI or 0
        assert(v==t[3]*2,('gauge %.3f expected %d actual %d'):format(t[1],t[3]*2,v))
    end
end
local function wave()
    for _,test in ipairs({{14,{1,3,6,9,14},100,103},{13,{3,3,3,3,3},103,106}})do
        local _,w=active()
        local dt,masses,initial,total=unpack(test)
        w.data.__THC_TEMP.ITEM_HAKUREI=initial;w.player.m_nInYanGauge=255
        for i=1,11 do w:step(0)end
        for k,n in ipairs(masses)do
            for i=1,n do w.stage:CreateShot01(192+(k-3)*46,206,0,90,17,0)end
        end
        for i=0,199 do w:step((i==0 or i==dt)and 128 or 0)end
        assert(#w.shots==0)
        assert(w.data.__THC_TEMP.ITEM_HAKUREI==total,('delay %d expected %d actual %d'):format(dt,total,w.data.__THC_TEMP.ITEM_HAKUREI))
    end
end
local speed={{3.9,1.7},{3.6,1.4},{5.7,2.2},{4.7,2.5}}
local function movement()
    for player,values in ipairs(speed)do
        for _,hz in ipairs({60,75,90,120,144,160,165,240,320,480})do
            for _,mask in ipairs({2,18,5,21})do
                local s,w=active(player)
                local x,y=w.p.x,w.p.y
                local n=math.floor(hz/3)
                for i=1,n do s:advance(mask,60/hz)end
                close(math.sqrt((w.p.x-x)^2+(w.p.y-y)^2),values[mask>=16 and 2 or 1]*60*n/hz)
                local back=({[2]=1,[18]=17,[5]=10,[21]=26})[mask]
                for i=1,n do s:advance(back,60/hz)end
                close(w.p.x,x);close(w.p.y,y)
                assert(w.tick==168+math.floor(n*120/hz+1e-10))
            end
        end
    end
end
local function taps()
    for player=1,4 do
        for _,mask in ipairs({32,64,80,146})do
            local s,w=active(player)
            if mask==146 then
                w.data.__THC_TEMP.ITEM_HAKUREI=100;w.player.m_nInYanGauge=255
                for i=1,11 do s:advance(0,1)end
            end
            s:advance(mask,.1875)
            s:advance(mask==146 and 5 or 0,.8125)
            if mask==32 then assert(#w.allies>=1)
            elseif mask==64 or mask==80 then
                assert(w.p.bombs==2 and w.bomb)
                local expected=mask==64 and w.player.PLAYER_SPELL_FUNCTION_FASTMOVE or w.player.PLAYER_SPELL_FUNCTION_SLOWMOVE
                assert(expected==w.bomb.sub,tostring(w.bomb.sub)..' -> '..tostring(expected))
            else
                assert(w.data.__THC_TEMP.ITEM_HAKUREI==99)
                local orb=w.allies[1]
                assert(orb.angle==0 and orb.speed==8,orb.angle..'/'..orb.speed)
                s:advance(0,1);s:advance(128,.1875);s:advance(0,.8125)
                assert(orb.dead)
            end
        end
    end
end
local failed=0
for name,test in pairs({footprint=footprint,charge=charge,wave=wave,movement=movement,taps=taps})do
    local ok,msg=pcall(test)
    print(ok and 'PASS'or'FAIL',name,msg or '')
    if not ok then failed=failed+1 end
end
assert(failed==0,'failed '..failed..' control groups')
