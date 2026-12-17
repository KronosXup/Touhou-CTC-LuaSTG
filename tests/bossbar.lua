-- Check both the compiled #ScriptNextStep boundaries and the quads that
-- actually reach the screen. Draw the UI without running a GPU or a save.
package.path='src/?.lua;'..package.path
local function noop()end
local G={system='system',atlas='atlas',rgb=noop,rgba=noop,clip=noop,ortho=noop,spellClock=noop}
local length,reserves,cuts
function G.pic(file,x,y,l,t,width,height,alpha,a,sx,sy)
    if file=='system' and l==0 and t==0 and y==26 then
        local n=width*sx
        local left=x-n/2
        assert(sy*height==4 and n>0 and n==math.floor(n))
        if left==104 then length=n
        else reserves[#reserves+1]={left,n}end
    end
end
function G.fill(x,y,w,h)
    if y==20 and h==11 and w==1 then cuts[#cuts+1]=x end
end
package.loaded.gfx=G
package.loaded.text={number=noop,print=noop}
local screen=require('screen')
local W=require('world')
local B=require('bridge')
local view={drawState={},status=true,p={x=224,y=400,inv=0,death=0,respawn=0,lives=3,bombs=3,focus=0},
    stage={BackGround=noop,DrawTopObject=noop,DrawBottomObject=noop},player={},enemies={},objects={},flares={},
    shots={},items={},allies={},graze=0,points=0,score=0,nextExtend=100}
local function draw(w)
    local b=w.boss
    length,reserves,cuts=0,{},{}
    view.tick=w.tick;view.bossStart=w.bossStart
    view.boss=b and {lifeBar=b.lifeBar,hp=b.hp,maxhp=b.maxhp,bonus=b.bonus,limit=b.limit,vanished=b.vanished}
    screen.world(view)
    table.sort(cuts)
    return length,#reserves,table.concat(cuts,',')
end
-- Only isolate the actors' tasks for this sweep. World:enemy, the
-- sequence iterator and the bar renderer are the normal production code.
local new=B.new
B.new=function(_,path)return {path=path,maxhp=1,hp=1,bonus=0,limit=600}end
local groups,attacks,lives=0,0,0
local function check(path,seq)
    local name=path:match('([^/]+)%.dnh$')
    local w=setmetatable({tick=100,nextID=0,enemies={},lookup={}},W)
    w:enemy(path,'',224,140,0,0,0,nil,true)
    local k=0
    for i,life in ipairs(seq.bars)do
        lives=lives+1
        local start=w.tick
        local total=0
        for _,n in ipairs(life)do total=total+n end
        local left=total
        for j,n in ipairs(life)do
            k=k+1;attacks=attacks+1
            local b=w.boss
            assert(b and b.path==seq[k] and b.seqpos==k and b.sequence==seq)
            assert(w.bossStart==start,name..' restarted the fill in one life')
            assert(b.lifeBar.total==total and b.lifeBar.after==left-n)
            b.hp,b.maxhp=n,n
            if j==1 then
                for t=0,60 do
                    w.tick=start+t
                    local size,num=draw(w)
                    assert(size==math.floor(270*(t/60))and num==#seq.bars-i)
                end
            end
            local full,num,markers=draw(w)
            assert(full==math.floor(270*(left/total)),name)
            assert(num==#seq.bars-i)
            for v,bar in ipairs(reserves)do
                local dx=math.floor(58/num)
                assert(bar[1]==38+dx*(v-1)and bar[2]==dx-2 and bar[1]+bar[2]<=94)
            end
            if name=='meirin'then
                assert(markers==(i==1 and '103,147,372,373'or'103,148,373'),markers)
            elseif name=='patchouli'and i==1 then
                assert(markers=='103,141,180,372,373',markers)
            end
            local old=full
            for t=0,100 do
                b.hp=n*(100-t)/100;b.bonus=t>=20 and 900 or 0
                w.tick=w.tick+1
                local size,spare,dividers=draw(w)
                assert(size<=old and spare==num and dividers==markers,'jump in '..b.path)
                old=size
            end
            left=left-n
            assert(old==math.floor(270*(left/total)))
            w:advanceEnemy(b)
            if j<#life then
                w.boss.hp,w.boss.maxhp=life[j+1],life[j+1]
                local now,remaining,dividers=draw(w)
                assert(now==old and remaining==num and dividers==markers,'jump at '..b.path)
            end
        end
    end
    assert(k==#seq and not w.boss)
    local _,n,markers=draw(w)
    assert(n==0 and markers=='')
    if name=='suikab'or name=='reimu'then assert(#seq.bars==10)end
end
for k,seq in pairs(B.units)do
    if seq[1]then groups=groups+1;check(k,seq)end
end
assert(groups==45)
B.new=new
-- Real 1A, including the 56 ticks between the change of script and
-- the spell declaration. Both nonspells share their bar with the spell.
local w=W.new{stage=0,route=0,player=1,level=1,seed=127,testing={safe=true}}
local seen,previous={},nil
for _=1,18500 do
    w:step(288)
    local b=w.boss
    if b and b.path:match('meirin[12]s?%.dnh$')then
        local size,num,marks=draw(w)
        if previous and previous.start==w.bossStart then
            assert(previous.marks==marks and num==previous.num)
            if w.tick-w.bossStart>60 then assert(size<=previous.size,'1A HP at '..w.tick)end
        end
        if b.path:match('[12]s%.dnh$')then
            local which=b.path:match('([12])s%.dnh$')
            local key=which..(b.bonus>0 and 'shown'or'pending')
            assert(size<=(which=='1'and 44 or 45)and num==(which=='1'and 1 or 0))
            seen[key]=true
        end
        previous={marks=marks,num=num,start=w.bossStart,size=size}
    elseif seen['2shown']then break end
end
assert(seen['1pending']and seen['1shown']and seen['2pending']and seen['2shown'])
local v=W.new{stage=7,spell=1,route=0,player=1,level=3,testing={safe=true}}
for i=1,270 do v:step(0)end
local _,n,markers=draw(v)
assert(v.boss and not v.boss.sequence and n==0 and markers=='103,373')
print('PASS: 2.01 life groups, real 1A transitions, reserves, practice',groups,lives,attacks)
