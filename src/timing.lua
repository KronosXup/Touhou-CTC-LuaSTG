-- The render loop pumps SDL before FrameFunc. Use the actual interval between
-- those calls. lstg.GetFPS() is smoothed and belongs in the display only.
local L=lstg
local T={}
local clock,previous,rate
local target=math.floor(tonumber(os.getenv('CTC_HZ')) or 480)
target=math.max(60,math.min(480,target))
local function tick()
  return clock:GetElapsed()
end
-- Bound outstanding draws, without a glFinish on every frame. On a driver with
-- no GL sync support the regular SDL swap path continues to work on its own.
local gl,prev
local function loadGL()
  local ffi=require('ffi')
  ffi.cdef[[
    const unsigned char* glGetString(unsigned int);
    void* glFenceSync(unsigned int, unsigned int);
    unsigned int glClientWaitSync(void*, unsigned int, uint64_t);
    void glDeleteSync(void*);
    void glFlush(void);
  ]]
  local lib
  if ffi.os=='Windows' then
    -- Windows only exports OpenGL 1.1 entry points by name. Resolve
    -- fences on Evo's current context, after window initialization.
    ffi.cdef[[void* __stdcall wglGetProcAddress(const char*);]]
    local dll=ffi.load('opengl32')
    local function entry(name,signature)
      local p=dll.wglGetProcAddress(name)
      local addr=tonumber(ffi.cast('intptr_t',p))
      if addr>=-1 and addr<=3 then error('GL sync unavailable')end
      return ffi.cast(signature,p)
    end
    lib={dll=dll,glGetString=dll.glGetString,glFlush=dll.glFlush,
      glFenceSync=entry('glFenceSync','void* (*)(unsigned int,unsigned int)'),
      glClientWaitSync=entry('glClientWaitSync','unsigned int (*)(void*,unsigned int,uint64_t)'),
      glDeleteSync=entry('glDeleteSync','void (*)(void*)')}
  else
    lib=ffi.load('libGL.so.1')
  end
  if lib.glGetString(0x1f02)==nil then return end
  local test=lib.glFenceSync(0x9117,0)
  if test==nil then return end
  local status=lib.glClientWaitSync(test,1,0)
  lib.glDeleteSync(test)
  if status~=0x911d then gl=lib;print('CTC GPU fence ready')end
end
local function release()
  if gl and prev~=nil then
    gl.glDeleteSync(prev);prev=nil
  end
end
local function drain()
  if prev~=nil then
    local status=gl.glClientWaitSync(prev,0,500000)
    release()
    if status==0x911d then gl=nil;return end
  end
end
function T.rendered(playing)
  if not playing or not gl then return end
  drain()
  if gl then
    -- Submit this fence now, so the GPU has all of the interval before
    -- the next input sample. Never wait for the frame we just drew.
    prev=gl.glFenceSync(0x9117,0)
    gl.glFlush()
  end
end
function T.init()
  if os.getenv('CTC_GPU_WAIT')~='0' then pcall(loadGL) end
  clock=L.StopWatch();previous=nil;rate=60;L.SetFPS(60)
end
function T.reset()
  release()
  previous=nil
end
function T.step(playing,reference)
  local now=tick()
  local dt=previous and (now-previous)*60 or 1
  previous=now
  local hz=playing and not reference and target or 60
  if rate~=hz then L.SetFPS(hz);rate=hz end
  if reference or dt<0 or dt>.25*60 then return 1 end
  return math.min(5,dt)
end
return T
