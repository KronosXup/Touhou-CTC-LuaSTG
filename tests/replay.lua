-- This test uses its own directory, including all failure/overwrite cases.
package.path='src/?.lua;'..package.path
local Session=require('session')
local R=require('replay')
local Files=require('savefile')
local Profile=require('profile')
local Name=require('replayname')
assert(Name.limit==8 and Name.valid('') and Name.valid('ABCDEFGH') and Name.valid('  ~'))
assert(not Name.valid('123456789') and not Name.valid('A\0B') and not Name.valid('字'))
local labels={}
for y=1,7 do
    for x=1,13 do labels[#labels+1]=Name.key(x,y) end
end
assert(table.concat(labels)=='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+-=.,!?@:;[]()_/{}|~^#$%&* backspacefinish')
local root=os.tmpname()
os.remove(root);Files.mkdir(root)
local path=root..'/records.dat'
local dir=R.directory(path)
local file=dir..'/ctc_01.rpy'
local function read(name)
    local f=assert(io.open(name,'rb'))
    local bytes=f:read('*a')
    f:close()
    return bytes
end
local function write(name,bytes)
    local f=assert(io.open(name,'wb'));assert(f:write(bytes));assert(f:close())
end
local function tap(s,...)
    for _,k in ipairs({...})do s:advance(k,1);s:advance(0,1)end
end
local function wait(s,n)
    for _=1,n do s:advance(0,1)end
end
local function title(s)
    wait(s,191)
    local e=s.world.stage
    assert(s.scene=='title'and e:GetPhase()==e.MENU_PHASE_MAIN and e.MENU_SIZE_MAIN==7)
    tap(s,8,8,8,32)
    assert(s.scene=='replay'and s.replayMenu.page=='browse')
end
local function page(s,name)
    assert(s.scene=='replay'and s.replayMenu.page==name,name)
end
local function state(w)
    local p=w.p
    return table.concat({w.tick,w.seed,w.keys,w.oldkeys,w.score,w.graze,w.points,w.misses,
        p.lives,p.bombs,p.inv,p.death,p.respawn,tostring(p.slow),('%.17g/%.17g'):format(p.x,p.y),
        #w.shots,#w.enemies,#w.items,#w.allies,#w.objects,#w.flares,w.player.m_nInYanGauge or 0},',')
end
local s=Session.new{stage=-1,route=2,player=4,level=2,seed=494982,path=path,
    storage={config={CONFIG_PLAYER=5,CONFIG_CONTINUE=4,CONFIG_BGG_FOG=false},selection={}}}
local w=s.world
local frames={}
for n=1,1850 do
    local key=n%67==0 and 64 or n%123==0 and 128 or 32
    local dx=n%203<97 and 1 or 2
    local slow=n%121<53 and 16 or 0
    s:advance(dx+key+slow,.125)
    s:advance(dx+4,.125)
    s:advance(8+slow,.25)
    s:advance(32+slow,.5)
    assert(w.tick==n and s.scene=='play')
    frames[n]=state(w)
end
s:advance(17,.375)
local x,y=w.p.x,w.p.y
s:advance(512,.125)
assert(s.scene=='pause')
local tick=w.tick
tap(s,8,8)
s:advance(32,.125)
for i=1,60 do s:advance(32,.125)end
page(s,'confirm')
assert(not s.replayMenu.yes and not io.open(file,'rb'))
s:advance(0,.1)
tap(s,32)
assert(s.scene=='pause'and s.cursor==3 and s.world==w)
tap(s,32,4,64)
assert(s.scene=='pause'and s.cursor==3 and w.tick==tick)
tap(s,32,4,32);page(s,'slots')
tap(s,4);assert(s.replayMenu.slot==25)
tap(s,8,32);page(s,'name')
tap(s,32,2,32,64,64,64);page(s,'slots')
assert(not io.open(file,'rb'))
tap(s,32,32,2,32,2,32,2,32,2,32,2,32,2,32,2,32)
local m=s.replayMenu
assert(m.name=='ABCDEFGH'and m.x==13 and m.y==7)
assert(w.tick==tick and w.p.x==x and w.p.y==y)
tap(s,32);page(s,'slots')
local bytes=read(file)
assert(bytes:sub(1,7)=='CTCRPY1'and #bytes==176+tick*24)
assert(m.rows[1].name=='ABCDEFGH'and Profile.load(path).selection.replayName=='ABCDEFGH')
-- Save another copy. Re-enter an occupied slot, erase the final letter,
-- fail the atomic rename once, and retry without losing the old file.
tap(s,4,32,32)
assert(m.rows[25].name=='ABCDEFGH')
tap(s,8,32,64)
assert(m.name=='ABCDEFG')
local commit=Files.commit
Files.commit=function()return nil end
tap(s,32)
Files.commit=commit
assert(m.error=='save'and s.world==w and read(file)==bytes)
assert(not io.open(file..'.tmp','rb'))
tap(s,32,32)
page(s,'slots')
bytes=read(file)
assert(m.rows[1].name=='ABCDEFG'and bytes~=read(dir..'/ctc_25.rpy'))
tap(s,64)
assert(s.scene=='title'and not s.recording and not s.replayMenu)
s:close()
-- Open from a fresh process-like session with a different machine and
-- different resources. No key (including X) may move or bomb in playback.
s=Session.new{path=path,player=1,seed=857}
s.storage.config.CONFIG_PLAYER=2
title(s)
local tw=s.world
local progress=read(path)
tap(s,8,32)
page(s,'browse')
tap(s,4,32);page(s,'stage')
assert(s.replayMenu.tape.h.player==4)
tap(s,64);page(s,'browse')
tap(s,32)
s:advance(32,1)
assert(s.playback and s.world.playerNo==4 and s.world~=w and s.world.storage~=s.storage)
assert(s.world.p.lives==5 and s.player==1)
for i=1,tick do
    local old=s.world
    s:advance(64+32+16+2+128,1)
    if i<tick then assert(state(old)==frames[i],'tick '..i..'\n'..frames[i]..'\n'..state(old))end
    if i==366 then
        s:advance(512,.1);assert(s.scene=='pause'and s.playback)
        wait(s,70);assert(old.tick==366)
        s:advance(512,.1);assert(s.scene=='play')
    end
end
assert(s.scene=='replayEnd'and s.playback.outcome=='end')
assert(s.world.p.x==x and s.world.p.y==y and s.world.p.slow)
assert(s.world.score==w.score and s.world.misses==w.misses)
tap(s,8,32);assert(s.scene=='play'and s.world.tick==1)
s:advance(256,1);assert(s.world.tick==5)
tap(s,1024);assert(s.world.tick==1)
tap(s,2048);page(s,'browse')
assert(s.world==tw and not s.playback and read(path)==progress and read(file)==bytes)
tap(s,64)
for id=5,7 do
    tap(s,8,32);assert(tw.stage:GetPhase()==id)
    tap(s,64);assert(tw.stage:GetPhase()==1)
end
s:close()
-- A short file, bad header, damaged frame and unsupported version are
-- all unplayable without harming the adjacent valid slot.
for _,bad in ipairs{bytes:sub(1,75),'CTCRPY2'..bytes:sub(8),bytes:sub(1,28)..'X'..bytes:sub(30),
        bytes:sub(1,-2)..string.char(bit.bxor(bytes:byte(-1),1)),bytes..'0'}do
    write(file,bad)
    local row,err=R.load(dir,1,true)
    assert(not row and err=='invalid')
end
s=Session.new{path=path};title(s)
tap(s,32)
assert(s.replayMenu.error=='load')
tap(s,64,4,32);page(s,'stage')
tap(s,32)
local before=read(path)
s:close()
assert(read(path)==before)
write(file,bytes)
-- Loss and a continue. Saving from the loss menu does not end the run.
s=Session.new{stage=-1,player=2,level=3,route=3,path=path,storage={config={CONFIG_PLAYER=1}}}
for i=1,6000 do
    s:advance(0,1)
    if s.scene=='lost'then break end
end
assert(s.scene=='lost'and s.world.continueLimit>0)
tap(s,8,8,32);page(s,'slots')
tap(s,8,32,4,1,32,64)
assert(s.scene=='lost'and s.cursor==3 and R.load(dir,2,true))
tap(s,8,32)
assert(s.scene=='play'and s.world.continued and not s.recording)
tap(s,512,8,8)
assert(s.scene=='pause'and s.cursor==4)
tap(s,1024)
assert(s.scene=='play'and s.recording.count==1 and not s.world.continued)
wait(s,200)
tap(s,512,8,8,32,4,32,64)
assert(s.scene=='title'and read(file)==bytes)
s:close()
-- A missing parent must not cost the player the run on a failed save.
s=Session.new{stage=0,replayDir=root..'/missing/replay'}
wait(s,180);local same=s.world
tap(s,512,8,8,32,4,32,32,4,1,32)
assert(s.replayMenu.error=='save')
tap(s,64,64,64)
assert(s.scene=='pause'and s.world==same)
tap(s,64);assert(s.scene=='play'and s.world.tick>180)
s:close()
for _,i in ipairs{1,2,25}do os.remove(('%s/ctc_%02d.rpy'):format(dir,i))end
os.remove(dir);os.remove(path);os.remove(path..'.bak');os.remove(root)
print('PASS: save, cancel, keyboard, 25 slots, overwrite, write failure, corruption, fractional motion, replay, isolation, loss and continue')
