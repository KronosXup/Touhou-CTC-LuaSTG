-- Exercise cue routing without opening a desktop audio device.
package.path='src/?.lua;'..package.path
local events={}
lstg={LoadSound=function(n,p)assert(n==p)end,PlaySound=function(n,v)
    events[#events+1]={id=n,gain=v}
end}
local A=require('audio')
local w={storage={config={}},tick=441}
local function check(path)
    local n=#events
    A.sound(w,path)
    assert(#events==n+1,'missing '..path)
    A.sound(w,path);assert(#events==n+1,'doubled '..path)
    return events[#events]
end
local shot='player/thc_marisa/se/playershot.wav'
local s=check(shot)
assert(s.gain>=.4 and s.gain<=.65)
assert(check('@destroy').id=='se/seenemyexplode01.wav')
check('@graze')
local sel=check('@accept')
w.tick=300
assert(check('@accept').id==sel.id)
w.tick=306;w.player={SE_SHOT=shot};w.feedback={volley=true,allies={}}
local n=#events
A.respond(w);A.respond(w);w.tick=w.tick+1;A.sound(w,shot)
assert(#events==n+1)
w.storage.config.CONFIG_SE=false;w.tick=311;A.sound(w,shot)
assert(#events==n+1)
print('PASS: shot gain, early cue, graze, enemy break, mute and title transitions')
