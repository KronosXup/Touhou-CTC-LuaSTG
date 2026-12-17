-- Rendering state belongs to each translated script, including text and 3-D backgrounds.
return function(B,A,W)
function A:SetTexture(file)self.draw.file=file end
function A:SetGraphicRect(l,t,r,b,last)
    if last then
        local ch=self.chars[l]
        if ch then ch.l,ch.t,ch.r,ch.b=t,r,b,last end
        return
    end
    local d=self.draw;d.l,d.t,d.r,d.b=l,t,r,b
end
function A:SetGraphicScale(x,y)self.draw.sx,self.draw.sy=x,y end
function A:SetGraphicAngle(x,y,z)self.draw.rx,self.draw.ry,self.draw.rz=x,y,z end
function A:SetAlpha(a)self.draw.a=a end
function A:SetColor(r,g,b)self.draw.cr,self.draw.cg,self.draw.cb=r,g,b end
function A:SetRenderState(mode)self.draw.mode=mode end
function A:DrawGraphic(x,y)
    local g=self.w.graphics
    if g then g.graphic(self,x,y)end
end
function A:DrawGraphic3D(x,y,z)
    local g=self.w.graphics
    if g then g.plane(self,x,y,z)end
end
function A:DrawGraphicDefault()
    local g=self.w.graphics
    if g then g.bullet(self.w,self)end
end
function A:SetViewFrom(distance,bearing,incline)
    local c=self.w.drawState;c.distance=distance;c.bearing=bearing;c.incline=incline;c.view=nil
end
function A:SetViewTo(x,y,z)
    local c=self.w.drawState;c.x=x;c.y=y;c.z=z;c.view=nil
end
function A:SetFog(l,h,r,g,b)
    local c=self.w.drawState;c.fstart=l;c.fend=h;c.red=r;c.green=g;c.blue=b
end
function A:SetPerspectiveClip(l,h)self.w.drawState.near=l;self.w.drawState.far=h end
function A:UseZBuffer(v)self.w.drawState.z=v end
function A:WriteZBuffer(v)self.w.drawState.zw=v end
function A:ObjEffect_CreateVertex(id,n)
    local o=self.w.lookup[id]
    if o then
        local v={}
        for j=1,n do v[j]={x=0,y=0,u=0,v=0,a=255,r=255,g=255,b=255} end
        o.vertex=v
    end
end
function A:ObjEffect_SetTexture(id,f)local o=self.w.lookup[id];if o then o.texture=f end end
function A:ObjEffect_SetAngle(id,x,y,z)local o=self.w.lookup[id];if o then o.rx=x;o.ry=y;o.rot=z end end
function A:ObjEffect_SetScale(id,x,y)local o=self.w.lookup[id];if o then o.sx=x;o.sy=y end end
function A:ObjEffect_SetRenderState(id,v)local o=self.w.lookup[id];if o then o.mode=v end end
function A:ObjEffect_SetPrimitiveType(id,v)local o=self.w.lookup[id];if o then o.prim=v end end
function A:ObjEffect_SetLayer(id,v)local o=self.w.lookup[id];if o then o.layer=v end end
function A:ObjEffect_SetVertexColor(id,i,a,r,g,b)
    local o=self.w.lookup[id];local v=o and o.vertex[i+1]
    if v then v.a,v.r,v.g,v.b=a,r,g,b end
end
function A:ObjEffect_SetVertexXY(id,i,x,y)
    local o=self.w.lookup[id];local v=o and o.vertex[i+1]
    if v then v.x,v.y=x,y end
end
function A:ObjEffect_SetVertexUV(id,i,u,v)
    local o=self.w.lookup[id];local p=o and o.vertex[i+1]
    if p then p.u,p.v=u,v end
end
function A:CreateRenderTarget(name,w,h)
    local g=self.w.graphics
    return g and g.newTarget and g.newTarget(name,w,h)or false
end
function A:SetRenderTarget(name)
    local c=self.w.drawState
    local g=self.w.graphics
    local old=c.target or ''
    c.target=name
    if g and g.target then g.target(name)end
    return old
end
function A:ClearRenderTarget(name)
    local g=self.w.graphics
    if g and g.clear then g.clear(name)end
end
function A:MotionBlurEx(kind,n,alpha,mode)
    -- The call tick and the last composited frame surround the n ticks.
    self.w.blur={kind=kind,finish=self.w.tick+n+2,alpha=alpha,mode=mode}
end
function A:MotionBlur(kind,n,alpha)self:MotionBlurEx(kind,n,alpha or 156,A.ADD)end
end
