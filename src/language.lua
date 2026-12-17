-- Text, font pages and stage headings are selected independently of
-- the compiled event scripts and player data. CTC_LANG=ja restores 2.01.
local code=(os.getenv('CTC_LANG') or ''):lower()
local hasPack=io.open('src/zh/media.lua','rb')
if hasPack then hasPack:close()end
local zh=hasPack~=nil and code~='ja' and code~='jp'
local L={zh=zh}
local lines=zh and require('zh.lines') or {}
local font=require('fontdb')
local copies=zh and require('zh.font') or font
local media=zh and require('zh.media') or {}
-- Match smaller, pre-rasterized cells by the original cell reference.
if copies._forms then
    L.ships=require('zh.ships')
    local spacing=require('zh.spacing')
    if spacing.dialogue then L.spacing=spacing end
    L.forms={}
    for _,name in ipairs{'dialogue','caption'}do
        local chars=assert(copies._forms[name])
        local sizes={}
        for ch,base in pairs(copies)do
            if ch~='_forms'then sizes[base]=assert(chars[ch],name..': '..ch)end
        end
        L.forms[name]=sizes
    end
    L.inline={}
    for ch,pair in pairs(require('zh.inline'))do
        L.inline[ch]=pair[1]
        L.forms.dialogue[pair[1]]=pair[2]
    end
end
local files={}
for i=1,(zh and 9 or 3)do
    files[i]=zh and 'art/zh/gbk16_'..i..'.png' or 'lib/thccl/image/font/sjis16_'..i..'.png'
end
L.files=files
function L.install(data)
    for k,v in pairs(media)do data[k]=v end
end
function L.texture(k)
    if not zh then return k end
    local stage=k:match('^script/thc/image/stage/([%w_]+)%.png$')
    if stage then
        local f='art/zh/stage_'..stage..'.png'
        if media[f]then return f end
    end
    return k
end
function L.table(k)
    return require((zh and k:sub(1,4)=='tth_' and 'zh.' or 'compiled.')..k)
end
function L.glyph(c,pt)
    local row=font[pt]or font[16]
    return row[c]or copies[c]or row['?']
end
function L.text(e,s)
    local t=lines[e.path]
    if not t or not s then return s end
    if t[s]then return t[s]end
    local control,line=s:match('^(\\c%[%w+%])(.*)$')
    if control and t[line]then return control..t[line]end
    return s
end
-- The upper speaker's lines may grow upward, the lower speaker's
-- downward. Keep the gap for the crossfade when a translation wraps.
-- ED.dnh uses a line spacing of -1 in addition to the font's -6.
local function lineOffset(row)
    local n=0
    for i,code in ipairs(row[2])do
        if code==-2 then n=n+row[5][i]-7 end
    end
    return n
end
local function endingText(e)
    local display=e.EndingTalk
    function e:EndingTalk(id,x,y,...)
        if y<self:GetCenterY()+128 then
            local start=({self.CL_TTH_TALK_ED_1,self.CL_TTH_TALK_ED_2,self.CL_TTH_TALK_ED_3})[self.m_nEndingID+1]
            local key=self.CL_TTHBASE_TALK+start+id+1
            local original=require('compiled.tth_ed').TEX_TEXT_CACHE[key]
            local extra=lineOffset(self.m_aCLTTCValue[key])-lineOffset(original)
            y=y-math.max(0,extra)
        end
        return display(self,id,x,y,...)
    end
end
-- The player, title and stage lists have already copied the three
-- Japanese page names before apply() switches the active font. Give
-- those existing preload slots the Chinese pages used in each phase.
-- No new steps in the loading screen and no glyph remapping.
local function fontSlots(list,old,a,b,c)
    if not list then return end
    for i,key in ipairs(list)do
        if key==old[1] then list[i]=files[a]
        elseif key==old[2] then list[i]=files[b]
        elseif key==old[3] then list[i]=files[c]end
    end
end
function L.apply(e)
    if not zh then return end
    local old=e.IMAGE_CL_FONT_SJIS16
    if old then
        if jit and jit.os then
            fontSlots(e.PLAYER_LOADLIST_GRAPHIC,old,5,1,2)
            fontSlots(e.MENU_RESOURCE_LOAD_GRAPHIC,old,4,6,7)
            fontSlots(e.STAGE_DEFAULT_LOAD_GRAPHIC,old,3,8,9)
        end
        e.IMAGE_CL_FONT_SJIS16=files
    end
    if e.kind=='script_stage_main' and e.EndingTalk then endingText(e)end
    if e.kind=='script_player_main' then
        e.PLAYER_SPELL_NAME_FASTMOVE=L.text(e,e.PLAYER_SPELL_NAME_FASTMOVE)
        e.PLAYER_SPELL_NAME_SLOWMOVE=L.text(e,e.PLAYER_SPELL_NAME_SLOWMOVE)
    end
end
return L
