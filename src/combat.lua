-- Native actor, bullet, laser and player rules for the translated scripts.
return function(B,A,W)
local floor,ceil,abs,min,max,sqrt=math.floor,math.ceil,math.abs,math.min,math.max,math.sqrt
local rad,deg,sin,cos,atan2=math.rad,math.deg,math.sin,math.cos,math.atan2
local single=B.single
local shots=require('shots')
local function clamped(x,a,b)return min(b,max(a,x))end
local function advance(v,a,vmax)
    if a==0 or not a then return v end
    return a>0 and min(v+a,vmax) or max(v+a,vmax)
end
local function accelerate(v,a,limit)
    if not a or a==0 then return v end
    local speed=single(single(v)+single(a))
    limit=single(limit)
    return a>0 and min(speed,limit) or max(speed,limit)
end
local function d2(x,y,u,v)local dx=x-u;local dy=y-v;return dx*dx+dy*dy end
local function lineD(x0,y0,x1,y1,px,py)
    local x,y=x1-x0,y1-y0
    local f=clamped(((px-x0)*x+(py-y0)*y)/max(x*x+y*y,1e-8),0,1)
    return d2(x0+x*f,y0+y*f,px,py)
end
local function circle(x,y,r,a,b,ra)return d2(x,y,a,b)<(r+ra)^2 end
local function isAlly(e)return e.kind=='script_player_main' or e.kind=='script_spell'end
-- 2.01 derives pellet radii from the short side of the sprite. Tall
-- images have multiple sample circles along their local forward axis.
-- Build these once, including the nonuniform spacing of four-part shots.
local shape={}
for id,image in pairs(shots.enemy)do
    local width,height=image[3],image[4]
    local r=max(3,floor(min(width,height)/3)-3)
    local parts=width>0 and floor(height/width) or 0
    local offsets
    if parts>1 then
        offsets={}
        for i=0,parts-1 do offsets[i+1]=r*(i*i-floor(parts/2))end
    end
    shape[id]={r=r,offsets=offsets}
end
local function object(w,id)return w.lookup[id]end
local function tag(o,pic)
    if not pic then return end
    local id=floor(pic)
    o.builtin=id>B.builtinShotBase and id<=B.builtinShotBase+40 and id or nil
    o.pic=o.builtin and id-B.builtinShotBase or id
    if o.ally then
        local t=shots.player[o.pic]
        -- Player shot radii use the shorter side of the source rectangle,
        -- including the transparent collision helpers.
        o.r=t and min(t[3],t[4])*.5 or 3
        -- Marisa C's long missile also has a rear circle. Both parts
        -- consume a single penetration when they strike the same target.
        o.rear=t and o.owner.w.jp201 and t[4]>=2*t[3] and not o.laser
    else
        local s=shape[o.pic]
        o.r=s and s.r or 3
        o.offsets=s and s.offsets
    end
