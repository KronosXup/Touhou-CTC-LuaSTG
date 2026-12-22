-- The original script positions use screen pixels from the upper left, including the frame.
local L,C=lstg,lstg.Color
local B=require('bridge')
local A=B.api
local data=require('media')
local language=require('language')
language.install(data)
local min,max,floor,abs,rad=math.min,math.max,math.floor,math.abs,math.rad
local sin,cos=math.sin,math.cos
local R={white='lib/thccl/image/other/white.png',system='builtin/system.png',atlas='lib/thccl/image/other/shot_all.png'}
local scale,cw,ch=2,1280,960
local colorCache={}
local white=C(255,255,255,255)
local black=C(255,0,0,0)
local loaded,missing={},{}
local blend={[A.ALPHA]='',[A.ADD]='mul+add',[A.SUBTRACT]='mul+mul'}
-- Only the opaque, scrolling Blood layer uses a subtractive sprite.
-- Creating an FBO in the middle of a batch can discard earlier draws.
local subtractMap={['script/thc/image/spell/blood.png']='ctc-blood-mask'}
-- Bitmap glyphs in the staff roll share one plane. Their transparent
-- margins overlap intentionally when the script applies kerning.
local fontPage={['lib/thccl/image/font/font.png']=true}
for _,key in ipairs(language.files)do fontPage[key]=true end
local persp,depth
local ncolor=0
local function byte(n)return min(255,max(0,floor(n+.5)))end
local function rgba(a,r,g,b)
    a=byte(a or 255)
    if not r or r==255 and g==255 and b==255 then
        if a==255 then return white end
        local value=colorCache[a]
        if not value then value=C(a,255,255,255);colorCache[a]=value end
        return value
    end
    return C(a,byte(r),byte(g),byte(b))
end
R.rgba=rgba
function R.rgb(a,n)return rgba(a,floor(n/65536)%256,floor(n/256)%256,n%256)end
function R.setScale(f,w,h)scale,cw,ch=f,w,h end
function R.pixelArt()
    if loaded.screen then
        local mode=scale==floor(scale) and 'point+clamp' or 'linear+clamp'
        L.SetTextureSamplerState('screen',mode)
    end
end
function R.init()
    L.CreateRenderTarget('screen',640,480,true)
    loaded.screen='screen'
    L.CreateRenderTarget('underlay',640,480,true)
    loaded.underlay='underlay'
    L.SetTextureSamplerState('underlay','point+clamp')
    for source,key in pairs(subtractMap)do
        local w,h=unpack(data[source])
        L.CreateRenderTarget(key,w,h,false)
        L.SetTextureSamplerState(key,'linear+wrap')
    end
    for _,key in ipairs{'trail1','trail2'}do
        L.CreateRenderTarget(key,640,480,false)
        L.SetTextureSamplerState(key,'point+clamp')
        L.SetTexturePreMulAlphaState(key,true)
        loaded[key]=key
    end
    R.pixelArt()
    data['art/labels.png']={64,144}
    data['art/reward.png']={256,48}
    data['art/focus.png']={128,64}
end
local function load(file)
    if not file or file==''then file=R.white end
    local key=loaded[file]
    if key then return key end
    key=language.texture(B.norm(file))
    if not data[key] then
        if not missing[key]then
            print('CTC missing texture: '..file)
            missing[key]=1
        end
        return nil
    end
    if not loaded[key]then
        L.LoadTexture(key,key,false)
        -- Map planes scroll past the image edges. LW.dnh also samples
        -- negative tile indices on the steps and both sides of the stairway.
        -- 2.01 also wraps the 128px kedama sheet. DrawRKedama starts
        -- some 32px sprites at x=128 or x=192 (notably the 3D opener).
        if key:find('script/thc/image/map/',1,true) or key:find('script/thc/image/spell/',1,true)
            or key=='script/thc/image/char/dot/zako_kedama.png' then
            L.SetTextureSamplerState(key,'linear+wrap')
        end
        -- The poison mask already has black RGB in transparent texels.
        -- Linear filtering must not multiply those edges by alpha again.
        if key=='script/thc/image/map/bamboo.png' or key=='script/thc/image/char/dot/shot_poison.png' then
            L.SetTexturePreMulAlphaState(key,true)
        end
        loaded[key]=key
    end
    loaded[file]=key
    return key
