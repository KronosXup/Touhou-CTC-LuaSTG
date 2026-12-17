-- Keep the expected numbers independent of the production masks. These
-- bindings feed both the 2.01 virtual keys and the CTCRPY1 frame layout.
package.path='src/?.lua;'..package.path
local Session=require('session')
local api=require('bridge').api
local groups={
    {'Left'}, {'Right'}, {'Up'}, {'Down'}, {'LeftShift','RightShift'},
    {'Z','Enter','NumPadEnter'}, {'X'}, {'C'}, {'LeftControl','RightControl'},
    {'Escape','P','Space'}, {'R'}, {'Q'}, {'F'}, {'F11'},
}
local vk={'LEFT','RIGHT','UP','DOWN','SLOWMOVE','SHOT','BOMB','USER','SKIP'}
local keyboard,down,last={},{}
local count=0
for i,group in ipairs(groups)do
    if vk[i]then assert(api['VK_'..vk[i]]==2^(i-1))end
    for _,name in ipairs(group)do
        count=count+1
        keyboard[name]=100+count
    end
end
keyboard.GetKeyState=function(code)return down[code]end
local engine={Input={Keyboard=keyboard},GetLastKey=function()return last end}
local env=setmetatable({lstg=engine,jit=false},{__index=_G})
local input=setfenv(assert(loadfile('src/input.lua')),env)()
for i,group in ipairs(groups)do
    for _,name in ipairs(group)do
        local code,mask=keyboard[name],2^(i-1)
        down[code]=true
        assert(input.sample()==mask,name)
        down[code]=nil;last=code
        assert(input.sample()==0,name..' repeated on release')
        last=nil
        assert(input.sample()==0)
        last=code
        assert(input.sample()==mask,name..' lost same-batch tap')
        last=nil
        assert(input.sample()==0)
    end
end
down[keyboard.Z]=true
assert(input.sample()==32)
input.reset()
down[keyboard.Z]=nil;last=keyboard.Enter
assert(input.sample()==32)
engine.GetLastKey=nil
for keys=0,16383 do
    for i,group in ipairs(groups)do
        down[keyboard[group[1]]]=bit.band(keys,2^(i-1))~=0
    end
    assert(input.sample()==keys,keys)
end
local s=Session.new{stage=-1,level=1,route=0,player=1,seed=151}
for i=1,168 do s:advance(0,1)end
-- Opposing directions cancel for movement, even with all action bits held.
do
    local w=s.world
    for keys=0,511 do
        local dx=bit.band(keys,2)/2-bit.band(keys,1)
        local dy=bit.band(keys,8)/8-bit.band(keys,4)/4
        local slow=bit.band(keys,16)~=0
        local distance=(slow and 1.7 or 3.9)*.125
        if dx~=0 and dy~=0 then distance=distance*.7071067811865476 end
        w.p.x,w.p.y=224,400
        w:playerInput(keys,.125)
        assert(w.p.slow==slow and w.p.x==224+dx*distance and w.p.y==400+dy*distance,keys)
    end
    w.p.x,w.p.y,w.p.slow=224,400,false
end
local function frame(first,rest,keys,pressed)
    local t=s.recording
    local count=t.count
    s:advance(first,.125)
    assert(t.count==count)
    s:advance(rest,.875)
    assert(t.count==count+1)
    local f=t.block[count]
    assert(f.keys==keys and f.pressed==pressed,'frame '..t.count)
    assert(s.world.keys==bit.band(keys,511))
end
-- X and C take their movement chord from the press. The replay slow
-- flag (512) follows the last movement sample, independent of the chord.
frame(82,5,82,87)
frame(0,0,0,0)
frame(32,16,560,48)
frame(16,16,528,0)
frame(0,0,0,0)
frame(129,18,641,147)
frame(0,0,0,0)
frame(511,511,1023,511)
s.last=16383
s:transition()
assert(s.blocked==3823 and s.pending==0)
s:close()
print('PASS: '..count..' keyboard bindings, 16384 masks, subframe chords and replay bits')