end
function W:burst(x,y,size,duration,typ)
    local f={x=x,y=y,r=size or 24,t=0,n=duration or 18,typ=typ or 1,angle=(self.tick*13+#self.flares*113)%360}
    self.flares[#self.flares+1]=f
    return f
end
function A:Concentration01(n)
    self.w:burst(self.x,self.y,200,n,2).source=self
end
function A:Concentration02(n)
    self.w:burst(self.x,self.y,200,n+30,8).source=self
end
function A:Explosion01(x,y,alphaStep,scaleStep,frames)
    -- The original starts at scale zero on the call tick. Unlike the
    -- generic enemy pop this ring is fixed to a point, even off screen.
    local f=self.w:burst(x,y,32*scaleStep,frames,10)
    f.t=-1
    f.alphaStep=alphaStep
end
function A:CreateItem(kind,x,y)
    self.w.items[#self.w.items+1]={x=x,y=y,kind=kind,t=0}
end
function W:item(x,y)
    if x<24 or y<8 or x>424 or y>472 then return end
    self.items[#self.items+1]={x=x,y=y,t=0,kind=0,value=300+floor(self.graze/40)*10}
end
local function match(b,kind,e)
    return kind==A.ALL or kind==A.CHILD and b.owner==e or kind==A.SHOT and not b.resist
end
-- Obj_BeDeleted goes true at once. The old handle can still move a
-- fading shot. Eirin updates her rotating beam for six more ticks.
local function fadeShot(b)
    -- Fade timers include the current update if invoked from a
    -- callback. Their last samples can be outside the deletion clip.
    if b.clearFrames then return end
    b.beamFade=b.id and b.kind==A.OBJ_LASER
    b.clearFrames=b.beamFade and 11 or 60
    b.kill=nil
    b.auto=false
    b.hit=false
end
-- Each orb pulse asks about 64 overlapping circles. Lazily index the
-- stationary enemy shots during one player callback. Read live flags
-- from the original objects, including removals in the current tick.
local cell,stride=32,512
local extent=cell*stride/2
local function circleList(w,owner,x,y,r,build)
    local list,grid=w.shots,w.pulseGrid
    -- nil outside the player callback, false before its first count.
    if grid==nil or owner~=w.player or #list<16 or r<0 or r>64 then return list end
    -- One pixel of slack covers single-precision rounding near a cell
    -- edge. Fall back to the full list outside the indexed square.
    local pad=r+1
    if abs(x)+pad>=extent or abs(y)+pad>=extent then return list end
    if not grid or grid.size~=#list then
        if not build then return list end
        grid={size=#list,near={}}
        w.pulseGrid=grid
        for i=1,#list do
            local o=list[i]
            if abs(o.x)<extent and abs(o.y)<extent then
                local key=floor(o.y/cell)*stride+floor(o.x/cell)
                local bin=grid[key]
                if not bin then bin={};grid[key]=bin end
                bin[#bin+1]=o
            end
        end
    end
    local near,n=grid.near,0
    local left,right=floor((x-pad)/cell),floor((x+pad)/cell)
    for row=floor((y-pad)/cell),floor((y+pad)/cell)do
        for key=row*stride+left,row*stride+right do
            local bin=grid[key]
            if bin then
                for i=1,#bin do n=n+1;near[n]=bin[i]end
            end
        end
    end
    for i=#near,n+1,-1 do near[i]=nil end
    return near
end
function W:clearShots(mode,kind,e,x,y,r)
    local count=0
    -- Item conversion and fades keep the normal traversal order.
    local list=self.shots
    if mode=='erase'and x and self.pulseGrid then list=circleList(self,e,x,y,r,false)end
    for _,b in ipairs(list)do
        if not b.dead and (not kind or match(b,kind,e)) and (not x or d2(x,y,b.x,b.y)<=r*r)then
            if mode=='fade' then
                -- DeleteEnemyShot starts a 60-tick fade in 2.01. Repeated
                -- requests must not reset a projectile's deadline.
                fadeShot(b)
            else
                if mode=='item'and b.toItem~=false then self:item(b.x,b.y) end
                b.dead=true;b.removedAt=self.tick
            end
            count=count+1
        end
    end
    return count
end
function A:DeleteEnemyShotToItem(kind)return self.w:clearShots('item',kind,self) end
function A:DeleteEnemyShot(kind)return self.w:clearShots('fade',kind,self) end
function A:DeleteEnemyShotToItemInCircle(kind,x,y,r)return self.w:clearShots('item',kind,self,x,y,r)end
function A:DeleteEnemyShotInCircle(kind,x,y,r)return self.w:clearShots('fade',kind,self,x,y,r)end
function A:DeleteEnemyShotImmediatelyInCircle(kind,x,y,r)return self.w:clearShots('erase',kind,self,x,y,r)end
function A:GetEnemyShotCount(kind)
    local n=0
    for _,o in ipairs(self.w.shots)do if not o.dead and match(o,kind or A.ALL,self)then n=n+1 end end
    return n
end
-- Shot queries round each subtraction and product separately. This
-- counter is independent of the player collision and graze geometry.
local function within(x,y,u,v,r)
    local dx,dy=single(x-single(u)),single(y-single(v))
    return single(single(dx*dx)+single(dy*dy))<=r*r
end
function A:GetEnemyShotCountEx(x,y,r,kind)
    x,y,r=B.trunc(x),B.trunc(y),B.trunc(r)
    local n=0
    for _,o in ipairs(circleList(self.w,self,x,y,r,true))do
        if (not o.dead or o.removedAt==self.w.tick) and match(o,kind or A.ALL,self)and within(x,y,o.x,o.y,r) then n=n+1 end
    end
    return n
end
local function shot(e,x,y,s,a,pic,delay,kind)
    local w=e.w
    local o={owner=e,kind=kind or A.OBJ_SHOT,x=x,y=y,speed=s,angle=a,age=0,t=0,auto=true,alpha=255,layer=2,
        delay=B.trunc(delay or 0),ally=isAlly(e),hit=true,hp=1,damage=1,inv=0,tint=e.shotTint,created=w.tick}
    tag(o,pic)
    if kind==A.OBJ_LASER or kind==A.OBJ_SINUATE_LASER then
        o.laser=true;o.len=0;o.width=1;o.resist=true
        o.fireAt=max(0,o.delay)
    end
    local list=o.ally and w.allies or w.shots;list[#list+1]=o
    return o
end
local function direction(e,x,y,a)
    if e.shotDirection==A.PLAYER then
        local p=e.w.p
        return B.add(a,B.bearing(p.x-x,p.y-y))
    end
    return a
end
function A:CreateShot01(x,y,s,a,pic,d)shot(self,x,y,s,direction(self,x,y,a),pic,d)end
function A:CreateShot02(x,y,s,a,acc,lim,pic,d)
    local b=shot(self,x,y,s,direction(self,x,y,a),pic,d);b.acc=acc;b.lim=lim
end
function A:CreateShot12(x,y,vx,vy,gx,gy,lx,ly,pic,d)
    local b=shot(self,x,y,0,0,pic,d);b.vx=vx;b.vy=vy;b.gx=gx;b.gy=gy;b.lx=lx;b.ly=ly
end
function A:CreateLaser01(x,y,s,a,len,width,pic,d)
    local b=shot(self,x,y,s,direction(self,x,y,a),pic,d,A.OBJ_LASER)
    b.moving=true;b.resist=false;b.maxLen=len;b.width=width
end
function A:CreatePlayerShot01(x,y,s,a,damage,pen,pic)
    -- Only this constructor truncates X. Y and Obj_SetPosition keep
    -- their fractional coordinates in the original engine.
    if self.w.jp201 then x=B.trunc(x)end
    local b=shot(self,x,y,s,a,pic,0);b.hp=pen;b.damage=damage;b.basic=true
end
function A:CreateShotFromScript(sub,x,y,s,a,delay,arg)
    local w=self.w
    local o=B.new(w,self.path,sub,x,y,s,a,arg,self)
    -- The sixth argument does not suspend script_shot. Measured
    -- initialization, movement and task ticks agree at 0, 1, 5 and 15.
    o.script=true;o.ally=false;o.t=0;o.hit=true;o.alpha=255;o.delay=0;o.owner=self
    -- Scripted shots run FLAN's own __CheckGoneLoop. Its margin may
    -- exceed the stage clip, and some patterns leave the field and return.
    -- In particular Aya's TenguShot must finish its six/twelve-tick tail.
    if o.__CheckGoneLoop then o.auto=false end
    w.shots[#w.shots+1]=o
    if o.Initialize then o:Initialize()end
    if w.spawnWindow or w.inShots then
        B.activate(o)
    end
end
function A:CreateShotA(id,x,y,d)
    self.plans=self.plans or {}
    self.plans[id]={x=x,y=y,delay=d,events={},children={},direction=self.shotDirection,tint=self.shotTint}
end
local function addEvent(e,id,t,kind,...)
    local plan=e.plans[id]
    if not plan then error('missing shot template '..id) end
    plan.events[#plan.events+1]={t=t,kind=kind,direction=e.shotDirection,...}
end
function A:SetShotDataA(id,t,s,a,rot,acc,lim,pic)addEvent(self,id,t,0,s,a,rot,acc,lim,pic)end
function A:SetShotDataA_XY(id,t,vx,vy,gx,gy,lx,ly,pic)addEvent(self,id,t,1,vx,vy,gx,gy,lx,ly,pic)end
function A:CreateLaserA(id,x,y,len,width,pic,d)
    self:CreateShotA(id,x,y,d);local p=self.plans[id];p.laser='A';p.len=len;p.width=width;p.pic=pic
end
function A:CreateLaserB(id,len,width,pic,d)
    self:CreateLaserA(id,self.x,self.y,len,width,pic,d);self.plans[id].laser='B'
end
function A:CreateLaserC(id,x,y,width,trail,pic,d)
    self:CreateLaserA(id,x,y,0,width,pic,d);local p=self.plans[id];p.laser='C';p.trail=trail
end
function A:SetLaserDataA(id,t,angle,rot,growth,speed,dir)addEvent(self,id,t,2,angle,rot,growth,speed,dir)end
function A:SetLaserDataB(id,t,growth,radial,dr,a,spin,angle,rot)addEvent(self,id,t,3,growth,radial,dr,a,spin,angle,rot)end
function A:SetLaserDataC(id,t,s,a,rot,acc,lim)addEvent(self,id,t,0,s,a,rot,acc,lim)end
function A:SetShotKillTime(id,n)self.plans[id].kill=n end
function A:SetShotColor(r,g,b)self.shotTint={r,g,b}end
function A:SetBombResist()self.resist=true end
function A:AddShot(t,id,k,dist)
    -- A plan can itself be attached to another plan without passing
    -- through FireShot. Insert by time and preserve ties at every level.
    local children=self.plans[id].children
    local at=#children+1
    while at>1 and children[at-1].t>t do at=at-1 end
    table.insert(children,at,{t=t,plan=self.plans[k],dist=dist})
end
local function segment(o,c)
    if c.kind==0 then
        if c[1]~=A.NULL then o.speed=c[1]end
        if c[2]~=A.NULL then
            o.angle=c[2]
            if c.direction==A.PLAYER then
                local p=o.owner.w.p
                o.angle=B.add(o.angle,B.bearing(p.x-o.x,p.y-o.y))
            end
        end
        o.rot,o.acc,o.lim=c[3],c[4],c[5];o.vx=nil
        if c[6]~=A.NULL then tag(o,c[6])end
    elseif c.kind==1 then
        if c[1]~=A.NULL then o.vx=c[1]end
        if c[2]~=A.NULL then o.vy=c[2]end
        o.gx,o.gy,o.lx,o.ly=c[3],c[4],c[5],c[6]
        if c[7]~=A.NULL then tag(o,c[7])end
    elseif c.kind==2 then
        if c[1]~=A.NULL then o.angle=c[1]end
        o.rot,o.growth,o.travel,o.dir=c[2],c[3],c[4],c[5]
    else
        o.growth=c[1]
        if c[2]~=A.NULL then o.distance=c[2]end
        if c[4]~=A.NULL then o.orbit=c[4]end
        if c[6]~=A.NULL then o.angle=c[6]end
        o.dr,o.spin,o.rot=c[3],c[5],c[7]
    end
end
local function launch(e,p,px,py)
    local o=shot(e,p.x+(px or 0),p.y+(py or 0),0,0,p.pic,p.delay,p.laser and A.OBJ_LASER or A.OBJ_SHOT)
    o.plan=p;o.evt=1;o.child=1;o.tint=p.tint
    if p.kill~=nil then
        -- Shot timers start on materialization, mounted laser timers on fire.
        -- 1C's g_20 uses life zero for a warning that never becomes lethal.
        local delay=(p.laser=='A' or p.laser=='B')and 0 or max(0,o.delay)
        o.kill=(p.kill==0 and delay>0)and delay or delay+p.kill+1
    end
    if p.laser then
        o.width=p.width;o.len=p.len;o.trail=p.trail;o.points=p.trail and {} or nil;o.auto=false
    end
    local c=p.events[1]
    if c and c.t<=0 then segment(o,c);o.evt=2 end
    return o
end
function A:FireShot(id)
    local p=self.plans[id]
    if #p.events>1 then table.sort(p.events,function(a,b)return a.t<b.t end)end
    launch(self,p)
end
function A:Obj_Create(kind,role)
    local w=self.w;local o
    if kind==A.OBJ_EFFECT or kind==A.OBJ_SPELL then
        o={kind=kind,owner=self,x=0,y=0,angle=0,speed=0,auto=true,age=0,layer=3,alpha=255,rot=0,sx=1,sy=1,vertex={},targets={}}
        w.objects[#w.objects+1]=o
    else
        o=shot(self,0,0,0,0,0,0,kind)
        if kind==A.OBJ_SINUATE_LASER then o.points={};o.trail=24 end
        if role=='orb' and not w.options.legacyOrb then
            o.orb=true
            w.orbUsed=true
        end
    end
    return w:id(o)
end
function A:Obj_Delete(id)
    local o=object(self.w,id)
    if not o or o.clearFrames then return end
    if self.w.jp201 and self.w.freezeShots and o.ally==false then o.endRequested=true
    else o.dead=true end
end
function A:Obj_BeDeleted(id)local o=object(self.w,id);return not o or o.dead or o.clearFrames~=nil end
function A:Obj_GetX(id)local o=object(self.w,id);return o and o.x or 0 end
function A:Obj_GetY(id)local o=object(self.w,id);return o and o.y or 0 end
function A:Obj_GetAngle(id)local o=object(self.w,id);return o and o.angle or 0 end
-- Handle an explicit enemy-shot move inside a callback as well.
local function movedObject(w,id)
    local o=object(w,id)
    if w.pulseGrid and o and o.ally==false then w.pulseGrid=false end
    return o
end
function A:Obj_SetPosition(id,x,y)local o=movedObject(self.w,id);if o then o.x,o.y=x,y end end
function A:Obj_SetX(id,x)local o=movedObject(self.w,id);if o then o.x=x end end
function A:Obj_SetY(id,y)local o=movedObject(self.w,id);if o then o.y=y end end
function A:Obj_SetSpeed(id,s)local o=object(self.w,id);if o then o.speed=s end end
function A:Obj_SetAngle(id,a)local o=object(self.w,id);if o then o.angle=a end end
function A:Obj_SetAutoDelete(id,v)local o=object(self.w,id);if o then o.auto=v end end
function A:Obj_SetCollisionToPlayer(id,v)local o=object(self.w,id);if o then o.hit=v end end
function A:Obj_SetAlpha(id,a)local o=object(self.w,id);if o then o.alpha=clamped(a,0,255);o.explicitAlpha=true end end
function A:ObjShot_SetGraphic(id,pic)local o=object(self.w,id);if o then tag(o,pic)end end
function A:ObjShot_SetDelay(id,t)
    local o=object(self.w,id)
    if not o then return end
    o.delay=B.trunc(t)
    if o.laser then o.fireAt=o.t+max(0,o.delay)end
end
function A:ObjShot_SetBombResist(id,v)local o=object(self.w,id);if o then o.resist=v end end
function A:ObjShot_ToItem(id,v)local o=object(self.w,id);if o then o.toItem=v end end
function A:ObjShot_SetDamage(id,n)local o=object(self.w,id);if o then o.damage=n end end
function A:ObjShot_SetPenetration(id,n)local o=object(self.w,id);if o then o.hp=n end end
function A:ObjShot_FadeDelete(id)local o=object(self.w,id);if o then fadeShot(o)end end
function A:ObjLaser_SetLength(id,v)local o=object(self.w,id);if o then o.len=v end end
function A:ObjLaser_SetWidth(id,v)local o=object(self.w,id);if o then o.width=v end end
function A:ObjLaser_SetSource(id,v)local o=object(self.w,id);if o then o.source=v end end
function A:ObjLaser_GetEndX(id)local o=object(self.w,id);return o and o.x+(o.len or 0)*cos(rad(o.angle))or 0 end
function A:ObjLaser_GetEndY(id)local o=object(self.w,id);return o and o.y+(o.len or 0)*sin(rad(o.angle))or 0 end
function A:ObjSinuateLaser_SetLength(id,v)local o=object(self.w,id);if o then o.trail=v end end
A.ObjSinuateLaser_SetWidth=A.ObjLaser_SetWidth
function A:ObjSpell_SetIntersecrionCircle(id,x,y,r,d,erase)
    local o=object(self.w,id)
    if o then o.targets[#o.targets+1]={x=x,y=y,r=r,d=d,erase=erase}end
end
function A:ObjSpell_SetIntersecrionLine(id,x,y,u,v,r,d,erase)
    local o=object(self.w,id)
    if o then o.targets[#o.targets+1]={x=x,y=y,u=u,v=v,r=r,d=d,erase=erase}end
end
-- Both ends participate in the old line test. A point near a corner
-- of the strip can be outside the circle drawn from the opposite end.
-- Script queries use the full length. Player contact uses a shorter
-- reach, even for segments of a curved laser.
local function lineDistance(x,y,u,v,px,py,reach)
    local dx,dy=u-x,v-y
    local q=dx*dx+dy*dy
    if q<1e-12 then return math.huge end
    local cap=reach or q
    local ax,ay=px-x,py-y
    if ax*ax+ay*ay>cap or d2(px,py,u,v)>cap then return math.huge end
    local cross=ax*dy-ay*dx
    return cross*cross/q
end
local function beamHit(x,y,u,v,width,px,py,r)
    return lineDistance(x,y,u,v,px,py)<(r+width*.5)^2
end
function A:Collision_Line_Circle(x,y,u,v,width,px,py,r)
    return beamHit(x,y,u,v,width,px,py,r)
end
local function shotSize(o)
    local r=shots.enemy[o.pic]
    return r and min(r[3],r[4]) or 0
end
function A:Collision_Obj_Obj(i,j)
    local a,b=object(self.w,i),object(self.w,j)
    if not a or not b or a.dead or b.dead or a.clearFrames or b.clearFrames or (a.delay or 0)>0 or (b.delay or 0)>0 then return false end
    if a.laser then a,b=b,a end
    if b.laser then
        local len=(b.moving and -1 or 1)*(b.len or 0)
        local u,v=b.x+len*cos(rad(b.angle)),b.y+len*sin(rad(b.angle))
        return beamHit(b.x,b.y,u,v,b.width or 1,a.x,a.y,max(3,floor(shotSize(a)/3)-3))
    end
    -- Object-to-object checks use the shot image, independently of
    -- the smaller radius used when a pellet approaches the player.
    return circle(a.x,a.y,floor(shotSize(a)*.5)-2,b.x,b.y,floor(shotSize(b)*.5)-2)
end
local function outside(w,b)
    local x,y=b.x,b.y
    return x<32-w.left or x>416+w.right or y<16-w.top or y>464+w.bottom
end
-- The travelling laser advances its tail by one actual movement when
-- the beam exceeds its length. Static length/speed division loses a
-- tick on some diagonals because the endpoints are floats.
local function laserOutside(o)
    local x,y=o.tailX or single(o.x),o.tailY or single(o.y)
    local dx,dy=single(o.x-x),single(o.y-y)
    if single(single(dx*dx)+single(dy*dy))>single(o.maxLen*o.maxLen) then
        x,y=B.translate(x,y,o.speed,o.angle)
    end
    o.tailX,o.tailY=x,y
    local off=x<32 or x>416 or y<16 or y>464
    -- A beam born outside is clipped immediately.
    local gone=off and (o.tailOff or o.t==0)
    o.tailOff=off
    return gone
end
local function laserShape(o)
    if o.points then return end
    local a,len=B.single(rad(o.angle)),o.len or 0
    local sa=o.moving and -len or len
    o.u=o.x+cos(a)*sa;o.v=o.y+sin(a)*sa
end
-- Accelerated XY segments project the updated velocity back through
-- a float heading. At 380 ticks, direct component addition misses the
-- measured crossing of the 20-pixel circle in both falling patterns.
local floatPi=single(math.pi)
local function projectVelocity(o)
    if (o.gx or 0)==0 and (o.gy or 0)==0 then return end
    local vx,vy=single(o.vx),single(o.vy)
    local speed=single(sqrt(single(single(vx*vx)+single(vy*vy))))
    local angle=single(single(atan2(vy,vx)*180)/floatPi)
    if angle<0 then angle=single(angle+360)end
    local a=single(single(angle*floatPi)/180)
    o.vx=single(speed*cos(a))
    o.vy=single(speed*sin(a))
end
local function moveBullet(w,o)
    if o.endRequested then o.dead=true;return end
    -- Clip before movement. A moving CreateLaser01 is retired from its
    -- tail at the playfield edge, independently of SetShotAutoDeleteClip.
    if o.auto then
        -- The orb exits at this stage's shot clip, including asymmetric
        -- margins. The other player objects keep their 64 px margin.
        if o.ally and o.id and not o.laser and not (o.orb and w.orbClipSet) then
            if o.x< -32 or o.x>480 or o.y< -48 or o.y>528 then o.dead=true;return end
        elseif o.moving then
            if laserOutside(o)then o.dead=true;return end
        elseif outside(w,o)then o.dead=true;return end
    end
    local plan=o.plan
    local mounted=plan and (plan.laser=='A' or plan.laser=='B')
    o.t=o.t+1
    if o.kill and o.t>=o.kill then o.dead=true;return end
    if o.delay>0 then
        o.delay=o.delay-1
        -- Even the final wait tick is harmless. A pellet with delay d
        -- first moves and touches the player on tick d (zero-based).
        if not mounted then
            if o.laser and not o.moving and not o.points then laserShape(o)end
            return false
        end
    end
    if o.script then
        o.circles={};o.defaultHit=false
        B.frame(o)
    else o.age=o.age+1 end
    if plan then
        local ev=plan.events[o.evt]
        -- A segment at time N begins after N full active movements.
        -- In particular, 30 ticks of -0.4 must bring speed 12 to zero.
        while ev and ev.t<o.age do
            segment(o,ev);o.evt=o.evt+1;ev=plan.events[o.evt]
        end
    end
    if mounted then
        if plan.laser=='B' then
            o.distance=B.add(o.distance or 0,o.dr or 0)
            -- Use the current bearing before the orbital increment.
            local theta=B.radians(o.orbit or 0)
            o.x=B.add(o.owner:GetX(),o.distance*cos(theta))
            o.y=B.add(o.owner:GetY(),o.distance*sin(theta))
            o.orbit=B.add(o.orbit or 0,o.spin or 0)
        else
            o.x=o.x+(o.travel or 0)*cos(rad(o.dir or 0));o.y=o.y+(o.travel or 0)*sin(rad(o.dir or 0))
        end
        -- A retracted split beam remains addressable until its timer expires.
        o.len=max(0,B.add(o.len,o.growth or 0))
        o.angle=B.add(o.angle,o.rot or 0)
        if o.owner.final and not o.kill and o.t>420 then o.dead=true end
    elseif o.vx then
        if o.ally then
            o.vx=advance(o.vx,o.gx,o.lx);o.vy=advance(o.vy,o.gy,o.ly)
            o.x=o.x+o.vx;o.y=o.y+o.vy
        else
            o.vx=accelerate(o.vx,o.gx,o.lx);o.vy=accelerate(o.vy,o.gy,o.ly)
            -- CreateShot12 integrates components directly. Only the
            -- SetShotDataA_XY controller projects to an angle.
            if plan then projectVelocity(o)end
            o.x=B.add(o.x,o.vx);o.y=B.add(o.y,o.vy)
        end
        o.angle=deg(atan2(o.vy,o.vx))
    else
        if o.ally then
            o.speed=advance(o.speed,o.acc,o.lim);o.angle=o.angle+(o.rot or 0)
        else
            o.speed=accelerate(o.speed,o.acc,o.lim)
            -- SetShotDataA corrects by one revolution per tick even
            -- with zero spin. CreateShot01/02 keep the supplied heading.
            if o.rot~=nil then
                o.angle=B.add(o.angle,o.rot)
                if o.angle>360 then o.angle=single(o.angle-360)
                elseif o.angle<0 then o.angle=single(o.angle+360)end
            end
        end
        if o.moving then o.len=min(o.maxLen,o.len+abs(o.speed))end
        if o.orb or (w.jp201 and o.ally and o.speed~=0) then o.x,o.y=B.translate(o.x,o.y,o.speed,o.angle)
        else w:move(o)end
    end
    if o.points then
        local pts=o.points
        pts[#pts+1]={o.x,o.y}
        if #pts>max(2,o.trail)then table.remove(pts,1)end
    elseif o.laser then laserShape(o)end
    if plan and not o.dead then
        -- A child starts at the updated position and moves this tick.
        local child=plan.children[o.child]
        while child and child.t<o.age do
            local d=o.laser and child.dist or 0
            local spawned=launch(o.owner,child.plan,o.x+d*cos(rad(o.angle)),o.y+d*sin(rad(o.angle)))
            -- Reimu's split beams emit ordinary pellets relative to
            -- the source beam. A pellet fired by a pellet is absolute.
            if mounted and not child.plan.laser then spawned.angle=spawned.angle+o.angle end
            -- Mounted beams attached to another mounted beam start
            -- their clocks at one, with their first movement still due.
            if mounted and (child.plan.laser=='A' or child.plan.laser=='B')then
                spawned.t=1;spawned.age=1
                spawned.delay=max(0,spawned.delay-1)
            end
            o.child=o.child+1;child=plan.children[o.child]
        end
    end
end
local function playerShotHit(o,x,y,r)
    if o.laser then
        return lineD(o.x,o.y,o.u or o.x,o.v or o.y,x,y)<(max(0,(o.width or 1)*.25)+r)^2
    end
    local rr=((o.r or 0)+r)^2
    if d2(o.x,o.y,x,y)<rr then return true end
    if not o.rear then return false end
    local u,v=B.translate(o.x,o.y,-o.r,o.angle)
    return d2(u,v,x,y)<rr
end
local function laserDistance(b,x,y)
    if b.points then
        local path=b.points
        -- The engine clips two different index ranges at the ends:
        -- the head counts samples, the tail counts completed intervals.
        local head=max(1,floor(#path/8))
        local tail=max(2,floor((#path-1)/8))
        local nearest=math.huge
        for i=tail,#path-head do
            local u,v=path[i-1],path[i]
            local len=sqrt(d2(u[1],u[2],v[1],v[2]))
            local reach=max(18,len-18)
            nearest=min(nearest,lineDistance(u[1],u[2],v[1],v[2],x,y,reach*reach))
        end
        return nearest
    end
    -- Straight mounted beams are harmless through the first eight
    -- expansion ticks. A travelling laser has no such startup.
    if not b.u then return math.huge end
    if not b.moving and (b.t<=b.fireAt+8 or b.kill and b.kill-b.t<10)then return math.huge end
    local reach=max(18,b.len-18)
    return lineDistance(b.x,b.y,b.u,b.v,x,y,reach*reach)
end
local function graze(w,b)
    local p=w.p
    -- Lasers reset their graze flag at ages 20, 40, ... independently
    -- of the first contact. Travelling beams start aging after delay.
    local epoch=0
    if b.laser then
        local ticks=(b.points or b.moving)and b.age or b.t
        epoch=floor((ticks-1)/20)
    end
    if b.graze==epoch then return end
    b.graze=epoch;w.graze=w.graze+1
    w:sound('@graze')
    w:burst(p.x+(b.x-p.x)*.27,p.y+(b.y-p.y)*.27,10,8,3)
end
-- Event scripts suspend hostile contact without stopping the playfield.
local function dialogShield(w)
    if not w.dialog or w.options.legacyDialogHits then return false end
    w.dialogShieldUsed=true
    return true
end
local function enemyBullet(w,b)
    local p=w.p
    if not b.hit or not p.hit or p.hit<=0 then return end
    -- Finish the graze scan for the contact frame without accepting a second hit.
    local hitThisFrame=w.contactTick==w.tick
    if not hitThisFrame and (w.protected or p.inv>0 or p.death>0 or p.respawn>0)then return end
    if w.dialog and dialogShield(w)then return end
    local x,y=p.sampleX or p.x,p.sampleY or p.y
    if b.laser then
        local d=laserDistance(b,x,y)
        local r=max(0,b.width*.25)+p.hit
        if d<r*r then w:die()
        elseif d<(r+p.graze*.5)^2 then graze(w,b)end
        return
    end
    if b.script then
        for _,shape in ipairs(b.circles)do
            if circle(x,y,p.hit,shape.x,shape.y,shape.r)then w:die();return end
            if d2(x,y,shape.x,shape.y)<(shape.r+p.hit)^2+(p.graze/2)^2 then graze(w,b)end
        end
        if not b.defaultHit then return end
    end
    local dx,dy=x-b.x,y-b.y
    if abs(dx)>=64 or abs(dy)>=64 then return end
    local center=dx*dx+dy*dy
    local d=center
    if b.offsets then
        local a=rad(b.angle)
        local projection=dx*cos(a)+dy*sin(a)
        d=math.huge
        for i=1,#b.offsets do
            local s=b.offsets[i]
            d=min(d,center+s*(s-2*projection))
        end
    end
    local r=(b.r or 3)+p.hit
    if d<r*r then
        if hitThisFrame then return end
        -- FLAN erases the local 6 px around the player. A large pellet
        -- can touch with its rim and keep moving through the border.
        if not b.resist and d2(p.x,p.y,b.x,b.y)<=36 then b.dead=true end
        w:die()
        -- The contact sprite is visible for this draw only. It has
        -- already left the collision and scoring lists.
        if b.dead and not b.script and (p.death>0 or w.spellHit and w.spellHit.tick==w.tick)then
            w.impactShot=b
        end
    elseif d<r*r+(p.graze/2)^2 then graze(w,b)end
end
local function playerBullet(w,o)
    -- 919 skipped the ordinary case. A bomb can clear the visual timer,
    -- and a frozen player can resume later than the next simulation tick.
    local stale
    if o.laser and o.owner==w.player and o.created==w.tick and o.damage==0 then
        if w.beamCutUsed and w.drawState.reentryTick==w.tick-1 then return end
        stale=o.owner.beamRestartTick==w.tick
    end
    for _,e in ipairs(w.enemies)do
        -- The target remains in the collision pass that killed it. In
        -- 2.01 simultaneous pellets all spend their penetration on it.
        if (e.hp>0 or e.absorbAt==w.tick) and not e.dead and (w.jp201 or e.inv<=0 or o.orb) then
            for _,t in ipairs(e.targets)do
                if playerShotHit(o,t.x,t.y,t.r)then
                    if stale then w.beamContactSkipped=true;return end
                    if o.orb or w.jp201 then
                        -- Invincible targets register contact without taking HP.
                        if e.inv>0 then e.hitCount=e.hitCount+1
                        else
                            w:damage(e,single(o.damage),false)
                            e.hp=single(e.hp)
                        end
                    else w:damage(e,o.damage,false)end
                    if e.hp<=0 then e.absorbAt=w.tick end
                    -- A laser keeps its scripted fade/power cycle on contact.
                    if not o.laser then o.hp=o.hp-1 end
                    if w.tick%2==0 then w:burst(o.x,o.laser and t.y or o.y,17,14,4)end
                    if o.orb or (w.jp201 and o.id and not o.laser) then
                        -- Controlled shots spend one penetration per tick.
                        -- The script reads the final position once more before
                        -- it sees deletion and starts its blast.
                        if o.hp<=0 then o.endRequested=true end
                        return
                    end
                    if o.hp<=0 then o.dead=true;return end
                    break
                end
            end
        end
    end
end
local function hits(t,x,y,r)
    local rr=(r+t.r)^2
    if t.u then return lineD(t.x,t.y,t.u,t.v,x,y)<rr end
    return d2(x,y,t.x,t.y)<rr
end
local function spell(w,o)
    for _,s in ipairs(o.targets)do
        for _,e in ipairs(w.enemies)do
            if e.hp>0 and not e.dead then
                for _,t in ipairs(e.targets)do
                    if hits(s,t.x,t.y,t.r)then w:damage(e,s.d,true);break end
                end
            end
        end
        if B.truth(s.erase) then
            for _,b in ipairs(w.shots) do
                if not b.dead and not b.resist and hits(s,b.x,b.y,b.r or 0) then
                    -- X spell contact awards exactly 100. The same projectile
                    -- can overlap several spell shapes and is counted once.
                    b.dead=true;w.score=w.score+100
                end
            end
        end
    end
    o.targets={}
end
function W:die(force)
    local p=self.p
    if self.options.testing and self.options.testing.safe then return end
    if (self.protected or p.inv>0 or self.feedback and self.feedback.guard) and not force or p.death>0 or p.respawn>0 then return end
    local b=self.boss
    if b and b.last and b.failLast then return end
    if self.options.reference and not force then self.contactTick=self.tick end
    if p.slow and not force then p.contactPoint={tick=self.tick,x=p.sampleX or p.x,y=p.sampleY or p.y}end
    if b and b.last then
        b.failed=true;b.misses=(b.misses or 0)+1
        b.failLast=self.tick+(force and 1 or 0)
        if not force then b.hp=0 end
        p.inv=90
        -- A missed Last Spell ends the attempt without a normal death.
        -- Keep the contact pose separate from the ship and replay state.
        self.spellHit={tick=self.tick,x=p.x,y=p.y,seat=p.seat,angle=(self.tick*13+#self.flares*113)%360}
        self:sound('@miss')
        return
    end
    if b and b.bonus>0 and not b.dying then
        if not b.failed then b.missPending=true end
        b.failed=true;b.misses=(b.misses or 0)+1
    end
    self.drawState.reentryTick=nil
    p.death=max(1,p.grace or 16)
    if self.jp201 then p.inv=120 end
    -- The collision sound and rings start together, including a hit
    -- that will be rescued by a deathbomb.
    self:sound('@miss')
    -- The white double ring lasts 16 frames even at maximum gauge.
    self:burst(p.x,p.y,96,17,7)
end
function W:startBomb(name,arg)
    local e=B.new(self,self.player.path,name,self.p.x,self.p.y,0,0,arg,self.player)
    self.bomb=e
    if e.Initialize then e:Initialize()end
    self:sound('@bomb')
end
local function returnShip(w)
    local p=w.p
    -- The option scripts have already run at the old position.
    w.drawState.reentryTick=w.tick
    w.drawState.optionOrigin={x=p.x,y=p.y}
    -- Re-entry itself is the first of 120 protected ticks.
    p.x,p.y=224,400;p.bombs=w.normBomb;p.inv=max(w.jp201 and 119 or 120,p.inv)
    w.player.m_bPlayerMissed=false
    if w.playerNo==4 and w.options.fixReentry then w.player.beamOriginPending=true end
    if w.boss then w.boss.missPending=nil end
end
local function playerScript(w)
    if w.player.beamOriginPending then
        w.player.beamOriginPending=nil
        w.player.beamRestartTick=w.tick
    end
    w.drawState.optionOrigin=nil
    local p=w.p
    p.hit=0
    w.pulseGrid=false
    B.playerFrame(w.player,(p.death>0 or p.respawn>0)and 'Missed' or 'MainLoop')
    w.pulseGrid=nil
end
function W:canBomb()
    local p=self.p
    return not self.forbidBomb and not self.dialog and not self.bomb and p.bombs>0 and p.respawn==0 and not(self.boss and self.boss.last)
end
function W:playerFrame(preMoved)
    local e,p=self.player,self.p
    if p.contactPoint and self.tick-p.contactPoint.tick>=6 then p.contactPoint=nil end
    -- The successful bomb tick still runs Missed before SpellCard.
    if self.jp201 then
        playerScript(self)
        if not preMoved then self:playerInput(self.keys,1)end
    end
    if self:canBomb() and e:GetKeyState(A.VK_BOMB)==A.KEY_PUSH then
        self.drawState.reentryTick=nil
        p.contactPoint=nil
        -- 2.01 counts the successful X press as the last border tick.
        if self.options.reference and not self.jp201 and p.death>0 then
            e.m_nFlanBorderLifeUsedCount=e.m_nFlanBorderLifeUsedCount+1
        end
        p.bombs=p.bombs-1;p.death=0;p.inv=max(p.inv,40)
        if self.boss and not self.boss.dying then self.boss.failed=true;self.boss.missPending=nil end
        -- Preserve the Shift state captured when X was pressed.
        e.m_bFlanKeySlow=bit.band(self.keys,A.VK_SLOWMOVE)~=0
        e:SpellCard()
    end
    if p.respawn>0 then
        p.respawn=p.respawn-1
        if p.respawn==0 then
            -- The last ship gets the same 60 ticks of falling power
            -- items and fading bullets. Stop just before re-entry.
            if p.lives<=0 then self.ended='lost';p.hit=0;return end
            returnShip(self)
        end
    end
    if p.death>0 then
        p.death=p.death-1
        if p.death==0 then
            self.misses=self.misses+1
            p.respawn=60;p.guard=120
            if not self.jp201 then p.inv=180 end
            -- During a miss the engine keeps sweeping ordinary bullets.
            -- A newly emitted shot must finish two ticks first. The last
            -- sweep runs on the return tick, before new fire becomes live.
            self.missClearUntil=self.tick+60
            for _,s in ipairs(self.shots)do
                if not s.dead and not s.resist then s.missFade=true;s.hit=false end
            end
        end
    end
    -- Let the player's OnBomb() and speed adjustment see the final spell
    -- frame in the same order as the original player script.
    if self.bomb then
        local o=self.bomb;o.targets={};B.frame(o);spell(self,o)
        if o.dead then B.final(o);self.bomb=nil end
    end
    if not self.jp201 then playerScript(self)end
    -- Danmakufu launches C from the previous complete player position.
    if not self.options.legacyOrb then e.orbX,e.orbY=p.x,p.y end
    if p.respawn==60 then p.lives=p.lives-1 end
end
function W:revive()
    if self.continues>=self.continueLimit then return false end
    self.continues=self.continues+1;self.continued=true
    self.ended=nil;self.p.lives=self.initialLives
    returnShip(self)
    self.score=0;self.points=0;self.graze=0;self:clearShots('erase')
    return true
end
-- The 64 probes still own damage and drops. Fill their gaps only behind
-- the wavefront, reaching the nominal radius on the final pulse.
function W:orbStep(x,y,i,life,radius,speed,count,interval)
    if i>=life or math.fmod(i,interval)~=0 then return end
    local edge=i+interval>=life and radius or max(0,i*speed-ceil(i*speed*math.pi/count)-1)
    local waves=self.orbSweeps
    if not waves then waves={};self.orbSweeps=waves end
    waves[#waves+1]={x=x,y=y,r2=edge*edge}
end
local function sweepOrb(waves,o,tick)
    if o.dead or o.resist or o.missFade or o.clearFrames then return end
    for i=1,#waves do
        local c=waves[i]
        if d2(c.x,c.y,o.x,o.y)<=c.r2 then
            o.dead=true;o.removedAt=tick
            return
        end
    end
end
function W:stepCombat()
    self.impactShot=nil
    if self.spellHit and self.tick-self.spellHit.tick>=76 then self.spellHit=nil end
    for _,o in ipairs(self.objects)do
        o.age=o.age+1
        -- FX coroutines stop when their creating script finalizes. Their
        -- objects would otherwise outlive it forever, e.g. Medicine's mist.
        if o.owner.final then o.dead=true end
        if not o.dead then
            self:move(o)
            if o.auto and outside(self,o)then o.dead=true end
            if o.kind==A.OBJ_SPELL then spell(self,o)end
        end
        if o.dead then self.lookup[o.id]=nil end
    end
    B.compact(self.objects)
    local cut=self.options.cutMissLaser and (self.p.respawn>0 or self.p.lives<=0)
    for _,o in ipairs(self.allies)do
        if cut and o.laser and o.owner==self.player and not o.dead then
            self.beamCutUsed=true
            o.dead=true
        end
        if not o.dead and not self.freezeShots then
            moveBullet(self,o)
            if not o.dead and o.delay<=0 then playerBullet(self,o)end
        end
        if o.dead and o.id then self.lookup[o.id]=nil end
    end
    B.compact(self.allies)
    for _,e in ipairs(self.enemies)do
        if self.p.hit>0 and not self.protected and self.p.inv<=0 and e.hp>0 then
            for _,s in ipairs(e.circles)do
                if circle(self.p.sampleX or self.p.x,self.p.sampleY or self.p.y,self.p.hit,s.x,s.y,s.r) and not dialogShield(self)then self:die()end
            end
        end
    end
    local list=self.shots
    local waves=self.orbSweeps
    local sweeping=self.missClearUntil and self.tick>=self.missClearUntil-58
    if self.missClearUntil and self.tick>=self.missClearUntil then self.missClearUntil=nil end
    self.inShots=true
    for _,o in ipairs(list)do
        if sweeping and not o.resist and not o.dead and o.t>=2 then
            o.missFade=true
            fadeShot(o)
        end
        if o.clearFrames then
            local remaining=o.clearFrames-1
            o.clearFrames=remaining
            if remaining<=0 then o.dead=true
            elseif o.beamFade then o.missAlpha=(remaining*25-20)/255
            else o.missAlpha=(remaining*4+15)/255 end
        end
        if not o.dead then
            if self.freezeShots then
                if o.script then B.delay(o)end
            else
                local active=moveBullet(self,o)
                if waves then sweepOrb(waves,o,self.tick)end
                if active~=false and not o.dead and not o.missFade and not o.clearFrames and o.delay<=0 then enemyBullet(self,o)end
            end
        end
        if o.dead then
            if o.script then B.final(o)end
            if o.id then self.lookup[o.id]=nil end
        end
    end
    self.inShots=nil
    self.orbSweeps=nil
    B.compact(list)
    for _,o in ipairs(self.items)do
        o.t=o.t+1
        local dx,dy=self.p.x-o.x,self.p.y-o.y
        local d=sqrt(dx*dx+dy*dy)
        if o.kind==0 then
            -- Native cancel items lock in their value at conversion. Script-level
            -- ITEMEX_SCORE_STAR follows a different path in the original stage.
            -- The conversion frame is frame zero. Fly eight pixels before
            -- performing the strict 24-pixel collection check on every tick.
            if d>0 then
                local step=min(1,8/d)
                o.x=o.x+dx*step;o.y=o.y+dy*step
            end
            if d-8<24 then
                self.score=self.score+o.value;self:sound('@score');o.dead=true
            end
        elseif d<22 then
            if o.kind==A.ITEM_1UP then self.p.lives=self.p.lives+1;self:sound('@extend')
            elseif o.kind==A.ITEM_BOMB then self.p.bombs=self.p.bombs+1
            else self.score=self.score+100;self:sound('@score')end
            o.dead=true
        else
            local speed=-2.5+4.1*max(0,1-(o.t-1)/120)^2
            if speed<0 or self.bomb then o.home=true end
            if o.home and o.t>21 then o.x=o.x+dx*10/d;o.y=o.y+dy*10/d
            else o.y=o.y-speed end
        end
    end
    B.compact(self.items)
    for _,o in ipairs(self.flares)do
        o.t=o.t+1
        local src=o.source
        if src then
            -- The emitter follows the actor. A boss defeat interrupts
            -- even Suika's 6000-tick charge before the next phase.
            o.x,o.y=src.x,src.y
            if src.isBoss and (src.hp<=0 or src.postEnd or src.final)then o.dead=true end
            if src.final then o.source=nil end
        end
        if o.typ==10 then
            -- Slow fades may still be visible on the last specified tick.
            if o.t>o.n or o.t*o.alphaStep>=255 then o.dead=true end
        elseif o.t>=o.n then o.dead=true end
    end
    B.compact(self.flares)
end
end
