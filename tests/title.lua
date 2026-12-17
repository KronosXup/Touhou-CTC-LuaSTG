-- Z can arrive during the initial resource load, the logo, or the menu.
package.path='src/?.lua;'..package.path
local Session=require('session')
local function init()
    return Session.new{testing={safe=true}}
end
local function hold(u,key,n)
    for i=1,n do u:advance(key,1)end
end
for _,tick in ipairs{1,2,30,70,71,72,86,87,88,90,146,260}do
    local u=init()
    local s=u.world.stage
    hold(u,0,tick-1)
    u:advance(32,.125)
    u:advance(0,.875)
    hold(u,0,125)
    assert(u.scene=='title' and s:GetPhase()==s.MENU_PHASE_LEVEL,'tap '..tick)
end
for _,tick in ipairs{1,64,76,86,87,190}do
    local u=init()
    local s=u.world.stage
    hold(u,0,tick-1);hold(u,32,210)
    assert(u.scene=='title' and s:GetPhase()==s.MENU_PHASE_LEVEL,'hold '..tick)
    hold(u,0,2);hold(u,32,26)
    assert(u.scene=='select' and u.selection.mode=='story')
    hold(u,0,2);hold(u,64,20)
    assert(u.scene=='title' and s:GetPhase()==s.MENU_PHASE_LEVEL)
end
for _,cancel in ipairs{'focus','back','reset'}do
    local u=init()
    hold(u,0,13);hold(u,32,2);hold(u,0,4)
    if cancel=='focus'then u:reset()
    elseif cancel=='back'then hold(u,64,1)
    else u:enter()end
    hold(u,0,110)
    assert(u.world.stage:GetPhase()==u.world.stage.MENU_PHASE_MAIN,cancel)
end
print('PASS: first Z during loading, title fade, held confirm, cancel and focus changes')
