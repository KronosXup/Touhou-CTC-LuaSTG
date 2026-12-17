local R=require('gfx')
local T=require('text')
local B=require('bridge')
local A=B.api
local language=require('language')
local zh=language.zh
local data=require('shots')
local min,max,floor,abs,sqrt=math.min,math.max,math.floor,math.abs,math.sqrt
local atan2,deg=math.atan2,math.deg
local pic=R.pic
local S={}
local function line(texture,x,y,u,v,l,t,w,h,width,alpha,col,mode,enemyBeam)
    local dx,dy=u-x,v-y
    local length=sqrt(dx*dx+dy*dy)
    if length<.03 then return end
    -- Danmakufu targets integer pixel centres. LuaSTG samples at half
    -- pixels. A 1px warning centred between rows sees only the clear
    -- edge of the beam instead of its white core.
    local shift=enemyBeam and .5 or 0
    local angle=deg(atan2(dy,dx))+(enemyBeam and 270 or 90)
    -- Preserve the near-to-far colour order on the rainbow beam.
    local along=enemyBeam and -length or length
    pic(texture,(x+u)*.5+shift,(y+v)*.5+shift,l,t,w,h,alpha,angle,width/w,along/h,col,mode)
end
function R.bullet(w,b,part)
    local id=b.pic
    local r=(b.ally and data.player or data.enemy)[id]
    if not r then return end
    local x,y=b.x,b.y
    if part and b.basic then
        local theta=math.rad(b.angle)
        x=x+part*b.speed*math.cos(theta);y=y+part*b.speed*math.sin(theta)
    end
    local a=b.explicitAlpha and b.alpha or (b.alpha or 255)*r[5]/255
    local atlas=R.atlas
    local fade=b.missAlpha
    -- A failed stage LSC keeps moving and converts shots at the usual
    -- time. Only their brightness changes during the zero-life sequence.
    if w and w.spellHit and not b.ally and not b.resist and w.boss and w.boss.failLast and w.boss.dying then
        fade=min(fade or 1,max(0,1-4*(w.tick-w.spellHit.tick)/255))
    end
    if fade then
        a=a*fade
        atlas=R.fadingAtlas or atlas
    end
    local color=b.tint and R.rgba(a,unpack(b.tint))or nil
    if b.basic then color=R.rgba(a,r[5],r[5],r[5])end
    local mode=(fade or r[6])and A.ADD or A.ALPHA
    local l,t,sw,sh=r[1],r[2],r[3],r[4]
    if sw<=0 or sh<=0 then return end
    if b.laser and (b.ally or not (b.moving or b.points) or b.t>b.fireAt)then
        local width=b.width
        if not b.ally then
            atlas=R.fadingAtlas or atlas
            mode=A.ADD
            -- The blue wave in Double Core uses the engine's 26px
            -- BLUE02 disc. The separate user sprite 14 is only 17px.
            if b.builtin==A.BLUE02 then
                atlas=R.stockAtlas or 'builtin/shot.png'
                l,t,sw,sh=57,64,26,26
            end
        end
        if b.points then
            local p=b.points
            for i=2,#p do
                local u,v=p[i-1],p[i]
                line(atlas,u[1],u[2],v[1],v[2],l,t,sw,sh,width,a,color,mode)
            end
        elseif b.u then
            local beamAlpha=a
            if not b.ally and not b.moving then
                local age=b.t-b.fireAt
                -- The original rounds the half width down before expansion.
                width=2*B.trunc(width*.5)*max(.1,min(1,(age+1)*.1))
                -- A/B timers dim the shaft by 25 per tick without
                -- narrowing it. The emitter stays lit until deletion.
                if b.kill and b.kill-b.t<10 then
                    beamAlpha=a*(5+25*(b.kill-b.t))/255
                    if b.tint then color=R.rgba(beamAlpha,unpack(b.tint))end
                end
            end
            line(atlas,x,y,b.u,b.v,l,t,sw,sh,width,beamAlpha,color,mode,not b.ally)
            if not b.ally and not b.moving and b.source~=false and not b.clearFrames then
                -- The source is a constant size even on very thin beams.
                -- Use the same embedded charge texture as delayed shots.
                local glow='builtin/shot.png'
                pic(glow,x,y,1,223,32,32,a,0,2,2,R.rgb(a,r[7]),A.ADD)
                pic(glow,x,y,1,223,32,32,a*.76,0,2,2,nil,A.ADD)
            end
        end
        return
    end
    if b.delay>0 then
        -- In 2.01 the additive glow expands to about 96 visible pixels.
        -- g_20 holds this charge for 120 ticks without launching a pellet.
        local size=min(3.36,.46+.064*b.delay)
        -- Built-in shadow charges are half as bright as user shots.
        -- Their invisible carrier has alpha zero, independent of the glow.
        local glowAlpha=fade and a or 255
        if b.builtin then glowAlpha=glowAlpha*128/255 end
        pic('builtin/shot.png',x,y,1,223,32,32,glowAlpha,0,size,size,R.rgb(glowAlpha,r[7]),A.ADD)
        return
    end
    if #r[9]>0 then
        local index=floor(b.age/r[9][1][1])%#r[9]+1
        local d=r[9][index];l=d[2];t=d[3];sw=d[4]-l;sh=d[5]-t
    end
    local angle=b.angle+90
    if r[8]~=0 then angle=b.age*r[8]
    elseif not b.ally and (id<=32 or id>=113 and id<=120)then angle=0
    elseif not b.ally and (id>=105 and id<=112 or id>=205 and id<=208)then
        -- Both butterfly palettes follow the script heading, including
        -- at zero or negative speed. Rotate about the 2.01 pixel centre.
        x=x+.5;y=y+.5
        angle=b.angle%360+90
    end
    pic(atlas,x,y,l,t,sw,sh,a,angle,1,1,color,mode)
