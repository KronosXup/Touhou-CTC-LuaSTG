-- Probes in 2.01 used both a mounted CreateLaserA and an OBJ_LASER.
-- Test geometry in output pixels and the draw order in an actual card.
package.path='src/?.lua;'..package.path
local W=require('world')
local A=require('bridge').api
local R={atlas='atlas',fadingAtlas='beam',system='system'}
local draws={}
local function nothing()end
R.pic=function(...)draws[#draws+1]={...}end
R.rgba=function(a,...)return {a,...}end
R.rgb=R.rgba
R.clip=nothing;R.fill=nothing;R.ortho=nothing;R.spellClock=nothing
R.effect=nothing;R.startUnderlay=nothing;R.endUnderlay=nothing
package.loaded.gfx=R
package.loaded.text={number=nothing,print=nothing}
local screen=require('screen')
local function close(a,b)assert(math.abs(a-b)<.001,a..' ~= '..b)end
local function sample(o)
    draws={}
    R.bullet(nil,o)
    local t=assert(draws[1])
    assert(t[1]=='beam' and t[13]==A.ADD)
    return t
end
local w=W.new{stage=-1,level=1,testing={safe=true}}
local e=w.stage
for _,angle in ipairs{0,90,180,270,31}do
    e:CreateLaserA(0,64,116,144,10,153,140)
    e:SetLaserDataA(0,0,angle,0,0,0,0)
    e:SetShotKillTime(0,295);e:FireShot(0)
end
local id=e:Obj_Create(A.OBJ_LASER)
e:Obj_SetPosition(id,245,236);e:Obj_SetAngle(id,0)
e:ObjLaser_SetLength(id,145);e:ObjLaser_SetWidth(id,15)
e:ObjLaser_SetSource(id,false);e:ObjShot_SetGraphic(id,160)
e:ObjShot_SetDelay(id,140);e:Obj_SetAlpha(id,80)
local shots=w.shots
for tick=1,296 do
    w.tick=tick;w:stepCombat()
    if tick<=295 then
        for i=1,5 do
            local b=assert(shots[i])
            local t=sample(b)
            close(t[2],(b.x+b.u)/2+.5);close(t[3],(b.y+b.v)/2+.5)
            close(t[10]*t[6],math.min(10,math.max(1,tick-139)))
            close(t[11]*t[7],-144)
            close(t[8],math.min(255,255-(tick-286)*25))
            assert(draws[2][8]==255 and #draws==3)
        end
    end
    local t=sample(w.lookup[id])
    close(t[8],80)
    close(t[10]*t[6],14*math.min(1,math.max(.1,(tick-139)/10)))
    assert(#draws==1)
end
assert(#shots==1 and shots[1].id==id)
-- 2.01 displays the named glow at half intensity, including when
-- Obj_SetAlpha has made its carrier invisible. Numeric ID 40 stays full.
local carrier=e:Obj_Create(A.OBJ_SHOT)
e:ObjShot_SetDelay(carrier,120);e:Obj_SetAlpha(carrier,0)
for _,pair in ipairs{{A.WHITE05,128},{40,255},{A.BLUE03,128},{22,255}}do
    e:ObjShot_SetGraphic(carrier,pair[1])
    draws={}
    R.bullet(w,w.lookup[carrier])
    assert(#draws==1 and draws[1][1]=='builtin/shot.png' and draws[1][8]==pair[2])
end
-- Last Word 365 uses the blue engine disc. Keep the user atlas separate.
R.stockAtlas='stock'
e:Obj_SetAlpha(id,255);e:ObjLaser_SetWidth(id,-22.97)
e:ObjShot_SetGraphic(id,A.BLUE02)
draws={};R.bullet(w,w.lookup[id])
assert(draws[1][1]=='stock' and draws[1][4]==57 and draws[1][5]==64)
close(draws[1][6]*draws[1][10],-22)
e:ObjShot_SetGraphic(id,14)
assert(sample(w.lookup[id])[6]==17)
local card=W.new{stage=7,spell=340,level=0,player=1,testing={safe=true}}
local first,fire,second
for frame=1,985 do
    card:step(0)
    for _,o in ipairs(card.shots)do
        if o.laser and o.moving then fire=fire or frame
        elseif o.laser and o.fireAt==135 then first=first or frame
        elseif o.laser and o.fireAt==105 then second=second or frame end
    end
    if frame==605 then
        local count=0
        for _,o in ipairs(card.shots)do
            if o.laser then
                local t=sample(o)
                assert(t[8]==255 and o.pic==153 and o.t<=o.fireAt)
                close(t[6]*t[10],1)
                if math.abs(o.u-o.x)<.01 then close(t[2]%1,.5)
                else close(t[3]%1,.5)end
                count=count+1
            end
        end
        assert(count==48)
    end
end
assert(fire-first==135 and second-first==360)
local original=R.bullet
local pellets,beams=0,0
R.bullet=function(world,b,...)
    if not b.ally then
        if b.laser or b.delay>0 then assert(pellets==0);beams=beams+1
        else pellets=pellets+1 end
    end
    return original(world,b,...)
end
local firstShot=card.shots[1]
screen.world(card)
assert(pellets>0 and beams>0 and firstShot==card.shots[1])
print('PASS: 341 cross, 135/105 delays, expansion, colour, timed fade and foreground pellets')
