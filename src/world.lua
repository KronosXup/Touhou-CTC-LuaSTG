-- Fixed-rate world for the translated CTC2 scripts. Screen coordinates include the frame.
local B=require('bridge')
local language=require('language')
local A=B.api
local Key=require('keys')
local min,max,floor,ceil,abs,sqrt=math.min,math.max,math.floor,math.ceil,math.abs,math.sqrt
local rad,deg,sin,cos,atan2=math.rad,math.deg,math.sin,math.cos,math.atan2
local single,bearing=B.single,B.bearing
local holdFrames=25
local W={}
W.__index=W
local defResult=require('compiled.result')
local function clamped(x,a,b)return min(b,max(a,x))end
function W.copy(t)
    local result = {}
    for key, value in pairs(t or {}) do result[key] = value end
    return result
end
function W:random()
    self.seed=B.nextSeed(self.seed)
    return self.seed/4294967296
end
function W.new(opts)
    local o=opts or {}
    if o.direct then o.previousContact=false
    elseif o.reference then o.previousContact=true end
    local w=setmetatable({tick=0,oldkeys=0,keys=0,keysHeld=0,seed=o.seed or 897201,
        nextID=0,enemies={},scripts={},objects={},lookup={},shots={},allies={},items={},flares={},queue={},
        data={},storage=o.storage or {},score=0,graze=0,points=0,effects={},nextExtend=100,
        misses=0,continueLimit=0,continues=0,continued=false,renderFrame=true,
        forbidShot=false,forbidBomb=false,normBomb=3,initialLives=3,initial=0,
        left=40,right=40,top=40,bottom=40,timer=0,playerNo=o.player or 1,cheats=o.testing or {},
        trace=o.trace,audio=o.audio,graphics=o.graphics,options=o,drawState={},music=0,slow=0,stop=0},W)
    w.p={x=224,y=400,high=3.9,low=1.7,lives=3,bombs=3,inv=0,death=0,respawn=0,hit=.5,graze=40,
         autoLine=128,grace=16,shots=true,focus=0}
    -- Replays made by the first comparison build keep its actor ordering.
    w.jp201=o.reference and o.stage~=nil and not o.firstReference
    -- 2.01 starts a newly spawned top-level enemy's script on the next
    -- frame. The R2 recording signature keeps its original same-frame start.
    w.deferSpawn=w.jp201 and not o.legacySpawn
    if o.scc then
        w.sccSelection=w.storage.selection or {}
        w.storage={config=W.copy(w.storage.config)}
    end
    w.storage.result=w.storage.result or W.copy(defResult)
    w.storage.config=w.storage.config or {}
    if o.stage~=nil then
        local t=W.copy(w.storage.result)
        t.STAGE=o.stage;t.STAGE_LEVEL=o.level or 1;t.STAGE_SCENARIO=o.route or 0
        t.RESUME_ENABLE=1;t.CUTIN_SPELL_ID=o.spell or 0
        w.storage.result=t
    end
    w.stage=B.new(w,'script/thc/thc.dnh','',224,240)
    if o.scc then require('scc').stage(w,o.scc) end
    w.stage:Initialize()
    if w.jp201 and o.scc then
        w.loadingSCC=true
        w.stage:SetCommonDataEx(w.stage.FLAN_CDNS,w.stage.FLAN_CD_PLAYER_POWER_ENABLE,false)
    end
    w.player=B.new(w,'player/thc_marisa/'..w.playerNo..'.dnh','',w.p.x,w.p.y)
    if w.loadingSCC then
        -- In SCC the player owns the slow-key timer. It stops with the
        -- player while time is frozen, even if the stage keeps running.
        w.player:__SetSlowKeyStateDelayLoop()
    end
    w.player:Initialize()
    return w
end
function W:id(o)
    self.nextID=self.nextID+1;self.lookup[self.nextID]=o;o.id=self.nextID;return self.nextID