end
local function effects(w,layer)
    for _,o in ipairs(w.objects)do if o.layer==layer and not o.dead and #o.vertex>2 then R.effect(o)end end
end
-- Isolate the cosmetic angles from the gameplay random stream.
-- The direction of a given mote is fixed across redraws and pauses.
local directions={}
do
    local seed=6721
    for i=0,1023 do
        seed=B.nextSeed(seed)
        local v=seed*360/4294967296
        directions[i]={v,math.cos(math.rad(v)),math.sin(math.rad(v))}
    end
end
-- On the last step of Tewi's transfer the hidden actor divides by
-- zero in 2.01. Leave the script and its hit state alone. Its attached
-- lights and marker have no screen position until the next step.
local function finiteCoordinate(v)
    return abs(v)<math.huge
end
local function charge(f)
    if not (finiteCoordinate(f.x) and finiteCoordinate(f.y)) then return end
    local sprite='builtin/effect.png'
    -- Each light travels in for 30 ticks. A 30-tick call goes
    -- directly to the two rings with no stream of incoming lights.
    for birth=max(0,f.t-30),min(f.n-31,f.t-2)do
        local age=f.t-1-birth
        local ray=directions[(birth+f.angle)%1024]
        local d=f.r*(1-age/30)
        local x,y=f.x+ray[2]*d,f.y+ray[3]*d
        local alpha=floor(255*age/30)
        if f.typ==2 then
            local scale=4.5-.1*age
            pic(sprite,x,y,0,86,20,28,alpha,ray[1]-90,scale,scale,nil,A.ADD)
        else
            local scale=1.35-age*.033
            pic(sprite,x,y,0,128,128,128,alpha,ray[1]+age*4,scale,scale,nil,A.ADD)
        end
    end
    local t=f.t+30-f.n
    if f.typ==2 and t>0 and t<30 then
        local a=255*(1-t/30)
        for _,r in ipairs{3*(30-t),4.5*t}do
            pic(sprite,f.x,f.y,64,0,64,64,a,0,r/32,r/32,nil,A.ADD)
        end
    end
end
local function hitRings(f,age)
    local size=96*age/(16*30)
    local a=255*max(0,1-(age-1)/16)
    local turn=(f.angle+10)%180-90
    pic('builtin/effect.png',f.x,f.y,0,0,64,64,a,turn,size,.49*size,nil,A.ADD)
    pic('builtin/effect.png',f.x,f.y,0,0,64,64,a,turn+42,size,.49*size,nil,A.ADD)
