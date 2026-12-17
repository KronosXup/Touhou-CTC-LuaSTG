-- This test uses only its own generated progress and replay files.
package.path='src/?.lua;'..package.path
local S=require('session')
local P=require('profile')
local F=require('savefile')
local R=require('replay')
local function read(path)
    local f=io.open(path,'rb')
    if not f then return end
    local data=f:read('*a')
    f:close()
    return data
end
local function write(path,data)
    local f=assert(io.open(path,'wb'))
    assert(f:write(data));assert(f:close())
end
local function tap(u,k,n)
    for j=1,n or 1 do u:advance(k,1)end
    u:advance(0,1)
end
local function play(u)
    tap(u,0,201);tap(u,32);tap(u,32);tap(u,2);tap(u,32)
    assert(u.scene=='play')
    tap(u,32,250)
end
local function run(root)
    local created=not root
    if created then root=os.tmpname();os.remove(root)end
    F.mkdir(root)
    local path=root..'/records.dat'
    local bak=path..'.bak'
    local function reset()
        for _,file in ipairs{path,bak,path..'.tmp',bak..'.tmp'}do os.remove(file)end
    end
    local function start()return S.new{path=path,seed=9892}end
    assert(not read(path)and not read(bak),'requires a fresh private test directory')
    local a=start()
    assert(a.profile.status=='new'and not a.saveIssue)
    assert(a:save()and a.profile.status=='ok'and read(path)==read(bak))
    play(a)
    assert(a.profile.status=='ok' and not a.saveIssue and read(path)and read(bak))
    a:close()
    assert(P.load(path).selection.player==2)
    local healthy=read(path)
    local bad=healthy:sub(1,math.floor(#healthy/2))
    local top=healthy:match('^(CTC2%-LSTG 1\n)')
    assert(top)
    local legacy=top..healthy:match('^.-\n.-\n(.*)$')
    write(path,legacy);os.remove(bak)
    local u=start()
    assert(u.player==2 and not u.saveIssue)
    u:close()
    assert(read(bak)==legacy and read(path):find('selection _ctcCheck ',1,true))
    local prior=read(path)
    local b=start()
    b.storage.selection.player=4;b.dirty=true;assert(b:save())
    assert(read(bak)==prior and P.load(bak).selection.player==2 and P.load(path).selection.player==4)
    local latest=read(path)
    b.dirty=true;assert(b:save()and read(bak)==prior)
    b:close()
    -- Interrupted reads, malformed values, line-aligned truncation and
    -- a silent numeric change must never repair themselves on disk.
    local cases={'',top,bad,legacy:match('^(.*\n)selection player'),legacy:sub(1,-2),
        healthy:sub(1,-4),healthy:gsub('selection player 2','selection player 4'),
        top..'result HISTORY_BGM 2\nselection player 2\n',
        top..'selection player 1\nselection player 4\n',
        top..'selection replayName !0z\nselection player 2\n',
        top..'result HISTORY_STAGE_TRY [ [ 0 0 ] ]\nselection player 2\n',
        top..'result SPELL_HISTORY_COUNT_GET [ 0 ]\nselection player 2\n',
        top..'selection player nan\n',top..'selection player 1\nselection spell 389\n'}
    for _,data in ipairs(cases)do
        write(path,data);os.remove(bak)
        local t=start()
        assert(t.profile.lock=='corrupt' and not t.profile.backup and t.saveIssue=='corrupt')
        t:save();t:close()
        assert(read(path)==data and not read(bak))
    end
    write(path,bad);write(bak,latest)
    local t=start()
    assert(t.player==4 and t.profile.backup and t.saveIssue=='corrupt')
    play(t)
    t:pause();t:reset();assert(not t:save())
    local tape=t.recording
    assert(R.prepare(tape,t.world) and R.save(t.replayDir,1,'QA',tape))
    local rep=t.replayDir..'/ctc_01.rpy'
    local bytes=read(rep)
    assert(bytes and R.load(t.replayDir,1,true))
    t:enter();t:close()
    assert(read(path)==bad and read(bak)==latest and bytes==read(rep))
    os.remove(path);t=start()
    assert(t.saveIssue=='backup'and t.profile.backup and t.player==4)
    t:close();assert(not read(path)and read(bak)==latest)
    write(bak,bad);t=start();assert(t.saveIssue=='orphan')
    t:close();assert(not read(path)and read(bak)==bad)
    write(bak,latest);write(path,healthy)
    local open=io.open
    io.open=function(file,mode)
        if file==path and mode=='rb'then return nil,'denied',13 end
        return open(file,mode)
    end
    local denied=start()
    assert(denied.saveIssue=='unreadable'and denied.profile.backup)
    io.open=open
    play(denied);denied:close()
    assert(read(path)==healthy and read(bak)==latest)
    -- Stale session must not overwrite concurrent progress or a damaged
    -- file. A successful retry may only replace the version we loaded.
    for _,different in ipairs{bad,latest}do
        write(path,healthy);t=start();write(path,different)
        t.storage.selection.player=3;t.dirty=true
        assert(not t:save() and t.saveIssue=='changed')
        t:close();assert(read(path)==different and read(bak)==latest)
    end
    local commit=F.commit
    for _,target in ipairs{path,bak}do
        for _,phase in ipairs{'stage','commit'}do
            write(path,healthy);write(bak,prior)
            t=start();t.storage.selection.player=3;t.dirty=true
            if phase=='stage'then write(target..'.tmp','pending')
            else F.commit=function(p)if p==target then return false end;return commit(p)end end
            assert(not t:save() and t.saveFailed and t.saveIssue=='write' and t.dirty)
            assert(read(path)==healthy and P.load(bak).selection.player==2)
            F.commit=commit
            if phase=='stage'then
                assert(read(target..'.tmp')=='pending');os.remove(target..'.tmp')
            end
            assert(t:save() and not t.saveFailed and not t.dirty and not t.saveIssue)
            assert(read(bak)==healthy and P.load(path).selection.player==3)
            t:close()
        end
    end
    reset()
    t=start();tap(t,0,215)
    t.storage.selection.player=4;t.dirty=true
    local before,copy=read(path),read(bak)
    write(path..'.tmp','pending')
    tap(t,512)
    assert(not t.exit and t.saveIssue=='write')
    assert(t.exitChoice==1)
    tap(t,512);assert(not t.exit and not t.exitChoice)
    tap(t,512);tap(t,8);tap(t,32)
    assert(t.exit and t.discardProgress)
    t:close()
    assert(read(path)==before and read(bak)==copy)
    reset()
    assert(bytes==read(rep) and R.load(R.directory(path),1,true))
    os.remove(rep);os.remove(R.directory(path))
    if created then os.remove(root)end
    print('PASS progress: initial, upgrade, prior backup, '..#cases..' invalid files, denied, missing, external changes, write and rename retry, title exit, replay')
end
if ...=='tests.progress'then return run end
run()
