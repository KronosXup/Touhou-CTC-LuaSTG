-- The original EX2 entrance after Suika, in isolation, with stock
-- Marisa B at x=224, y=400 and P=128. The two key masks select the
-- visible and hidden shadow modes. Only the player is immune.
package.path='src/?.lua;'..package.path
local W=require('world')
local B=require('bridge')
local function run(key,reference)
    local w=W.new{stage=11,level=1,route=0,player=2,testing={safe=true}}
    local fairies={}
    function w.stage:StageEx2MainTask()
        self:SetCommonDataEx(self.FLAN_CDNS,self.FLAN_CD_PLAYER_POWER,128)
        B.spawn(self,function(e)
            coroutine.yield(180)
            for j=1,3 do
                local left=j==2
                local id=e:CreateEnemyFromFile(e.z_m_19,left and 12 or 436,80,7,left and 30 or 150,0)
                fairies[j]=w.lookup[id]
                coroutine.yield(200)
            end
        end)
    end
    local kills,firstHits={},{}
    for frame=1,1100 do
        w:step(key)
        for j,e in ipairs(fairies)do
            if e.hp<400 then firstHits[j]=firstHits[j]or e.age end
            if e.hp<=0 then kills[j]=kills[j]or e.age end
            if e.age==60 then
                local count=0
                for _,o in ipairs(w.enemies)do
                    if o.parent==e then
                        count=count+1
                        assert(o.parentRate==.3 and o.parentBombRate==.3)
                        assert((#o.targets>0)==(key==32))
                    end
                end
                assert(count==12 and e.maxhp==400)
            end
        end
    end
    for j=1,3 do
        assert(firstHits[j]and firstHits[j]>=15)
        assert(fairies[j].killedByPlayer and fairies[j].final)
        -- Probe logging and subshot phases can differ by one volley.
        assert(math.abs(kills[j]-reference[j])<=4,kills[j])
    end
    print('PH B',key,unpack(kills))
end
run(32,{134,134,134})
run(48,{172,172,170})
-- A reflected hit must respect each parent's own invincibility and
-- damage rates. The 30% and 75% scripts use the same API.
local w=W.new{stage=11,level=1,player=2,testing={safe=true}}
local p={hp=400,rate=1,brate=.5,hitCount=0,inv=15}
local child=setmetatable({hp=1000,hitCount=0,inv=0,parent=p},{__index=B.api})
B.api.SetDamageRateEx(child,100,100,30,75)
w:damage(child,40,false)
assert(child.hp==960 and p.hp==400)
p.inv=0
w:damage(child,40,false)
w:damage(child,40,true)
assert(child.hp==880 and p.hp==373 and p.hitCount==2)
print('PASS: PH trio, high and low speed, shot and bomb transfer, invincibility')
