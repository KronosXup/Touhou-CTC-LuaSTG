-- Execute the same item coroutines and player updates as stage 1.
package.path='src/?.lua;'..package.path
local S=require('session')
local function setup(kind,player,y,dx,dy)
    local s=S.new{stage=-1,player=player,level=1,route=player-1}
    for _=1,175 do s:advance(0,1) end
    local w=s.world
    local e=w.stage
    w.p.y=y
    local k=assert(e['ITEMEX_'..kind])
    e:ObjItem(k,w.p.x+dx,y+dy,1,270,0)
    return s,w,e
end
local function pickup(kind,player,y,dx,dy,slow,untilTick,leave)
    local s,w,e=setup(kind,player,y,dx,dy)
    local resultAt
    for i=1,untilTick do
        s:advance((slow and 16 or 0)+(i>1 and leave and 8 or 0),1)
        local v=e:GetCommonDataDefaultEx(e.FLAN_CDNS,e.FLAN_CD_PLAYER_POWER,0)
        if not resultAt and (v>0 or w.points>0 or (w.data.__THC_TEMP.ITEM_HAKUREI or 0)>0) then resultAt=i end
    end
    return resultAt,w
end
for machine=1,4 do
    for _,kind in ipairs({'SCORE','POWER'})do
        assert(pickup(kind,machine,127,150,195,false,45,false))
        assert(not pickup(kind,machine,128,150,195,false,45,false))
        assert(pickup(kind,machine,127,151,23,false,37,true))
        assert(pickup(kind,machine,360,42,0,true,12,false))
        assert(not pickup(kind,machine,360,42,0,false,12,false))
        assert(not pickup(kind,machine,360,50,0,true,12,false))
        assert(pickup(kind,machine,360,19,0,false,2,false))
    end
    local fast,a=pickup('HAKUREI',machine,360,38,0,false,100,false)
    local slow,b=pickup('HAKUREI',machine,360,38,0,true,100,false)
    local line,c=pickup('HAKUREI',machine,100,38,0,false,100,false)
    assert(fast and fast>20 and fast==slow and line==fast)
    for _,w in ipairs({a,b,c})do
        assert(w.p.lives==3 and w.p.bombs==3 and w.points==0 and w.data.__THC_TEMP.ITEM_HAKUREI==1)
    end
end
print('PASS 4 machines: line at Y=128, zero-power pull, focus pickup, crossing line, Hakurei timing and stock')