end
R.load=load
local function ortho(full)
    if persp or full then
        L.SetZBufferEnable(0)
        L.SetViewport(0,640,0,480)
        L.SetOrtho(0,640,0,480)
        L.SetFog()
        persp=nil
        if not full then L.SetScissorRect(32,416,16,464)end
    end
end
R.ortho=ortho
-- Both the miss fade and additive laser shafts use a binary alpha mask.
-- Prepare both sheets with the same shader, outside the combat draw loop.
local function maskedSheet(file,target)
    local w,h=unpack(data[file])
    local source=load(file)
    L.CreateRenderTarget(target,w,h,false)
    L.PushRenderTarget(target)
    local ok,err=pcall(function()
        L.SetViewport(0,w,0,h)
        L.SetScissorRect(0,w,0,h)
        L.SetOrtho(0,w,0,h)
        L.RenderClear(C(0,0,0,0))
        L.PostEffect('ctc-miss',source,0,'mul+alpha',{{0,0,0,0}},{})
    end)
    L.PopRenderTarget()
    if not ok then error(err)end
    loaded[target]=target
    return target
end
local function prepareSheets()
    L.LoadFX('ctc-miss','src/miss.glsl')
    R.fadingAtlas=maskedSheet(R.atlas,'ctc-miss')
    R.stockAtlas=maskedSheet('builtin/shot.png','ctc-light')
end
function R.frame()
    L.BeginScene()
    if not R.fadingAtlas then
        local ok,err=pcall(prepareSheets)
        if not ok then
            R.fadingAtlas=R.fadingAtlas or R.atlas
            print('CTC: using unmasked fade: '..tostring(err))
        end
    end
    L.PushRenderTarget('screen')
    ortho(true)
    L.SetScissorRect(0,640,0,480)
    L.RenderClear(black)
    L.SetImageScale(1)
    R.painting=true
end
function R.startUnderlay()
    L.PushRenderTarget('underlay')
    ortho(true)
    L.SetScissorRect(0,640,0,480)
    L.RenderClear(black)
end
function R.endUnderlay()
    L.PopRenderTarget()
    ortho(true)
    L.SetScissorRect(0,640,0,480)
end
function R.clip(inside)
    ortho()
    if inside then L.SetScissorRect(32,416,16,464)
    else L.SetScissorRect(0,640,0,480)end
end
local points={{},{},{},{}}
local function vertex(v,x,y,u,w,color)
    v[1],v[2],v[3],v[4],v[5],v[6]=x,480-y,.5,u,w,color
    return v
end
-- 2.01 SUBTRACT multiplies the destination by (1 - source).
-- The scrolling spell layer has an opaque texture, so the complement
-- only needs to be made once. Keep its original repeat addressing.
local inverse={}
local function negative(source)
    if inverse[source] then return inverse[source]end
    local w,h=unpack(data[source])
    local key=assert(subtractMap[source],source)
    L.PushRenderTarget(key)
    L.SetViewport(0,w,0,h);L.SetScissorRect(0,w,0,h);L.SetOrtho(0,w,0,h)
    L.RenderClear(white)
    L.RenderTexture(source,'mul+rev',
        {0,h,.5,0,0,white},{w,h,.5,w,0,white},
        {w,0,.5,w,h,white},{0,0,.5,0,h,white})
    L.PopRenderTarget()
    ortho(true)
    R.clip(true)
    inverse[source]=key
    return key
