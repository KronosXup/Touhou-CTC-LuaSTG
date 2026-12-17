-- The ending uses a perspective projection for text, with glyphs
-- intentionally overlapping at z=0. Background geometry still uses depth.
package.path='src/?.lua;'..package.path
local W=require('world')
local lang=require('language')
local depth,projected,ascii,other,map=0,false,0,0,0
local function noop()end
local pages={}
for _,f in ipairs(lang.files)do pages[f]=true end
lstg=setmetatable({
    Color=function(a)return a end,
    GetFPS=function()return 60 end,
    SetZBufferEnable=function(v)depth=v end,
    SetPerspective=function()projected=true end,
    SetOrtho=function()projected=false end,
    RenderTexture=function(name)
        if not projected then return end
        if name=='lib/thccl/image/font/font.png'then
            assert(depth==0);ascii=ascii+1
        elseif pages[name]then
            assert(depth==0);other=other+1
        elseif name=='script/thc/image/map/bamboo.png'then
            assert(depth==1);map=map+1
        end
    end,
},{__index=function()return noop end})
local R=require('gfx')
local S=require('screen')
R.init()
local function field()
    local w=W.new{stage=-1,level=1,route=3,player=4,graphics=R,testing={safe=true}}
    for i=1,750 do w:step(0)end
    local old=map
    R.frame();S.world(w);R.finish()
    assert(map>old and depth==0 and not projected)
end
field()
for choice=0,2 do
    local w=W.new{stage=-1,level=1,route=0,player=1,graphics=R,testing={safe=true}}
    local s=w.stage
    function s:Stage1()
        self:LoadGraphicList(self.STAGE_DEFAULT_LOAD_GRAPHIC)
        self.m_nEndingID=choice
        self:EndingInitialize();self:EndingMainTask()
    end
    local credits,lines={},{}
    local oldAscii,oldOther=ascii,other
    for i=1,17500 do
        w:step(0)
        if w.ended then break end
        if i%60==0 then
            R.frame();S.world(w);R.finish()
            for n,a in ipairs(s.m_anStaffRollDstAlpha)do if a>0 then credits[n]=true end end
            for n,a in ipairs(s.m_anEDTalkAlpha)do if a>0 then lines[n]=true end end
            -- The second ending's "Special Thanks" crossfade. The upper
            -- line wraps in Chinese while the next line is fading in.
            if choice==1 and i==10500 then
                local y=s.m_anEDTalkDstY
                assert(s.m_anEDTalkAlpha[12]>0 and s.m_anEDTalkAlpha[13]>0)
                assert(y[13]-y[12]-(lang.zh and 24 or 0)>24)
            end
        end
    end
    assert(w.ended=='clear' and ascii>oldAscii and other>oldOther)
    for n=1,19 do assert(credits[n],n)end
    for n=1,({16,21,24})[choice+1]do assert(lines[n],n)end
end
field()
print('PASS: three endings, staff and dialogue, depth before and after',lang.zh and 'zh' or 'ja')