end
local function flare(f)
    local t=f.t/f.n
    local a=255*(1-t)
    local hit='builtin/effect.png'
    local angle=f.angle
    if f.typ==1 then
        local s=(1-(1-t)^2)*f.r/32
        pic(hit,f.x,f.y,0,0,64,64,a,0,s,s,nil,A.ADD)
        pic(hit,f.x,f.y,0,0,64,64,a,angle,s*1.4,s*.18,nil,A.ADD)
    elseif f.typ==10 then
        if f.t<=0 then return end
        local scale=f.r*f.t/32
        pic(hit,f.x,f.y,0,0,64,64,floor(255-f.alphaStep*f.t),0,scale,scale,nil,A.ADD)
    elseif f.typ==7 then
        hitRings(f,f.t-1)
    elseif f.typ==3 then
        pic(hit,f.x,f.y,0,65,16,20,a,angle+f.t*8,.34,.5,R.rgb(a,0xbbeeff),A.ADD)
    elseif f.typ==4 then
        local theta=math.rad(angle)
        local radius=48+32*math.sin(t*math.pi)
        local s=.25+.75*min(1,t*2)
        pic(R.system,f.x+radius*math.cos(theta),f.y+radius*math.sin(theta),2,136,20,20,.76*a,angle+4*f.t,s,s,nil,A.ADD)
    elseif f.typ==5 then
        local s=f.r*t/32
        pic(hit,f.x,f.y,0,0,64,64,255*(1-t*t),angle+f.t*.75,s,s*(.28+.6*(angle%73)/73),nil,A.ADD)
        pic(hit,f.x,f.y,64,0,64,64,a*.26,0,s*.62,s*.62,nil,A.ADD)
    elseif f.typ==9 then
        -- Short midboss exits use expanding rings behind the pickups.
        local age=f.t-1
        for i=0,7 do
            local elapsed=age-1-2.75*i
            if elapsed>0 and elapsed<39 then
                local ratio=elapsed/39
                local k=elapsed*f.r/30
                local turn=(angle+71*i)%180
                local squash=.13+.3*(i%2)+.35*((angle+43*i)%100)/100
                pic(hit,f.x,f.y,0,0,64,64,255*(1-ratio^2),turn,k,k*squash,nil,A.ADD)
            end
        end
    elseif f.typ==6 then
        local size=f.r*t/32
        for i=0,6 do
            local k=size*(1+i%3*.11)
            pic(hit,f.x,f.y,0,0,64,64,255*(1-t*t),i*48+angle+32*t,k,k*(.2+.12*i),nil,A.ADD)
        end
        pic(hit,f.x,f.y,64,0,64,64,a*.85,0,size*.7,size*.7,nil,A.ADD)
    end
end
local function bar(x,width)
    if width>0 then pic(R.system,x+width*.5,26,0,0,128,11,190,0,width/128,4/11)end
end
-- The pink notches sit on integer pixel centres, three pixels wide.
local function divider(x)
    R.fill(x-1,21,1,9,190,0xff7373)
    R.fill(x+1,22,1,7,190,0xff6565)
    R.fill(x,20,1,11,190,0xff5252)
    R.fill(x,22,1,7,106,0xffdbdb)
    R.fill(x,24,1,3,144,0xfffffe)
end
local function bossInfo(w)
    local b=w.boss
    if not b or b.vanished then return end
    local life=b.lifeBar
    local frac=b.maxhp and min(1,max(0,b.hp)/max(1,b.maxhp))or 1
    if life then
        frac=(life.after+life.part*frac)/life.total
        -- The separate 56-pixel strip counts *subsequent* lives. The
        -- bars are separated by two pixels even on EX and PH.
        local n=life.remaining
        if n>0 then
            local dx=floor(58/n)
            for j=0,n-1 do bar(38+j*dx,dx-2)end
        end
    end
    local fill=min(1,(w.tick-(w.bossStart or 0))/60)
    bar(104,floor(270*frac*fill))
    divider(103);divider(373)
    if life then
        for _,amount in ipairs(life.cuts)do divider(103+floor(270*amount/life.total))end
    end
    T.number(b.limit>=0 and floor(b.limit/60)or 99,390,32)