end
local function pic(file,x,y,l,t,w,h,a,rot,sx,sy,col,mode,rx,ry)
    if a and a<=0 or sx==0 or sy==0 or w==0 or h==0 then return end
    local texture=loaded[file]or load(file)
    if not texture then return end
    ortho()
    if mode==A.SUBTRACT then texture=negative(texture)end
    local color=col or rgba(a)
    local ax,ay,bx,by=w*.5*(sx or 1),0,0,h*.5*(sy or sx or 1)
    if rot and rot~=0 then
        local k=rad(rot)
        local cosK,sinK=cos(k),sin(k)
        ax,ay,bx,by=ax*cosK,ax*sinK,-by*sinK,by*cosK
    elseif (not rx or rx==0 and (not ry or ry==0)) and
        texture~='player/thc_marisa/image/player_marisa.png' and texture~='player/thc_marisa/image/gauge.png' and
        texture~='art/focus.png'then
        x=floor(x-ax+.5)+ax;y=floor(y-by+.5)+by
    end
    if rx and rx~=0 then local factor=cos(rad(rx));ay=ay*factor;by=by*factor end
    if ry and ry~=0 then local factor=cos(rad(ry));ax=ax*factor;bx=bx*factor end
    L.RenderTexture(texture,blend[mode] or '',
       vertex(points[1],x-ax-bx,y-ay-by,l,t,color),
       vertex(points[2],x+ax-bx,y+ay-by,l+w,t,color),
       vertex(points[3],x+ax+bx,y+ay+by,l+w,t+h,color),
       vertex(points[4],x-ax+bx,y-ay+by,l,t+h,color))
end
R.pic=pic
-- Use alternate surfaces so an input-only sample never feeds back
-- into the next redraw of the same simulated frame.
local active,tick,front,prior,decay
function R.beginTrail(w)
    local fx=w.blur
    if active~=fx then
        active,tick,front,prior=fx,nil,nil,nil
    end
    if tick~=w.tick then
        decay=255*(fx.alpha/255)^(w.tick-(tick or w.tick-1))
        tick,front,prior=w.tick,front=='trail1' and 'trail2' or 'trail1',front
    elseif fx.kind==A.SHOT then
        return false
    end
    L.PushRenderTarget(front)
    ortho(true)
    L.SetScissorRect(0,640,0,480)
    L.RenderClear(black)
    R.clip(true)
    return true
end
function R.endTrail(w,paint)
    if paint then
        if prior then
            -- The previous exposure is applied after the new sprites.
            pic(prior,320,240,0,0,640,480,decay,0,1,1,nil,w.blur.mode)
        end
        L.PopRenderTarget()
        ortho(true)
        R.clip(true)
    end
    pic(front,320,240,0,0,640,480,255,0,1,1,nil,A.ADD)
end
function R.fill(x,y,w,h,a,col)
    pic(R.white,x+w*.5,y+h*.5,0,0,1,1,a,0,w,h,R.rgb(a,col or 0))
end
local function present()
    L.SetViewport(0,cw,0,ch)
    L.SetScissorRect(0,cw,0,ch)
    L.SetOrtho(0,cw,0,ch)
    L.SetFog()
    L.RenderClear(black)
    local w,h=640*scale,480*scale
    local x,y=floor((cw-w)*.5),floor((ch-h)*.5)
    L.RenderTexture('screen','',
        {x,y+h,.5,0,0,white},{x+w,y+h,.5,640,0,white},
        {x+w,y,.5,640,480,white},{x,y,.5,0,480,white})
    L.EndScene()
end
function R.finish()
    R.painting=false
    L.PopRenderTarget()
    present()
end
-- Re-submit the completed 640x480 surface to the current back buffer.
-- This still performs a real swap and leaves input sampling unchanged.
function R.presentAgain()
    L.BeginScene()
    present()
