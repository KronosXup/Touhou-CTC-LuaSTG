-- Window sizes in TH18/TH19 order. All gameplay coordinates stay in 640x480.
local L=lstg
local D={}
local factors={1,1.5,2,3,4}
local function desktop()
  if L.Window and L.Window.getFullScreenSize then
    local ok,w,h=pcall(L.Window.getFullScreenSize,0)
    if ok and w>=640 and h>=480 then return w,h end
  end
  return 1280,960
end
function D.fit(w,h)
  for i=#factors,1,-1 do
    if w>=640*factors[i] and h>=480*factors[i] then return i-1 end
  end
  return 0
end
function D.viewport(mode,w,h)
  if mode<8 then
    local s=factors[mode%5+1]
    return 640*s,480*s,s
  end
  if mode==9 then return w,h,factors[D.fit(w,h)+1] end
  return w,h,math.min(w/640,h/480)
end
function D.load(path)
  local fd=io.open(path,'r')
  local mode=fd and tonumber(fd:read(12)) or nil
  if fd then fd:close() end
  local w,h=desktop()
  if not mode or mode~=math.floor(mode) or mode<0 or mode>9 then mode=2 end
  if mode<5 and mode>D.fit(w,h) then mode=D.fit(w,h) end
  return mode
end
function D.save(path,mode)
  local fd=io.open(path..'.tmp','w')
  if not fd then return false end
  local written=fd:write(tostring(mode),'\n')
  if not fd:close() or not written then return false end
  return require('savefile').commit(path)
end
function D.nextWindow(mode)
  if mode>=5 then return math.min(2,D.fit(desktop())) end
  return (mode+1)%(D.fit(desktop())+1)
end
function D.apply(mode,renderer)
  local width,height=desktop()
  local w,h,s=D.viewport(mode,width,height)
  local apply=mode<5 and L.VideoModeWindowed or (mode<8 and L.VideoModeFSExclusive or L.VideoModeFSBorderless)
  local ok,result=pcall(apply,w,h,false,0)
  if not ok or not result then
    mode=math.min(2,D.fit(width,height))
    w,h,s=D.viewport(mode,width,height)
    L.ChangeVideoMode(w,h,true,false)
  end
  renderer.setScale(s,w,h)
  renderer.pixelArt()
  return mode
end
return D
