-- Pixel probes in 2.01 show 27 rendered frames for MotionBlur(SHOT,25,200).
-- The GL driver is replaced with a record of the actual draw commands here.
package.path='src/?.lua;'..package.path
local W=require('world')
local A=require('bridge').api
local draws,stack={},{}
local function noop()end
lstg=setmetatable({
    Color=function(a,r,g,b)return {a,r,g,b}end,
    PushRenderTarget=function(k)stack[#stack+1]=k end,
    PopRenderTarget=function()assert(table.remove(stack))end,
    RenderTexture=function(name,blend,v)
        draws[#draws+1]={src=name,mode=blend,color=v[6],dest=stack[#stack]}
    end,
},{__index=function()return noop end})
local R=require('gfx')
R.init()
lstg.CreateRenderTarget=function()error('late target allocation')end
local w=W.new{stage=-1,player=1,testing={safe=true}}
w.stage.Stage1A=noop
w.stage:MotionBlur(A.SHOT,25,200)
local previous
for frame=0,26 do
    assert(w.blur and w.blur.mode==A.ADD and w.blur.alpha==200)
    for repaint=1,3 do
        draws={}
        local paint=R.beginTrail(w)
        assert(paint==(repaint==1))
        R.endTrail(w,paint)
        local last=draws[#draws]
        assert(#stack==0 and last.dest==nil and last.mode=='mul+add')
        if repaint>1 or frame==0 then
            assert(#draws==1)
            if repaint>1 then assert(last.src==previous)end
        else
            local tail=draws[1]
            assert(#draws==2 and tail.src==previous and tail.dest==last.src)
            assert(tail.mode=='mul+add' and tail.color[1]==200 and last.src~=previous)
        end
        previous=last.src
    end
    w:step(0)
end
assert(not w.blur)
-- A new trail starts with a clean surface. Redrawing the character is
-- allowed, but both passes must use the same previous completed exposure.
w.stage:MotionBlurEx(A.ALL,12,128,A.ALPHA)
local src
for i=1,2 do
    for j=1,2 do
        draws={}
        assert(R.beginTrail(w))
        R.endTrail(w,true)
        assert(#draws==i and #stack==0)
        if i==1 then src=draws[1].src
        else
            assert(draws[1].src==src and draws[1].mode==''and draws[1].color[1]==128)
        end
    end
    w:step(0)
end
-- The scroll texture is inverted exactly once. The ending uses colored
-- vertices on a white mask to produce the same inverse multiply.
draws={}
for i=1,2 do R.pic('script/thc/image/spell/blood.png',224,240,0,-i,512,512,255,0,1,1,nil,A.SUBTRACT)end
assert(#draws==3 and draws[1].mode=='mul+rev')
assert(draws[1].dest==draws[2].src and draws[2].src==draws[3].src and draws[2].mode=='mul+mul')
local v={u=0,v=0,x=0,y=0,r=127,g=64,b=32,a=255}
R.effect({vertex={v,v,v,v},mode=A.SUBTRACT,prim=A.PRIMITIVE_TRIANGLESTRIP,alpha=255,
    rot=0,x=0,y=0,sx=1,sy=1,owner={}})
local d=draws[#draws]
assert(d.mode=='mul+mul' and table.concat(d.color,',')=='255,128,191,223')
print('PASS: 27 trail frames, repeated paints, alpha mode, inverse multiply and fade masks')