end
function R.graphic(e,x,y)
    if not R.painting then return end
    local d=e.draw
    if not d.file or not d.l then return end
    local alpha=e.missAlpha and (d.a or 255)*e.missAlpha or d.a
    pic(d.file,x,y,d.l,d.t,d.r-d.l,d.b-d.t,alpha,d.rz,d.sx,d.sy,rgba(alpha,d.cr,d.cg,d.cb),d.mode,d.rx,d.ry)
end
-- Camera basis matches the polar view in stage scripts. Vertices stay in view space so
-- clipping, perspective interpolation, depth testing and fog are handled by the GPU.
local function camera(c)
    local yaw,inc=rad(c.bearing or 90),rad(c.incline or 45)
    local a,b,x,y=cos(yaw),sin(yaw),cos(inc),sin(inc)
    c.rightX,c.rightZ=b,-a
    c.upX,c.upY,c.upZ=-a*y,x,-b*y
    c.frontX,c.frontY,c.frontZ=-a*x,-y,-b*x
    c.view=true
end
local function point3D(c,x,y,z,u,v,col,p)
    x=x-(c.x or 0);y=y-(c.y or 0);z=z-(c.z or 0)
    local dist=(c.distance or 500)+c.frontX*x+c.frontY*y+c.frontZ*z
    local bias=dist*.5/540.78384
    p[1],p[2],p[3]=c.rightX*x+c.rightZ*z+bias,c.upX*x+c.upY*y+c.upZ*z-bias,dist
    p[4],p[5],p[6]=u,v,col
    return p
end
local function transform(x,y,cz,sz,cy,sy,cx,sx)
    x,y=x*cz-y*sz,x*sz+y*cz
    return x*cy,y*cx+x*sy*sx,y*sx-x*sy*cx
end
function R.plane(e,x,y,z)
    if not R.painting then return end
    local d,c=e.draw,e.w.drawState
    local tex=loaded[d.file] or load(d.file)
    if not tex then return end
    if not c.view then camera(c)end
    if not persp then
        L.SetViewport(32,416,16,464)
        L.SetPerspective(0,0,0,0,0,1,0,1,0,math.pi*.25,384/448,c.near or 10,c.far or 1500)
        if c.fstart and c.fend>c.fstart then L.SetFog(c.fstart,c.fend,rgba(255,c.red,c.green,c.blue))end
        depth=nil
        persp=true
    end
    local ztest=c.z and not fontPage[tex] or false
    if depth~=ztest then
        L.SetZBufferEnable(ztest and 1 or 0)
        if depth==nil and ztest then L.ClearZBuffer(1)end
        depth=ztest
    end
    local g,h,k=rad(d.rx or 0),rad(d.ry or 0),rad(d.rz or 0)
    local cz,sz,cy,sy,cx,sx=cos(k),sin(k),cos(h),sin(h),cos(g),sin(g)
    local u,v=(d.r-d.l)*(d.sx or 1)*.5,(d.b-d.t)*(d.sy or 1)*.5
    local ux,uy,uz=transform(u,0,cz,sz,cy,sy,cx,sx)
    local vx,vy,vz=transform(0,v,cz,sz,cy,sy,cx,sx)
    local col=rgba(d.a,d.cr,d.cg,d.cb)
    local mode=blend[d.mode]or''
    if tex=='script/thc/image/map/bamboo.png'then mode='add+alpha';col=rgba(d.a,0,0,0)end
    L.RenderTexture(tex,mode,
        point3D(c,x-ux-vx,y-uy-vy,z-uz-vz,d.l,d.t,col,points[1]),
        point3D(c,x+ux-vx,y+uy-vy,z+uz-vz,d.r,d.t,col,points[2]),
        point3D(c,x+ux+vx,y+uy+vy,z+uz+vz,d.r,d.b,col,points[3]),
        point3D(c,x-ux+vx,y-uy+vy,z-uz+vz,d.l,d.b,col,points[4]))