end
local function hud(w)
    local p=w.p
    local labels='art/labels.png'
    pic(labels,473,70.5,0,0,58,19);pic(labels,473,96.5,0,24,58,19)
    pic(labels,473,122.5,0,48,58,19);pic(labels,478,192.5,0,72,58,21)
    pic(labels,467,229.5,0,96,58,21);pic(labels,563.5,122.5,0,120,11,19)
    T.number(string.format('%010d',floor(w.score)),512,70)
    T.number(w.graze,512,96)
    T.number(string.format('%04d',w.points),512,122)
    T.number(string.format('%04d',w.nextExtend>0 and w.nextExtend or 9999),578,122)
    local lives=min(7,p.lives-1)
    if p.icon then
        local f,l,t,r,b=unpack(p.icon)
        for i=0,lives-1 do pic(f,lives==7 and 524+110*i/6 or 522+20*i,192,l,t,r-l,b-t,255,0,20/(r-l),20/(b-t))end
    end
    for i=0,min(p.bombs,7)-1 do pic(R.system,512+20*i,230,1,65,16,16)end
    local last=w.boss and w.boss.last
    if last then pic(R.system,575,193,1,180,128,20)end
    if last or w.stage.m_nSpellPracticeID and w.stage.m_nSpellPracticeID>=0 then pic(R.system,560,230,1,180,128,20)end
    if w.boss and w.boss.marker then
        local x=w.boss:GetX()
        if finiteCoordinate(x) then
            x=max(56,min(392,x))
            pic(R.system,x,472,1,160,48,16,abs(x-p.x)<24 and 54 or 172)
        end
    end
    T.print(string.format('%.2ffps',w.logicRate or 60),565,470,12,-1,218,0xcfcfcf)
