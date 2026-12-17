-- Stock 3.dnh, Normal. Empty 1C field, P128 after 435 stage frames.
-- The checksum covers 444 observed events from the original, with
-- positions rounded to 0.01 pixels. No recording is needed to run this.
package.path='src/?.lua;'..package.path
local W=require('world')
local w=W.new({stage=-1,player=3,route=2,level=1})
local e=w.player
local main,sub,det=0,0,0
local last
local measured,checksum=0,0
local function hash(value)checksum=(checksum*257+value)%2147483647 end
local function mark(k,x,y)
    measured=measured+1
    hash(w.tick);hash(k);hash(e.m_nFlanCount)
    hash(math.floor((x or 0)*100+.5));hash(math.floor((y or 0)*100+.5))
end
local function observe(name,record)
 local original=e[name]
 e[name]=function(player,...)
    record(player,...)
    return original(player,...)
 end
end
observe('onShot',function()mark(1);main=main+1 end)
observe('ExplodeShot',function(_,x,y,d)mark(2,x,y);sub=sub+1;last={x,y,270+d*2,2}end)
observe('SuperExplodeShot',function(_,x,y,a)mark(3,x,y);sub=sub+1;last={x,y,270+a,3}end)
observe('SuperDelayBomb',function(_,x,y)mark(4,x,y);det=det+1 end)
local function close(x,y)assert(math.abs(x-y)<.001,('%f ~= %f'):format(x,y))end
local expected={
 [121]={1,0,0},[133]={3,2,0,272,256,400},[249]={26,8,0,268,256,400},
 [251]={27,10,0,273,234.945,369.93},[351]={47,14,2,271,234.945,369.93},
 [430]={63,18,6,272,256,400},[544]={72,20,8},[576]={76,26,8},[760]={113,100,8},
 [829]={126,116,10,276,234.945,369.93},[980]={156,154,46},[1099]={180,200,62},
 [1131]={180,202,62},[1800]={180,202,62}
}
-- Keep activity on this lane independent of the random stage waves.
w.stage.Stage1C=function(s)
    coroutine.yield(435)
    s:SetCommonDataEx(s.FLAN_CDNS,s.FLAN_CD_PLAYER_POWER,128)
    coroutine.yield(1700)
end
local function input(f)
    local shoot=f>=120 and f<460 or f>=560 and f<1100
    local focus=f>=240 and f<400 or f>=760 and f<980 or f>=1600
    return (shoot and 32 or 0)+(focus and 16 or 0)+((f==1144 or f==1622)and 64 or 0)
end
for i=1,2100 do
    local events=expected[i]
    if events then
        assert(main==events[1]and sub==events[2]and det==events[3],('frame %d, main %d sub %d det %d'):format(i,main,sub,det))
        if events[4]then close(last[3],events[4]);close(last[1],events[5]);close(last[2],events[6])end
    end
    w:step(input(i))
    local active=i>=1144 and i<1343 or i>=1622 and i<1963
    assert((w.bomb~=nil)==active,('bomb duration, tick %d'):format(i))
    if i==1144 then assert(w.bomb.sub=='StarDustReverie'and w.p.bombs==2)end
    if i==1622 then assert(w.bomb.sub=='MilkyWay'and w.p.bombs==1)end
end
assert(measured==444 and checksum==1926707269,checksum)
-- Recheck the 1C warning flash and the two timer origins in isolation.
for _,spec in ipairs({{120,0,120,false},{30,35,66,false},{30,35,36,true},{15,40,56,false}})do
    local sim=W.new({stage=-1,player=3,route=2,level=1})
    local src=sim.stage
    if spec[4]then
        src:CreateLaserA(0,224,140,200,14,236,spec[1])
        src:SetLaserDataA(0,0,90,0,0,0,0)
    else
        src:CreateShotA(0,224,140,spec[1])
        src:SetShotDataA(0,0,0,0,0,0,0,15)
    end
    src:SetShotKillTime(0,spec[2]);src:FireShot(0)
    for f=1,spec[3]do
        assert(#sim.shots==1)
        sim:stepCombat()
    end
    assert(#sim.shots==0)
end
print('PASS: Marisa C, 2,100 ticks, 180 volleys, 202 secondary shots, 62 delayed explosions, spell durations 199/341')