end
local verts={}
function R.effect(o,x,y)
    x,y=x or o.x,y or o.y
    local list=o.vertex
    if #list<3 or o.alpha<=0 or o.sx==0 or o.sy==0 then return end
    local file=o.texture or R.white
    local tex=loaded[file]or load(file)
    if not tex then return end
    ortho()
    local mode=blend[o.mode]or''
    local alpha=o.alpha*(o.owner.missAlpha or 1)/255
    local angle=rad(o.rot)
    local ax,ay=o.sx*cos(angle),o.sx*sin(angle)
    local bx,by=-o.sy*sin(angle),o.sy*cos(angle)
    if o.rx and o.rx~=0 then local c=cos(rad(o.rx));ay=ay*c;by=by*c end
    if o.ry and o.ry~=0 then local c=cos(rad(o.ry));ax=ax*c;bx=bx*c end
    for i,v in ipairs(list)do
        local p=verts[i]or{}
        local r,g,b=v.r,v.g,v.b
        -- The ending darkens the playfield and the frame with separate
        -- white masks. Here the source color is entirely in the vertices.
        if o.mode==A.SUBTRACT then r,g,b=255-r,255-g,255-b end
        verts[i]=vertex(p,x+v.x*ax+v.y*bx,y+v.x*ay+v.y*by,v.u,v.v,rgba(v.a*alpha,r,g,b))
    end
    if o.prim==A.PRIMITIVE_TRIANGLESTRIP then
        if #list==4 then
            L.RenderTexture(tex,mode,verts[1],verts[3],verts[4],verts[2])
        else
            for i=1,#list-2,2 do
                L.RenderTexture(tex,mode,verts[i],verts[i+2],verts[i+3]or verts[i+2],verts[i+1])
            end
        end
    elseif o.prim==A.PRIMITIVE_TRIANGLEFAN then
        for i=2,#list-1 do L.RenderTexture(tex,mode,verts[1],verts[i],verts[i+1],verts[i+1])end
    else
        for i=1,#list-2,3 do L.RenderTexture(tex,mode,verts[i],verts[i+1],verts[i+2],verts[i+2])end
    end
end
function R.spellClock(b)
    if not b or b.bonus<=0 or not b.duration or b.duration<=0 then return end
    local age=b.age-(b.bonusAt or b.age)
    if age<1 then return end
    local radius=300*max(0,b.limit/b.duration)
    if b.exitBurst then radius=radius+24*b.exitBurst.t end
    local inner,outer=radius-12-768*.982^age,radius+12
    if outer<=inner then return end
    local vmax=64
    if inner<0 then vmax=vmax*outer/(outer-inner);inner=0 end
    local tex='builtin/magiccircle.png'
    if not loaded[tex]then load(tex)end
    local tint=R.rgb(min(255,age*2.55),b.last and 0xffabab or 0xbabaff)
    local theta=rad(age+8)
    local cx,cy=b.x,b.y
    local step=math.pi/128
    local ca,sa=cos(theta),sin(theta)
    for i=0,255 do
        theta=theta+step
        local cb,sb=cos(theta),sin(theta)
        local u=i%64*16
        local ax,ay=cx+sa*outer,cy-ca*outer
        local bx,by=cx+sb*outer,cy-cb*outer
        local ix,iy=cx+sa*inner,cy-ca*inner
        if max(ax,bx,ix)>25 and min(ax,bx,ix)<423 and max(ay,by,iy)>9 and min(ay,by,iy)<471 then
            L.RenderTexture(tex,'mul+add',
                vertex(points[1],ax,ay,u,0,tint),
                vertex(points[2],bx,by,u+16,0,tint),
                vertex(points[3],cx+sb*inner,cy-cb*inner,u+16,vmax,tint),
                vertex(points[4],ix,iy,u,vmax,tint))
        end
        ca,sa=cb,sb
    end
end
return R
