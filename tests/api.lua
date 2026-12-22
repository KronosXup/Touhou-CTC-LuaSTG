package.path='src/?.lua;'..package.path
local B=require('bridge')
local A=B.api
local null=A.NULL
assert(null==-1000000000)
local W=require('world')
assert(null==A.NULL)
local w=W.new{stage=-1,route=1,player=2}
local e=w.stage
e:SetCommonData("probe",false)
assert(w.player:GetCommonData("probe")==false)
e:DeleteCommonData("probe")
assert(w.player:GetCommonData("probe")=="NoData" and w.player:GetCommonDataEx("","probe")==0)
e:MagicCircle(false)
assert(e.magicCircle==false)
e:SetScore(5000)
assert(e.magicCircle and e.bonus==5000)
e:MagicCircle(false)
assert(not e.magicCircle and e.bonus==5000)
e:SetBombResist()
assert(e.resist)
e:SetShotColor(31,97,213)
e:CreateShotA(12,140,100,0)
e:SetShotKillTime(12,8)
e:SetShotDataA(12,0,-1,-1,0,0,0,17)
e:SetShotDataA(12,1,null,null,0,0,0,null)
e:FireShot(12)
local b=w.shots[1]
assert(b.tint[1]==31 and b.tint[2]==97 and b.tint[3]==213)
assert(b.speed==-1 and b.angle==-1 and b.pic==17 and b.kill==9)
-- SetShotDataA wraps -1 degrees to 359 on the first move, even at
-- zero spin. The t=1 NULL segment takes effect on the second move.
for tick=1,8 do
    local x,y=b.x,b.y
    w:stepCombat()
    assert(w.shots[1]==b and b.evt==(tick==1 and 2 or 3))
    assert(b.speed==-1 and b.angle==359 and b.pic==17)
    assert(b.x<x and b.y>y)
end
w:stepCombat()
assert(#w.shots==0)
print('PASS: shot tint, immunity, lifetime, negative values and NULL')