end
local colors={BLUE=0xaecfff,RED=0xffbbb0,PURPLE=0xe1b7ff}
local function dialogueLine(text)
    local rows={}
    local color=colors.BLUE
    local scale=.91
    for line in (text:gsub('\\n','\n')..'\n'):gmatch('([^\n]*)\n')do
        local c=line:match('^\\c%[(%w+)%]')
        line=line:gsub('\\c%[%w+%]','')
        color=colors[c]or color
        scale=min(scale,322/max(1,T.width(line,16,-1,'dialogue')))
        rows[#rows+1]={line,color}
    end
    local extra=language.spacing and #rows==2 and 1 or 0
    local y=400-extra
    for _,row in ipairs(rows)do
        T.print(row[1],69,y,16,-1,255,row[2],scale,nil,scale>=.89 and 'dialogue')
        y=y+17+2*extra
    end
end
local function dialogue(w,d)
    local text=d.text or''
    for _,side in ipairs({A.LEFT,A.RIGHT})do
        local ch=d.chars[side]
        if ch and ch.img then
            local l,t=ch.l or 0,ch.t or 0
            local width,height=(ch.r or 192)-l,(ch.b or 320)-t
            local dt=min(1,(w.tick-(ch.moving or -60))/12)
            local retreat=ch.back and dt or 1-dt
            local entry=1-min(1,(w.tick-ch.born)/12)
            local posit=side==A.RIGHT and 320+8*retreat or 128-8*retreat
            pic(ch.img,posit,304+320*entry*entry+15*retreat,l,t,width,height,255-127*retreat)
        end
        local name=d.names[side]
        if name then
            local width=min(260,max(86,T.width(name[1],16,-3)+12,T.width(name[2],12,-3)*.78+12))
            local x=404-width
            R.fill(x,331,width,43,192,0x2b2b2b)
            local captionScale=min(.78,(width-12)/max(1,T.width(name[2],12,-3)))
            T.print(name[2],x+14,342,12,-3,255,0xffbbb0,captionScale,nil,captionScale>=.7799 and 'caption')
            T.print(name[1],x+15,361,16,-3,255,0xffbbb0,min(1,(width-12)/max(1,T.width(name[1],16,-3))),nil,'name')
        end
    end
    if #text>0 then
        R.fill(48,384,352,48,192,0x2b2b2b)
        dialogueLine(text)
    end
end
local function reward(w)
    local z=w.award
    if not z then return end
    local alpha=255*min(1,z.t/10,(120-z.t)/25)
    pic('art/reward.png',220,123.5,0,0,184,23,alpha)
    local digits=tostring(z.value)
    local start=224-#digits*5.5
    pic('art/reward.png',start-8.5,161,128,30,15,14,alpha)
    for i=1,#digits do pic('art/reward.png',start+11*i-5.5,161,(digits:byte(i)-48)*12,30,11,14,alpha)end
end
-- Use the game font for the IN-style failure notice. Keep it in the
-- playfield and finish before the earliest spell practice retry menu.
local failedText='Last Spell Failed'
local function failedSpell(w)
    local f=w.spellHit
    if not f then return end
    local t=w.tick-f.tick
    if t<22 then R.fill(32,16,384,448,108*(1-t/22)^2,0xfffaff)end
    if t<16 then hitRings(f,t)end
    if t<=5 or t>=76 then return end
    local x=128+300*max(0,1-(t-5)/16)^3
    local alpha=255*min(1,(t-5)/8,(76-t)/14)
    T.print(failedText,x+1,175,24,3,alpha,0x381940)
    T.print(failedText,x,174,24,3,alpha,0xffbde4)
end
local function drawBase(w)
    local s=w.stage
    w.drawState.fstart=nil;w.drawState.z=false
    pic('img/stg_frame.png',320,240,0,0,640,480)
    R.clip(true)
    s:BackGround()
    -- Danmakufu starts @BackGround on declaration, not at script entry.
    -- In particular Lily warps for 55 ticks before her spell. Scale, alpha
    -- and texture state from the sprite cannot bleed into the background.
    local boss=w.boss
    if boss and boss.bonus>0 then
        if boss.postEnd then
            R.fill(32,16,384,448,255)
        elseif boss.BackGround then
            local sprite=boss.draw
            local background=boss.backgroundDraw or {}
            -- The script may override this 60-tick default with SetAlpha.
            local age=boss.age-(boss.bonusAt or boss.age)+1
            background.a=min(255,floor(255*age/60))
            boss.backgroundDraw,boss.draw=background,background
            boss:BackGround()
            boss.draw=sprite
        end
    end
    R.ortho()
    if w.blur and w.blur.kind==A.ALL then R.beginTrail(w)end
    effects(w,0)
    s:DrawBottomObject()
    effects(w,1)
    for _,e in ipairs(w.enemies)do
        if e.DrawLoop and not e.dead and (not e.postEnd or e.exitBurst)then e:DrawLoop()end
    end
    for _,f in ipairs(w.flares)do
        if f.typ~=2 and f.typ~=8 then flare(f)end
    end
    effects(w,2)
end
local cached,cacheTick
local cacheBase=os.getenv('CTC_CACHE')~='0'
function S.world(w,hideRetry)
    local s,p=w.stage,w.player
    local all=w.blur and w.blur.kind==A.ALL
    if cacheBase and s.m_bResume and w.renderFrame and not all then
        -- The background and enemy sprites are driven by script ticks.
        -- A subframe redraw only needs the current player and the upper layers.
        if cached~=w or cacheTick~=w.tick then
            R.startUnderlay();drawBase(w);R.endUnderlay()
            cached=w;cacheTick=w.tick
        end
        pic('underlay',320,240,0,0,640,480)
        R.clip(true)
    else
        cached=nil
        drawBase(w)
    end
    local flash=w.feedback
    local hidden=w.spellHit and w.tick-w.spellHit.tick<60
    if not hidden and (w.p.inv>0 and w.p.lives>0 and w.p.respawn<=0 and w.p.death<=0 and not w.dialog and w.status or flash and flash.guard)then
        local f=flash and flash.guard and 1 or min(1,w.p.inv/max(1,w.p.guard or 180))
        pic(R.system,w.p.x,w.p.y,0,384,128,128,234,-w.tick*2,f,f,R.rgb(234,0xff8b8b),A.ADD)
    end
    -- The scripted ornament, gauge and player sprite go out together.
    -- The two options are independent effect objects and stay on the field.
    local ship=w.p
    local visible=not hidden and (ship.death<=0 and ship.respawn<=0 or flash and flash.guard) and ship.lives>0
    if visible and p.DrawLoop then p:DrawLoop()end
    if flash then
        for _,o in ipairs(flash.objects)do if not o.dead and #o.vertex>2 then R.effect(o)end end
    end
    if w.bomb and w.bomb.DrawLoop then w.bomb:DrawLoop()end
    effects(w,3)
    for _,o in ipairs(w.items)do
        local n=o.kind==A.ITEM_1UP and 0 or o.kind==A.ITEM_BOMB and 1 or 3
        if n==3 then pic('img/item.png',o.x,o.y,21,21,12,12)
        else pic('img/item.png',o.x,o.y,n*18,0,16,16)end
    end
    if w.boss and (not w.boss.postEnd or w.boss.exitBurst)then R.spellClock(w.boss)end
    effects(w,4)
    -- The original draws the player's fire over bomb light and stars.
    for _,b in ipairs(w.allies)do R.bullet(w,b)end
    if flash then for _,b in ipairs(flash.allies)do R.bullet(flash,b,flash.elapsed)end end
    if w.status and visible then
        local strength=ship.slow and 1 or ship.focus
        if strength>0 then
            pic('builtin/shot.png',ship.x,ship.y,1,94,20,20,min(255,510*strength),0,.55*strength,.55*strength)
        end
    end
    local shots=w.blur and w.blur.kind==A.SHOT
    local paint=not shots or R.beginTrail(w)
    if paint then
        for _,f in ipairs(w.flares)do
            if f.typ==2 or f.typ==8 then charge(f)end
        end
        -- Laser light and charges sit behind already released pellets.
        -- Keep the simulation order intact for collisions and script reads.
        for _,b in ipairs(w.shots)do
            if b.laser or not b.script and b.delay>0 then R.bullet(w,b)end
        end
        for _,b in ipairs(w.shots)do
            if b.script and b.DrawLoop then b:DrawLoop()
            elseif not b.laser and b.delay<=0 then R.bullet(w,b)end
        end
        if w.impactShot then R.bullet(w,w.impactShot)end
    end
    if shots then R.endTrail(w,paint)end
    effects(w,5)
    if all then R.endTrail(w,true)end
    if w.status then bossInfo(w)end
    effects(w,6)
    if not (hideRetry and (s.m_nSpellPracticeRetryTime or -1)>=0)then s:DrawTopObject()end
    if w.dialog then dialogue(w,w.dialog)end
    effects(w,7)
    reward(w)
    failedSpell(w)
    R.clip(false)
    if w.renderFrame then
        -- Changing a perspective projection can reset the GPU scissor rectangle.
        local frame='img/stg_frame.png'
        pic(frame,16,240,0,0,32,480)
        pic(frame,528,240,416,0,224,480)
        pic(frame,224,8,32,0,384,16)
        pic(frame,224,472,32,464,384,16)
    end
    effects(w,8)
    if w.status then hud(w)end
end
local selectMachine=require('choice')
local RunView=require('runview')
local ProgressView=require('progressview')
local ReplayView=require('replayview')
local function scene(u)
    if u.scene=='seek'then ReplayView.seek(u);return end
    if u.scene=='replay'and not u.replayMenu.origin then ReplayView.browse(u);return end
    if u.scene=='practice'then require('spellview')(u);return end
    if u.scene=='select'then selectMachine(u);return end
    local w=u.world
    if not w then return end
    if w.tick>0 then S.world(w,u.scene~='play')end
    if u.playback then RunView.viewer(u)
    elseif u.scene=='pause'then RunView.pause(u)
    elseif u.scene=='replay'then
        if u.replayMenu.page=='confirm'then RunView.pause(u)end
        ReplayView.save(u)
    elseif u.scene=='cleared'then RunView.cleared(u)
    elseif u.scene=='lost'then RunView.lost(u)end
end

function S.draw(u)
    scene(u)
    if u.exitChoice or u.saveIssue then ProgressView.draw(u) end
end
return S