end
-- #ScriptNextStep starts a new life, not every new enemy script. Store
-- the part of this life still reserved for later attacks, even before
-- those attacks declare their spells. A single practice card stands alone.
local function startLife(w,e)
    local bars=e.sequence and e.sequence.bars
    if not bars then w.bossStart=w.tick;return end
    local index=e.seqpos
    for n,life in ipairs(bars)do
        if index<=#life then
            if index==1 then w.bossStart=w.tick end
            local total,after=0,0
            local cuts={}
            for j=#life,1,-1 do
                if j==index then after=total end
                total=total+life[j]
                if j>1 then cuts[#cuts+1]=total end
            end
            e.lifeBar={total=total,after=after,part=life[index],cuts=cuts,remaining=#bars-n}
            return
        end
        index=index-#life
    end
end
function W:enemy(path,sub,x,y,s,a,arg,parent,boss,seq,pos)
    if self.ended then return -1 end
    -- Danmakufu has a single boss slot. Stage 5 requests the A/B list,
    -- then also requests D in the same frame. 2.01 keeps the first list.
    -- advanceEnemy releases the slot before starting the next phase.
    if boss and self.boss and not self.boss.final then return -1 end
    local path=B.norm(path)
    local multi=B.units[path]
    if multi and multi[1] then seq,pos=multi,1;path=multi[1]end
    local e=B.new(self,path,sub,x,y,s,a,arg,parent)
    e.isBoss=boss or false
    e.sequence=seq;e.seqpos=pos
    self:id(e);self.enemies[#self.enemies+1]=e
    if boss then
        if self.sccID then require('scc').boss(e) end
        self.boss=e;e.marker=true;startLife(self,e)
        if self.trace then self:trace('boss',path)end
    end
    if self.spawnWindow and (not boss or (pos or 1)==1)then e.born=self.tick end
    if e.Initialize then e:Initialize()end
    if e.born then
        -- New actors see their spawn position on the first tick.
        B.activate(e)
    end
    return e.id
end
function W:event(parent,sub,arg)
    local e=B.new(self,parent.path,sub,224,240,0,0,arg,parent)
    self.dialog=e;e.chars={};e.names={};e.eventStep=0
    if e.Initialize then e:Initialize()end
    if e.MainLoop then
        -- The boss starts moving before the first line. Do not block
        -- player control or freeze a phase while the event opens.
        B.spawn(e,function(actor)
            coroutine.yield(21)
            actor:MainLoop()
        end)
    end
end
function W:advanceEnemy(e)
    local seq,n=e.sequence,(e.seqpos or 0)+1
    if self.boss==e then self.boss=nil end
    if seq and seq[n] and not e.vanished then
        self:enemy(seq[n],'',e.x,e.y,0,0,e.arg,nil,true,seq,n)
    end
end
function W:damage(o,d,bomb)
    if not o or o.dead or o.inv>0 or o.hp<=0 then return end
    local rate=bomb and o.brate or o.rate
    if rate~=0 then
        o.hp=max(0,o.hp-d*rate);o.hitCount=o.hitCount+1;o.flash=2
        if self.jp201 and not bomb then o.hp=single(o.hp)end
        if o.hp==0 then o.killedByPlayer=true end
        -- FLAN already plays damage00/01 at its own cadence through
        -- __PlayDamageSELoop. Only standalone actors lack that hook.
        if o.isBoss and not o.__PlayDamageSELoop and self.tick%3==0 then
            self:sound(o.hp<o.maxhp*.2 and '@low' or '@hit')
        end
    end
    -- SetDamageRateEx also forwards hits to ordinary enemies. The PH
    -- m_19 fairies are shielded by twelve shadows while Shift is up.
    if o.parent then
        local pr=bomb and o.parentBombRate or o.parentRate
        -- Before a delayed rate is installed, 2.01 still counts the hit
        -- on the parent (zero damage). R2 recordings keep the old skip.
        if self.jp201 and not bomb and pr==nil and not self.options.legacySpawn then pr=0 end
        -- A zero-rate shadow still forwards a hit to its parent.
        if pr and (pr>0 or self.jp201 and not bomb) then self:damage(o.parent,d*pr,bomb)end
    end
end
function W:finishEnemy(e)
    if e.final then return end
    e.drawX,e.drawY=nil,nil
    if not e.postEnd then
        if e.killedByPlayer and not e.isBoss and not e.vanished and not e.timeout then
            self:sound('@destroy')
            self:burst(e.x,e.y,48,16,1)
        end
        -- VanishEnemy is not a kill. Finalizers such as MirageTewi choose
        -- whether to fire retaliation shots from the remaining life.
        if not e.vanished then e.hp=0 end
        e.captured=e.bonus>0 and not e.failed and not e.vanished and (not e.timeout or e.durable)
        if e.captured then
            e.award=e:GetSpellCardBonusScore()
            self.score=self.score+e.award
            self.award={value=e.award,t=0}
            self:sound('@capture')
        end
        if e.isBoss then
            local lastPhase=not e.sequence or not e.sequence[(e.seqpos or 1)+1]
            local practiceClear=e.m_bSpellPractice and lastPhase and not e.vanished
                and not e.m_bDemo and e.lifeEnd==0 and not e.failed and not e.failLast
                and (e.captured or e.timeout)
            if practiceClear then
                -- Survival cards reach zero on a successful capture.
                local burst=self:burst(e.x,e.y,20,53,11)
                if e.captured then e.exitBurst=burst end
            elseif lastPhase and not e.vanished and not e.m_bDemo and not e.m_bSpellPractice and e.lifeEnd==0 then
                e.exitBurst=self:burst(e.x,e.y,16,61,9)
            elseif not lastPhase and not e.vanished and not e.m_bDemo and e.bonus<=0 and e.maxhp and e.maxhp>1 then
                -- The 2.01 intermission ring is already expanding on the
                -- first frame of the next script. It uses no gameplay RNG.
                local ring=self:burst(e.x,e.y,32*.15,60,10)
                ring.alphaStep=255/60;ring.t=1
            elseif not e.vanished and e.bonus>0 and (not e.timeout or e.dying)then
                self:burst(e.x,e.y,e.lifeEnd>0 and 325 or 236,55,6)
            end
            self:clearShots('item')
            if e.failLast then self.p.inv=max(self.p.inv,90)end
            -- The final phase also holds for 25 ticks after the last clear
            -- when there is no zero-life animation (midboss and practice).
            if lastPhase and not e.vanished then
                e.dead=false;e.marker=false;e.circles={};e.targets={}
                e.postEnd=self.tick+holdFrames
                e.lastTaskTick=self.tick+2
                return
            end
        end
    end
    -- Closing shots live until the boss slot is released.
    if e.postEnd then self:clearShots('erase')end
    e.dead=true
    for i=#self.enemies,1,-1 do
        local sub=self.enemies[i]
        if sub.parent==e and not sub.final then
            -- Killed shadows run their own local clear. A retreat skips it.
            sub.vanished=e.vanished or e.hp>0
            self:finishEnemy(sub)
        end
    end
    B.final(e)
    self.lookup[e.id]=nil
    if self.slowOwner==e then self.slow=0;self.slowOwner=nil end
    if e.isBoss then self:advanceEnemy(e)end
end
-- Round the two control points and the two tangents in separate pairs,
-- as in the 2.01 Hermite sampler. A reordered polynomial can change the
-- tick at which an exactly horizontal shot leaves the field.
local function blend(a,b,c,d,x0,x1,u,v)
    local points=single(single(a*x0)+single(b*x1))
    local tangents=single(single(c*u)+single(d*v))
    return single(points+tangents)
end
function W:move(o)
    local m=o.motion
    if m then
        m.i=m.i+1
        local x,y=o.x,o.y
        if m.hermite then
            -- The 2.01 interpolator accumulates 1/n as a float and
            -- checks the next parameter before sampling the current one.
            -- For n=59 this crosses 1 on the last nominal tick. Aya's
            -- rotating pattern can fire as soon as GetSpeed becomes 0.
            local q=m.q
            m.q=single(q+m.delta)
            if m.q>1 then
                o.motion=nil;o.speed=0
            else
                local q2=single(q*q)
                local q3=single(q*q2)
                local u,v=single(3*q2),2*q3
                local a,b=single(single(1-u)+v),single(u-v)
                local c,d=single(single(q-2*q2)+q3),single(q3-q2)
                o.x=blend(a,b,c,d,m.x0,m.x,m.u,m.s)
                o.y=blend(a,b,c,d,m.y0,m.y,m.v,m.t)
                local dx,dy=o.x-x,o.y-y
                o.speed=single(sqrt(dx*dx+dy*dy))
                if dx~=0 or dy~=0 then o.angle=bearing(dx,dy)end
            end
        else
            if m.soft then
                local dx,dy=m.x-x,m.y-y
                local d=sqrt(dx*dx+dy*dy)
                if d<1 then o.motion=nil;o.speed=0
                else o.speed=min(m.limit,d/m.soft)end
            elseif m.i>m.n then
                o.motion=nil;o.speed=0
            end
            if o.speed~=0 then
                o.x=single(x+o.speed*m.ux)
                o.y=single(y+o.speed*m.uy)
            end
        end
    elseif o.speed~=0 then
        if not o.ally and (o.t or o.kind=='script_enemy_main' or o.kind=='script_enemy') then
            o.x,o.y=B.translate(o.x,o.y,o.speed,o.angle)
        else
            local a=rad(o.angle)
            o.x=o.x+o.speed*cos(a);o.y=o.y+o.speed*sin(a)
            if o.closure then o.x,o.y=single(o.x),single(o.y)end
        end
    end
    if o.relative then
        local px,py=o.parent:GetX(),o.parent:GetY()
        o.x,o.y=o.x+px-o.rx,o.y+py-o.ry
        o.rx,o.ry=px,py
    end
end
-- The parent script sees the start of its movement. Its children and
-- DrawLoop see the result of the same step, including the spawn tick.
local function pose(w,e)
    local x,y=e.x,e.y
    w:move(e)
    e.drawX,e.drawY=e.x,e.y
    e.x,e.y=x,y
end
-- Once life reaches zero, ordinary movement stops. Tasks still run on
-- the clear tick and for the first two ticks of the closing animation.
local function closingTasks(e)
    e.age=e.age+1
    B.tasks(e)
    e.circles={};e.targets={}
end
function W:enemyFrame(e)
    if e.drawX then
        e.x,e.y=e.drawX,e.drawY
        e.drawX,e.drawY=nil,nil
    end
    -- VanishEnemy keeps the current draw, advances once, then
    -- finalizes without running another attack or collision callback.
    if e.leave then self:move(e);self:finishEnemy(e);return end
    if e.postEnd then
        if self.tick>=e.postEnd then self:finishEnemy(e)
        elseif self.tick<=e.lastTaskTick then
            closingTasks(e)
            e.dead=false
        end
        return
    end
    if e.parent and (e.parent.final or e.parent.postEnd) and not e.isBoss then e.dead=true;e.vanished=true end
    if e.timeoutClear and not e.dead then closingTasks(e)end
    if e.dead or e.timeoutClear then self:finishEnemy(e);return end
    if e.age==0 and not e.born then self:move(e)end
    if e.inv>0 then e.inv=e.inv-1 end
    if e.flash and e.flash>0 then e.flash=e.flash-1 end
    -- 2.01 samples the initial full timer once. The final active tick
    -- still has life at zero on the clock, before the timeout callback.
    if e.hp>0 and e.timerSet and self.tick>e.timerSet then
        if e.limit>0 then e.limit=e.limit-1
        elseif e.duration>0 then e.timeout=true;e.hp=0 end
    end
    e.circles={};e.targets={}
    B.frame(e)
    e.hitCount=0
    if e.dead and e.vanished and e.hp>0 and not e.isBoss then
        e.dead=false;e.leave=true;e.circles={};e.targets={}
        return
    end
    if e.hp>0 then pose(self,e)end
    -- ShootDownPlayer is issued by either the boss or a child.
    -- Both report zero life for one tick before the clearing effect.
    if e.failLast==self.tick then e.hp=0;return end
    -- In 2.01 a timer loss still runs SetEffectForZeroLife. A timeout
    -- remains a failed capture unless this is a survival spell.
    if e.hp<=0 and not e.dead and e.lifeEnd>0 then
        e.dying=e.dying or 0
        e.dying=e.dying+1
        if e.dying%10==1 then self:burst(e.x,e.y,244,42,5)end
        if e.dying<e.lifeEnd then return end
    end
    if e.timeout and not e.dead and e.lifeEnd==0 then
        -- A spell ending by timeout turns off the life bar one tick
        -- before its projectiles clear and the 25-frame closing hold.
        e.timeoutClear=true
        return
    end
    if e.dead or e.hp<=0 then self:finishEnemy(e)end
end
-- 2.01 keeps the fractional coordinate at the edge by moving back
-- a pixel at a time. Round the final step across a power of two as well.
local function edge(v,lo,hi)
    v=single(v)
    if v<lo-32 or v>hi+32 then return clamped(v,lo,hi)end
    while v<lo do v=single(v+1)end
    while v>hi do v=single(v-1)end
    return v
end
function W:playerInput(keys,span)
    local p=self.p
    local slow=Key.held(keys,Key.SLOW)
    p.slow=slow
    if p.death>0 or p.respawn>0 or self.freezePlayer or self.loadingSCC or not self.stage.m_bResume then return end
    if self.options.direct then
        if self.resumePlayer then return end
        local dx,dy=Key.flight(keys)
        local step=(slow and p.low or p.high)*span
        if dx~=0 and dy~=0 then step=step*.7071067811865476 end
        p.x=clamped(p.x+dx*step,44,404)
        p.y=clamped(p.y+dy*step,32,448)
        return
    end
    if self.options.reference then
        local dx=Key.held(keys,Key.RIGHT) and 1 or Key.held(keys,Key.LEFT) and -1 or 0
        local dy=Key.held(keys,Key.DOWN) and 1 or Key.held(keys,Key.UP) and -1 or 0
        local speed=single(slow and p.low or p.high)
        if dx~=0 and dy~=0 then speed=single(speed/single(1.414))end
        p.x=edge(p.x+speed*dx,44,404)
        p.y=edge(p.y+speed*dy,32,448)
        return
    end
    local dx,dy=Key.axes(keys)
    local v=(slow and p.low or p.high)*span*((dx~=0 and dy~=0)and .7071067811865476 or 1)
    p.x=clamped(p.x+v*dx,44,404);p.y=clamped(p.y+v*dy,32,448)
end
local function advancePlayer(w,preMoved)
    local p=w.p
    if (w.freezePlayer or w.loadingSCC or w.resumePlayer) and p.death<=0 and p.respawn<=0 then
        w.resumePlayer=nil
        B.delay(w.player)
        if w.bomb then B.delay(w.bomb)end
    else w:playerFrame(preMoved)end
end
function W:step(keys,preMoved,pushed)
    self.feedback=nil
    if self.ended then return end
    self.tick=self.tick+1;self.oldkeys,self.keys=bit.band(self.keys,bit.bnot(pushed or 0)),keys or 0
    if self.blur and self.tick>=self.blur.finish then self.blur=nil end
    local p=self.p
    if not preMoved and (self.options.direct or not self.jp201) then
        self:playerInput(self.keys,1)
        preMoved=true
    end
    -- Native contacts use the invulnerability at registration. A counter
    -- which reaches zero during this tick still protects this intersection.
    self.protected=self.jp201 and p.inv>0
    if p.inv>0 and (not self.jp201 or p.lives>0)then p.inv=p.inv-1 end
    -- In normal play the player callback precedes the stage. The SCC
    -- adapter boots the player as the stage finishes loading instead.
    local playerFirst=self.jp201 and not self.sccID
    if playerFirst then advancePlayer(self,preMoved)end
    self.spawnWindow=true
    B.frame(self.stage)
    local d=self.dialog
    if d then
        B.tasks(d)
        if d.dead or #d.tasks==0 then B.final(d);self.dialog=nil end
    end
    if not playerFirst then advancePlayer(self,preMoved)end
    p.focus=p.slow and min(1,p.focus+.05)or 0
    if not self.freezeEnemies then
        local enemies=self.enemies
        local initial=#enemies
        for i,e in ipairs(enemies)do
            local defer=self.deferSpawn and e.born==self.tick and not e.parent and not e.isBoss
            if (i<=initial or e.parent) and not defer then self:enemyFrame(e)end
        end
        B.compact(enemies)
    end
    self.spawnWindow=nil
    -- A post-battle actor can vanish in the same tick as its last line.
    -- That skips the boss MainLoop which normally mirrors OnEvent() for
    -- the next player tick. Release the lock even when that actor is gone.
    if d and not self.dialog then
        local s=self.stage
        s:SetCommonDataEx(s.FLAN_CDNS,s.FLAN_CD_BOSS_EVENT_ENABLE,false)
    end
    self:stepCombat()
    -- The original registers its intersection circle before the next move.
    if self.options.previousContact then p.sampleX,p.sampleY=p.x,p.y end
    -- Freeze on the call tick and for the next n complete frames.
    if self.stop>0 and self.tick>self.stopAt then self.stop=self.stop-1
        if self.stop<=0 then
            -- Shots advance on release; the player resumes one tick later.
            self.resumePlayer=self.jp201 and self.freezePlayer
            self.freezeBG=false;self.freezePlayer=false;self.freezeShots=false
        end
    end
    if self.award then self.award.t=self.award.t+1;if self.award.t>=120 then self.award=nil end end
end
function W:sound(name)
    if self.audio then self.audio.sound(self,name)end
end
function A:GetX()return self.drawX or self.x end
function A:GetY()return self.drawY or self.y end
-- Assigning either axis cancels the active motion and its residual speed.
function A:SetX(v)
    if self.relative then self.rx=self.parent:GetX();v=v+self.rx end
    self.x,self.drawX=v,nil
    self.motion,self.speed=nil,0
end
function A:SetY(v)
    if self.relative then self.ry=self.parent:GetY();v=v+self.ry end
    self.y,self.drawY=v,nil
    self.motion,self.speed=nil,0
end
function A:SetPosition(x,y)
    if self.relative then x=x+self.parent:GetX();y=y+self.parent:GetY() end
    self.x,self.y=x,y
    self.drawX,self.drawY=nil,nil
    self.motion,self.speed=nil,0
end
function A:SetSpeed(n,slow)
    if self.kind=='script_player_main' or self.kind=='script_spell' then
        local p=self.w.p;p.high=n;p.low=slow or n;return
    end
    self.motion=nil;self.speed=n
end
function A:SetAngle(n)self.angle=n;self.motion=nil end
function A:GetSpeed()return self.speed end
function A:GetAngle()return self.angle end
function A:GetAngleToPlayer()
    local p=self.w.p
    local a=bearing(p.x-self.x,p.y-self.y)
    return a<0 and single(a+360) or a
end
function A:GetArgument()return self.arg end
function A:GetArgumentDefault(v)return self.arg==nil and v or self.arg end
local function straight(o,x,y)
    local dx,dy=single(x)-o.x,single(y)-o.y
    o.angle=bearing(dx,dy)
    local a=rad(o.angle)
    o.motion={ux=single(cos(a)),uy=single(sin(a)),i=0}
    return single(sqrt(dx*dx+dy*dy))
end
function A:SetMovePosition01(x,y,speed)
    local d=straight(self,x,y)
    self.speed=speed
    self.motion.n=speed>0 and floor(d/speed) or 0
end
function A:SetMovePosition02(x,y,n)
    local d=straight(self,x,y)
    self.speed=n>0 and single(d/n) or 0
    self.motion.n=n
end
function A:SetMovePosition03(x,y,weight,limit)
    straight(self,x,y)
    local m=self.motion
    m.x,m.y,m.soft,m.limit=x,y,max(.000001,weight),limit
end
function A:SetMovePositionRandom01(dx,dy,v,l,t,r,b)
    self:SetMovePosition01(clamped(self.x+self:rand(-dx,dx),l,r),clamped(self.y+self:rand(-dy,dy),t,b),v)
end
function A:SetMovePositionHermite(x,y,r1,a1,r2,a2,n)
    a1,a2=B.radians(a1),B.radians(a2)
    r1=single(r1);r2=single(r2)
    self.motion={x=single(x),y=single(y),x0=single(self.x),y0=single(self.y),hermite=true,q=0,delta=n>0 and single(1/n) or 2,
        u=single(r1*cos(a1)),v=single(r1*sin(a1)),
        s=single(r2*cos(a2)),t=single(r2*sin(a2)),i=0,n=n}
end
function A:SetCoordinateType(ty)
    if ty==A.COODINATE_TYPE_PARENT and self.parent then
        self.relative=true;self.rx,self.ry=self.parent:GetX(),self.parent:GetY()
    end
end
function A:GetPlayerX()return self.w.p.x end
function A:GetPlayerY()return self.w.p.y end
function A:SetPlayerX(x)self.w.p.x=x end
function A:SetPlayerY(y)self.w.p.y=y end
function A:GetPlayerLife()return self.w.p.lives end
function A:GetPlayerBomb()return self.w.p.bombs end
function A:GetPlayerType()return A.USER_PLAYER end
function A:GetPlayerInfo(k)return k==A.PLAYER_SPEED_HIGH and self.w.p.high or self.w.p.low end
function A:GetPlayerScriptName()return self.w.playerNo..'.dnh'end
function A:GetGraze()return self.w.graze end
function A:GetPoint()return self.w.points end
function A:GetScore()return self.w.score end
function A:AddScore(a)self.w.score=max(0,self.w.score+floor(a)) end
function A:AddGraze(a)self.w.graze=max(0,self.w.graze+floor(a))end
function A:AddPoint(n)self.w.points=self.w.points+n end
function A:ExtendPlayer(n)self.w.p.lives=self.w.p.lives+n;self.w:sound('@extend') end
function A:AddBomb(n)self.w.p.bombs=max(0,self.w.p.bombs+n)end
function A:SetInitialBombCount(n)self.w.normBomb=n end
function A:SetNormPoint(n)self.w.nextExtend=n end
function A:SetRateScoreSystemEnable(v)self.w.rateScore=v end
function A:ExpertEx(ex,continues,lives)
    local w=self.w;w.continueLimit=continues;w.p.lives=lives;w.initialLives=lives
end
function A:Clear()self.w.ended='clear'end
function A:Retry()self.w.ended='retry'end
function A:End()
    if self.kind=='script_shot' then
        self.endRequested=true;self.hit=false
    else self.dead=true end
end
function A:VanishEnemy()self.vanished=true;self.dead=true end
function A:BeVanished()return self.vanished or false end
function A:BeParentVanished()return not self.parent or self.parent.vanished or false end
-- Nested bullet scripts still query the firing enemy. Keep the direct
-- creator for child deletion and script ownership.
local function firingEnemy(e)
    local p=e.parent
    while p and p.kind=='script_shot' do p=p.parent end
    return p
end
function A:GetEnemyX()local p=firingEnemy(self);return p and (p.drawX or p.x) or self.x end
function A:GetEnemyY()local p=firingEnemy(self);return p and (p.drawY or p.y) or self.y end
function A:GetEnemyLife()local p=firingEnemy(self);return p and p.hp or 0 end
function A:GetLife()return self.hp end
function A:SetLife(n)self.hp=n;self.maxhp=n end
function A:AddLife(n)self.hp=min(self.maxhp or self.hp,self.hp+n)end
function A:SetInvincibility(v)self.inv=v end
function A:SetDamageRate(a,b)self.rate=a/100;self.brate=(b or a)/100 end
function A:SetDamageRateEx(a,b,c,d)self:SetDamageRate(a,b);self.parentRate=c/100;self.parentBombRate=d/100 end
function A:GetHitCount()return self.hitCount end
function A:SetEffectForZeroLife(frames,blur,slow)self.lifeEnd=frames;self.deathBlur=blur;self.deathSlow=slow end
function A:SetEnemyMarker(v)self.marker=v end
function A:IsBossExisting()return self.w.boss~=nil end
function A:GetEnemyNum()return #self.w.enemies end
function A:EnumEnemyBegin()return 0 end
function A:EnumEnemyEnd()return #self.w.enemies end
function A:EnumEnemyGetID(i)local o=self.w.enemies[i+1];return o and o.id or -1 end
function A:GetEnemyInfoDefault(i,k,d)
    local e=self.w.lookup[i];if not e or e.dead then return d end
    if self.w.jp201 and self.kind=='script_player_main' and e.drawX then
        return k==A.ENEMY_X and e.drawX or e.drawY
    end
    return k==A.ENEMY_X and e.x or e.y
end
function A:CreateEnemyFromFile(f,x,y,v,a,arg)return self.w:enemy(f,'',x,y,v,a,arg,nil,false) end
function A:CreateEnemyBossFromFile(f,x,y,v,a,arg)return self.w:enemy(f,'',x,y,v,a,arg,nil,true)end
function A:CreateEnemyFromScript(sub,x,y,v,a,arg)return self.w:enemy(self.path,sub,x,y,v,a,arg,self,false)end
function A:DeleteAllEnemyWithoutBoss()
    for _,e in ipairs(self.w.enemies)do if not e.isBoss then e.dead=true;e.vanished=true end end
end
function A:SetTimer(sec)self.limit=ceil(sec*60);self.duration=self.limit;self.timerSet=self.w.tick end
function A:GetTimer()return self.limit>=0 and floor(self.limit/60)or 99 end
function A:IsTimeOut()return self.timeout or false end
function A:LastSpell()self.last=true end
function A:SetDurableSpellCard()self.durable=true end
function A:MagicCircle(show)self.magicCircle=B.truth(show)end
function A:SetScore(v)
    self.bonus=v;self.bonusAt=self.age
    self:MagicCircle(true)
    if self.isBoss and v>0 then self.w:sound('@spell')end
end
function A:GotSpellCardBonus()return self.captured or false end
function A:GetSpellCardBonusScore()
    local b=self.isBoss and self or self.w.boss
    if not b then return 0 end
    local p=self.w.p
    if b.failed and not (b.missPending and (p.death>0 or p.respawn>0)) then return 0 end
    -- The score readout follows the active (decremented) timer. A 61 s
    -- Meirin2S at H=190 first reads 2,043,983 after 46 elapsed timer frames.
    local duration=max(1,b.duration or 1)
    local left=b.durable and duration or min(duration,max(0,b.limit+1))
    return floor(3*b.bonus*left/duration)
end
function A:OnEnemySpell()local b=self.w.boss;return b~=nil and b.bonus>0 end
function A:OnEnemyLastSpell()local b=self.w.boss;return b~=nil and b.last==true end
function A:GetMissCountInThisSpell()return self.w.boss and (self.w.boss.misses or 0) or 0 end
function A:OnPlayerMissed()local p=self.w.p;return p.death>0 or p.respawn>0 end
function A:OnBorderOfLife()return self.w.p.death>0 end
function A:OnBomb()return self.w.bomb~=nil end
function A:ForbidBomb(v)self.w.forbidBomb=v end
function A:ForbidShot(v)self.w.forbidShot=v end
function A:SetPlayerInvincibility(n)self.w.p.inv=n;self.w.p.guard=n end
function A:SetRebirthFrame(n)self.w.p.grace=n end
function A:SetRebirthFrameReduction(n)self.w.p.reduction=n end
function A:SetGrazeCircle(n)self.w.p.graze=n end
function A:SetIntersectionCircle(x,y,r,damage,erase)
    if self.kind=='script_spell'then self.targets[#self.targets+1]={x=x,y=y,r=r,d=damage or 1,erase=erase}
    else self.w.p.hit=r end
end
function A:SetItemCollectLine(y)self.w.p.autoLine=y end
function A:SetPlayerLifeImage(...)self.w.p.icon={...} end
function A:OnEvent()return self.w.dialog~=nil end
function A:CreateEventFromScript(name,arg)self.w:event(self,name,arg)end
function A:GetEventStep()return self.w.dialog and self.w.dialog.eventStep or self.lastStep or 0 end
function A:SetStep(v)self.eventStep=v;if self.parent then self.parent.lastStep=v end end
function A:SetChar(side,name)
    local ch=self.chars[side]or{born=self.w.tick,back=false}
    ch.img=name
    self.chars[side]=ch
end
function A:MoveChar(side,depth)
    local ch=self.chars[side]
    if ch and ch.back~=(depth==A.BACK)then
        ch.back=depth==A.BACK;ch.moving=self.w.tick
    end
end
function A:DeleteChar(side)self.chars[side]=nil end
function A:SetNameFromText(side,col,name,title)self.names[side]={language.text(self,name),language.text(self,title)}end
function A:DeleteName(side)self.names[side]=nil end
local function showLine(e,text)
    e.text=language.text(e,text)
    e.line=(e.line or 0)+1
    e.lineTime=e.w.tick
end
function A:TextOutB(t,s)
    showLine(self,s)
    coroutine.yield(max(1,t+3))
end
local function dialogueAdvance(e,t,text,skipAt)
    showLine(e,text)
    coroutine.yield(t)
    -- Keep manual confirmation responsive. Only automatic playback
    -- waits through the additional ticks of a timed line.
    while e:GetKeyState(A.VK_SHOT)~=A.KEY_PUSH do
        if bit.band(e.w.keys,A.VK_SKIP)~=0 and e.w.tick-e.lineTime>=skipAt then break end
        coroutine.yield(1)
    end
    e.w:sound('@select')
end
function A:TextOutC(t,s)dialogueAdvance(self,max(5,t),s,t+3)end
function A:TextOut(s)dialogueAdvance(self,5,s,5)end
function A:Slow(n)
    self.w.slow=max(0,n);self.w.slowOwner=n>0 and self or nil
end
function A:TimeStop(n,player,shots,bg)
    local w=self.w
    w.stop=max(0,n);w.stopAt=w.tick
    w.freezePlayer=n>0 and B.truth(player)
    w.freezeShots=n>0 and B.truth(shots)
    w.freezeBG=n>0 and B.truth(bg)
end
function A:IsBGStopping()return self.w.freezeBG or false end
function A:ClearByteCodeCache()end
function A:CompileEnemyFromFile(path)
    local t=B.units[B.norm(path)]
    if t and t[''] then B.link(path)end
end
function A:LoadPlayerShotData(file)self.w.psfile=file end
function A:LoadUserShotData(file)self.w.esfile=file end
function A:SetDefaultStatusVisible(v)self.w.status=v end
function A:SetClearFrameEffectEnable(v)self.w.clearEffect=v end
function A:SetRenderFrame(v)self.w.renderFrame=v end
function A:IsRenderFrame()return self.w.renderFrame end
function A:LoadMusic(file)
    self.w.nextMusic=file
    if self.w.audio then self.w.audio.prepare(file)end
end
function A:PlayMusic(file)
    local w=self.w;w.music=file or w.nextMusic;w.musicStart=w.tick;w.fade=nil
    if w.audio then w.audio.music(w,w.music)end
end
function A:FadeOutMusic(file,n)
    self.w.fade=max(1,n or tonumber(file)or 1);self.w.fadeStart=self.w.tick
end
function A:DeleteMusic(file)
    if self.w.music==0 or file and file~=self.w.music then return end
    self.w.music=0;if self.w.audio then self.w.audio.music(self.w,0)end
end
function A:LoadSE(file)if self.w.audio then self.w.audio.load(file)end end
function A:DeleteSE()end
function A:PlaySE(file)self.w:sound(file)end
function A:LoadGraphic(file)if self.w.graphics then self.w.graphics.load(file)end end
function A:DeleteGraphic()end
function A:SetCollisionA(x,y,r)self.targets[#self.targets+1]={x=x,y=y,r=r}end
function A:SetCollisionB(x,y,r)self.circles[#self.circles+1]={x=x,y=y,r=r}end
function A:SetCollisionBDefault()self.defaultHit=true end
function A:SetShotAutoDeleteClip(a,b,c,d)
    local w=self.w
    w.left,w.top,w.right,w.bottom=a,b,c,d
    -- The preset at stage initialization precedes player creation. 2.01
    -- gives a new player the default 64 px margin until the next clip call.
    if w.player then w.orbClipSet=true end
end
function A:SetShotDirectionType(t)self.shotDirection=t end
function A:SetDefault(n)self.pic=n end
function A:ShootDownPlayer()self.w:die(true)end
function A:UseSpellCard(name,arg)self.w:startBomb(name,arg)end
require('combat')(B,A,W)
require('drawapi')(B,A,W)
return W
