-- Eight headings recorded with 2.01, for both the regular and the
-- inverted-colour butterfly sheets. Flight is independent of drawing.
package.path='src/?.lua;'..package.path
local W=require('world')
local pic
local R={atlas='user'}
function R.pic(...)pic={...}end
package.loaded.gfx=R
package.loaded.text={}
require('screen')
local function check(b,heading)
    local x,y,a,s=b.x,b.y,b.angle,b.speed
    pic=nil;R.bullet(nil,b)
    assert(pic and pic[1]=='user' and pic[6]==30 and pic[7]==30)
    assert(pic[2]==x+.5 and pic[3]==y+.5)
    assert(math.abs((pic[9]-heading-90+180)%360-180)<.001)
    assert(b.x==x and b.y==y and b.angle==a and b.speed==s)
end
for _,id in ipairs{105,106,107,108,109,110,111,112,205,206,207,208}do
    for a=-90,270,45 do
        for _,v in ipairs{0,.17,-.17}do
            check({x=62,y=105,delay=0,pic=id,angle=a,speed=v,age=10},a)
        end
    end
end
local w=W.new{stage=-1,testing={safe=true}}
local s=w.stage
s:CreateShotA(0,62,363,0)
s:SetShotDataA(0,0,.17,0,0,0,0,106)
s:SetShotDataA(0,40,0,90,0,0,0,106)
s:SetShotDataA(0,70,.05,180,0,0,0,106)
s:FireShot(0)
for tick=1,75 do
    w.tick=tick;w:stepCombat()
    check(w.shots[1],tick<=40 and 0 or tick<=70 and 90 or 180)
end
-- The PH red/white curtains use independent X/Y velocities.
local ph=W.new{stage=7,spell=350,level=1,player=2,testing={safe=true}}
local start,rising,falling=false,false,false
for tick=1,1400 do
    ph:step(0)
    for _,o in ipairs(ph.shots)do
        if o.vx and o.delay<=0 and (o.pic==105 or o.pic==112)then
            -- In 2.01 an XY shot first appears at its source on the
            -- final wait tick. Its heading changes on the first move.
            if o.age==0 then
                check(o,0);start=true
            else
                check(o,math.deg(math.atan2(o.vy,o.vx)))
                if o.vy<0 then rising=true elseif o.vy>0 then falling=true end
            end
        end
    end
end
assert(start and rising and falling)
print('PASS: butterfly headings, colour inversion, stop and turn, PH XY curtains')
