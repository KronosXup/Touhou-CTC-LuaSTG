-- Normal 1B and 1C, held Ctrl. The script's two timed lines are
-- 30/90. Count from the first visible line on the stage clock.
package.path='src/?.lua;'..package.path
local W=require('world')
local A=require('bridge').api
local function event(name)
    local w=W.new{stage=-1,player=1,route=0,level=1,testing={safe=true}}
    local s=w.stage
    s.Stage1A=function()coroutine.yield(600)end
    for _=1,172 do w:step(0)end
    w:event({path='script/thc/'..name..'.dnh'},'Talk')
    return w
end
for name,times in pairs{
    kaguya0={0,33,38,43,136,141,146,151,156,161,166},
    medicine0={0,33,38,43,136,141,146,151,156,161},
    kaguya99={0,33,38},medicine99={0,33,38}
}do
    local w=event(name)
    local count=0
    local key=256
    for t=1,252 do
        w:step(key)
        local d=w.dialog
        if not d then
            assert(count==#times-1 and t==21+times[#times],name..' end '..t)
            break
        end
        if d.line and d.line>count then
            count=d.line
            assert(t==21+times[count],name..' line '..count..' on '..t)
        end
    end
    assert(not w.dialog,name)
end
local w=event('kaguya0')
local origin=w.p.x
for _=1,8 do w:step(2)end
assert(w.p.x>origin)
for _=9,50 do w:step(0)end
assert(w.dialog.line==1)
w:step(32);assert(w.dialog.line==2)
for _=1,4 do w:step(0)end
w:step(32);assert(w.dialog.line==3)
print('PASS: timed text, held Ctrl, manual Z and movement in dialogue')
