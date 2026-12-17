-- Exercise actual Chinese layout without a window or player data.
package.path='src/?.lua;'..package.path
local lang=require('language')
if not lang.spacing then
    assert(not lang.forms or not next(require('zh.spacing')))
    print('PASS: original spacing')
    return
end
local draws={}
package.loaded.gfx={rgb=function()end,pic=function(_,x,y,l,t,w,h,a,rot,k)
    draws[#draws+1]={math.floor(x-w*k*.5+.5),math.floor(y-h*k*.5+.5)}
end}
local T=require('text')
local function line(text)
    draws={}
    local pen=T.print(text,69,418,16,-1,255,0xffffff,.91,nil,'dialogue')
    return draws,pen
end
local spacing=lang.spacing
local verified=false
for text in pairs(spacing.dialogue)do
    if text:find('要的东',1,true) then
        local moved,pen=line(text)
        lang.spacing=nil
        local base,unchanged=line(text)
        lang.spacing=spacing
        assert(unchanged==pen and #moved==#base)
        assert(moved[7][1]==153 and moved[8][1]==169 and moved[9][1]==183)
        assert(moved[7][2]==409 and moved[8][2]==409 and moved[9][2]==408)
        assert(moved[1][1]==base[1][1] and moved[#moved][1]==base[#base][1])
        verified=true
    end
end
assert(verified)
-- These names include a narrow space when fitting the difficulty suffix.
for id,scale in pairs{[983]=99810,[986]=94434}do
    assert(spacing.practice[id][scale])
end
local menu=lang.table('tth_menu').TEX_TEXT_CACHE
for id,sizes in pairs(spacing.practice)do
    for size,offsets in pairs(sizes)do
        local k=size/100000
        local gap=id>=1189 and -1 or -2
        draws={}
        local finish=T.ttc(menu[id+1],23,100,gap,255,0xffffff,k)
        local before=draws
        draws={}
        assert(finish==T.label(id,23,100,gap,255,0xffffff,k) and #draws==#before)
        local j=0
        for i,u in ipairs(menu[id+1][2])do
            if u>=0 then
                j=j+1
                local d=offsets[i]
                assert(draws[j][1]-before[j][1]==(d and d[1]or 0))
                assert(draws[j][2]-before[j][2]==(d and d[2]or 0))
            end
        end
    end
end
print('PASS: dialogue, scaled practice names and comments')
