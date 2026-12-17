-- 2.01 at normal speed. Spell numbers here are one-based.
package.path='src/?.lua;'..package.path
local W=require('world')
local A=require('bridge').api
local out={}
local function noop()end
local R={pic=function(...)out[#out+1]={...}end,clip=noop,fill=noop,
    effect=noop,ortho=noop,spellClock=noop,rgb=noop,rgba=noop}
package.loaded.gfx=R
package.loaded.text={print=noop,number=noop}
local screen=require('screen')
local w=W.new{stage=-1,player=1,testing={safe=true}}
local e=w.stage
e.BackGround=noop;e.DrawBottomObject=noop;e.DrawTopObject=noop
w.renderFrame=false
w.player.DrawLoop=noop
w.status=false
w.objects={}
local function probe(t)
    out={}
    for _,f in ipairs(w.flares)do f.t=t end
    local seed=w.seed
    screen.world(w)
    assert(seed==w.seed)
    local rings,lights=0,0
    for _,o in ipairs(out)do
        if o[1]=='builtin/effect.png' then
            assert(o[13]==A.ADD)
            if o[4]==64 and o[5]==0 then rings=rings+1
            elseif o[5]==86 then lights=lights+1 end
        end
    end
    return rings,lights
end
local function check(t,r,l)
    local rings,lights=probe(t)
    assert(r==rings and l==lights,table.concat({t,rings,lights},'/'))
end
e:Concentration01(30)
check(1,2,0);check(21,2,0);check(29,2,0)
w.flares={}
e:Concentration01(60)
check(1,0,0);check(2,0,1);check(30,0,29);check(31,2,29);check(59,2,1)
local x,y=out[2][2],out[2][3]
check(59,2,1);assert(x==out[2][2] and y==out[2][3])
for _,card in ipairs{335,349}do
    local u=W.new{stage=7,spell=card-1,level=1,player=1,testing={safe=true}}
    local charge
    for i=1,5500 do
        u:step(0)
        for _,f in ipairs(u.flares)do
            if f.typ==2 and f.n==6000 then charge=f end
        end
        if charge then break end
    end
    assert(charge and charge.source==u.boss,card)
    u.boss.hp=0
    u:step(0)
    for _,f in ipairs(u.flares)do assert(f~=charge)end
end
print('PASS: 30 and 60 tick charge, repeat draw, 335 and 349 cancel on defeat')
