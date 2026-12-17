-- Only generated records in a disposable directory. The test covers both
-- title shortcuts after an earlier failed save and after returning from play.
package.path='src/?.lua;'..package.path
local S=require('session')
local P=require('profile')
local F=require('savefile')
local function contents(p)
    local f=assert(io.open(p,'rb'))
    local value=f:read('*a')
    f:close()
    return value
end
local function put(p,value)
    local f=assert(io.open(p,'wb'));assert(f:write(value));assert(f:close())
end
local function tap(s,k,n)
    for i=1,n or 1 do s:advance(k,1)end
    if not s.exit then s:advance(0,1)end
end
local function run(root)
    local created=not root
    if created then root=os.tmpname();os.remove(root)end
    F.mkdir(root)
    local path=root..'/records.dat'
    local temp=path..'.tmp'
    local bak=path..'.bak'
    local function start()
        local t=S.new{path=path,seed=9892}
        tap(t,0,215)
        assert(t.scene=='title'and t.world.stage:GetPhase()==t.world.stage.MENU_PHASE_MAIN)
        return t
    end
    assert(not io.open(path,'rb')and not io.open(bak,'rb')and not io.open(temp,'rb'))
    local seed=start()
    seed:close()
    local initial=contents(path)
    assert(P.load(path).selection.player==1)
    local function pending(reason,key)
        put(path,initial);put(bak,initial)
        local t=start()
        local before=contents(path)
        put(temp,'occupied')
        if reason=='first'or reason=='focus'then
            t.storage.selection.player=2;t.dirty=true
            if reason=='focus' then t:pause();t:reset();assert(not t:save())end
        else
            for _,button in ipairs{32,32,2,32}do tap(t,button)end
            assert(t.scene=='play' and t.player==2)
            tap(t,0,175)
            if reason=='pause'then
                t:pause();t:reset();assert(not t:save())
                tap(t,8);assert(t.cursor==2);tap(t,32)
            elseif reason=='lost'then
                t.world.ended='lost';tap(t,0);assert(t.scene=='lost')
                tap(t,8);assert(t.cursor==2);tap(t,32)
            else tap(t,2048)end
            tap(t,0,215)
            assert(t.scene=='title')
        end
        assert(t.storage.selection.player==2)
        if reason~='first'then assert(t.saveIssue=='write'and t.saveFailed)end
        tap(t,key,6)
        assert(not t.exit and t.exitChoice==1 and t.dirty and t.saveIssue=='write')
        assert(contents(path)==before)
        -- An uncorrected retry stays in the dialog. Escape cancels,
        -- including a second press of the original shortcut.
        tap(t,32);assert(not t.exit and t.exitChoice==1)
        tap(t,key);assert(not t.exit and not t.exitChoice and t.dirty)
        tap(t,key);assert(t.exitChoice==1)
        tap(t,8);assert(t.exitChoice==2)
        tap(t,64);assert(not t.exit and not t.exitChoice)
        tap(t,key);assert(t.exitChoice==1)
        return t,before
    end
    for _,why in ipairs{'first','focus','play','pause','lost'}do
        for _,key in ipairs{512,2048}do
            local t,before=pending(why,key)
            assert(os.remove(temp))
            if key==512 then tap(t,32)else assert(t:retrySave())end
            assert(t.exit and not t.saveIssue and not t.dirty and not t.discardProgress)
            t:close()
            local b=start()
            assert(b.player==2 and not b.saveIssue)
            b:close()
            t,before=pending(why,key)
            tap(t,8)
            -- Even when the directory becomes writable at this point,
            -- GameExit must honor the explicit no-save choice.
            assert(os.remove(temp));tap(t,32)
            assert(t.exit and t.discardProgress)
            t:close()
            assert(contents(path)==before)
        end
    end
    put(path,initial);put(bak,initial)
    local t=start()
    t.storage.selection.player=3;t.dirty=true
    put(path,'external')
    tap(t,2048)
    assert(t.exitChoice==1 and t.saveIssue=='changed')
    tap(t,32);assert(not t.exit and not t.exitChoice)
    tap(t,512);tap(t,8);tap(t,32);t:close()
    assert(contents(path)=='external' and contents(bak)==initial)
    -- A profile opened read-only never offered to record new progress.
    t=start();assert(t.saveIssue=='corrupt')
    tap(t,512);assert(t.exit and not t.exitChoice)
    t:close()
    assert(contents(path)=='external' and contents(bak)==initial)
    os.remove(path);os.remove(bak)
    if created then os.remove(root)end
    print('PASS exit: 20 retry/discard paths, stale instance and protected startup')
end
if ...=='tests.exit'then return run end
run()
