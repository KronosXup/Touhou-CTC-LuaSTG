-- Convert dynamic strings to the same seven-column glyph tables as TTH_*.DAT.
local language=require('language')
local height={[20]=12,[24]=16,[32]=24,[40]=32,[58]=48}
local M={}
function M:AddTexTextHandleList(a)
 local n=#self.m_aCLTTCValue
 for i=1,#a do self.m_aCLTTCValue[n+i]=a[i];self.m_aCLTTCBeUsed[n+i]=true end
 return n
end
function M:DeleteTexTextHandle(id)
 if id<0 or id>=#self.m_aCLTTCValue then return end
 self.m_aCLTTCValue[id+1]={};self.m_aCLTTCBeUsed[id+1]=false
end
function M:__CreateTexTextCache(xs,cut,space,y,h,kerning,head,text)
 if not self.m_bCLFontInitialize then return -1 end
 local size=height[h]or 16
 local a={{},{},{},{},{},{},{}}
 for ch in text:gsub('\\n','\n'):gmatch('[%z\1-\127\194-\244][\128-\191]*')do
   local g=language.glyph(ch,size)
   for i=1,7 do a[i][#a[i]+1]=g[i]end
 end
 if language.ui and language.ui[text] then language.title(a) end
 local first=math.max(1,(self.CL_TT_ROM_AREA or 0)+1)
 for i=first,#self.m_aCLTTCBeUsed do
  if not self.m_aCLTTCBeUsed[i]then self.m_aCLTTCBeUsed[i]=true;self.m_aCLTTCValue[i]=a;return i-1 end
 end
 return self:AddTexTextHandleList({a})
end
return M
