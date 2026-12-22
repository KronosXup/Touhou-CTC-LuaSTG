-- Exercise the real SP / stage LSC collision paths, and count just
-- the quads of the hit cue on a stripped-down copy of the playfield.
package.path='src/?.lua;'..package.path
local function noop()end
local sound={}
local function reset()sound={}end
local audio={tick=noop,reset=reset,prepare=noop,pause=noop,load=noop,music=noop}
function audio.sound(w,id)
    if id=='@miss' then sound[#sound+1]=w.tick end
end
local G={system='system',atlas='atlas',fadingAtlas='fade',rgb=noop,rgba=noop,clip=noop,ortho=noop,spellClock=noop}
local ring,ship,focus,guard,label,glint,color
function G.pic(file,x,y,l,t,width,height,alpha,a,sx,sy)
    if file=='builtin/effect.png' and sx>0 then ring=ring+1 end
    if file=='art/focus.png' and l==27 and t==27 and width==10 and height==10 then focus=focus+1 end
    if file=='system' and t==384 then guard=guard+1 end
    if file=='fade' or file=='atlas' then color=alpha end
end
function G.fill(x,y,w,h,a)
    if y==16 then assert(x==32 and w==384 and h==448 and a>0 and a<=108);glint=glint+1 end
end
package.loaded.gfx=G
package.loaded.text={number=noop,print=function(txt,x,y,pt,gap,a)
    if txt=='Last Spell Failed'and y==174 then assert(a>0 and a<=255);label=label+1 end
end}
local screen=require('screen')
local Session=require('session')
local view={drawState={},status=true,stage={BackGround=noop,DrawTopObject=noop,DrawBottomObject=noop},
    player={DrawLoop=function()ship=ship+1 end},enemies={},objects={},flares={},shots={},items={},allies={},
    graze=0,points=0,score=0,nextExtend=100}
local function check(w,t)
    view.p=w.p;view.tick=w.tick;view.spellHit=w.spellHit
    for pass=1,2 do
        ring,ship,focus,guard,label,glint=0,0,0,0,0,0
        screen.world(view)
        assert(ring==(t>0 and t<16 and 2 or 0),'rings at '..t)
        assert(ship==(t>=60 and 1 or 0)and guard==ship,'visibility at '..t)
        assert(focus==(t<6 and 1 or ship), 'focus at '..t)
        assert(label==(t>5 and t<76 and 1 or 0),'label at '..t)
        assert(glint==(t<22 and 1 or 0),'flash at '..t)
    end
end
local function begin(stage,player,spell)
    reset()
    return Session.new{stage=stage,route=0,player=player,spell=spell,level=1,seed=897201,
        testing={safe=stage==0},audio=audio}.world
end
local function collide(stage,player,spell,known)
    local w=begin(stage,player,spell)
    local p=w.p
    local life,bombs,b
    for i=1,13500 do
        if w.boss and w.boss.last then w.options.testing.safe=false end
        life,bombs=p.lives,p.bombs
        w:step(w.options.testing.safe and 288 or 16)
        if w.spellHit then b=w.boss;break end
    end
    local f=assert(w.spellHit)
    assert(b and b.last and b.failed and b.failLast==w.tick and b.misses==1)
    assert(not known or w.tick==known,w.tick)
    assert(f.tick==w.tick and f.x==p.x and f.y==p.y and p.inv==90)
    assert(#sound==1 and sound[1]==w.tick)
    if known==653 then assert(w.impactShot and w.impactShot.dead)end
    local start=w.tick
    local a={x=123,y=250,pic=17,t=3,age=3,angle=30,delay=0}
    local alpha
    for t=0,87 do
        if t>0 then w:step(16);assert(not w.impactShot)end
        if t==1 then w:die(true)end
        assert(w.tick==start+t and #sound==1 and b.misses==1)
        assert(not not w.spellHit==(t<76))
        assert(p.lives==life and p.bombs==bombs and w.misses==0 and p.death==0 and p.respawn==0)
        if t<=76 then check(w,t)end
        if stage==0 and t<60 then
            assert(not b.postEnd and #w.shots>0)
            G.bullet(w,a)
            if alpha then assert(color>0 and color<alpha)end
            alpha=color
            assert(not a.clearFrames and not a.missAlpha)
        end
        if t==(stage==0 and 60 or 1)then assert(b.postEnd==w.tick+25 and not b.captured)end
        if t==(stage==0 and 85 or 26)then assert(b.final and not w.boss)end
        if stage==7 then assert((w.stage.m_nSpellPracticeRetryTime>=0)==(t==87))end
    end
end
for player=1,4 do collide(7,player,3,player==1 and 653 or nil)end
collide(7,1,340,1054)
collide(7,1,387,694)
collide(0,1,0,10249)
-- A scripted laser only signals the first crossing. Neither a clean
-- capture nor a timeout should display the collision message.
for _,mode in ipairs{'force','clear','timeout'}do
    local w=begin(7,1,3)
    for i=1,500 do w:step(16)end
    local b=assert(w.boss)
    assert(not b.failed and b.last and b.bonus>0)
    if mode=='force'then
        b:ShootDownPlayer()
        assert(#sound==1 and b.failLast==w.tick+1 and b.hp>0)
        b:ShootDownPlayer()
        w:step(16)
        assert(w.spellHit and b.hp==0 and not b.postEnd and b.misses==1 and #sound==1)
    elseif mode=='clear'then b.hp=0
    else b.limit=0 end
    for t=1,110 do
        w:step(16)
        if mode~='force'then assert(not w.spellHit and #sound==0)end
    end
    assert(not w.spellHit and b.final and not not b.captured==(mode=='clear'))
end
print('PASS: SP, Last Word, stage LSC, single cue, no loss, clean capture, timeout and scripted hits')
