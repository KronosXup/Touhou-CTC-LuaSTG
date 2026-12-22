-- Spell Practice: the game's own title screen texture, shot portrait,
-- spell-name and comment caches. Coordinates are in the original 640x480.
local R,T=require('gfx'),require('text')
local lang=require('language')
local P=require('spellmenu')
local SCC=require('scc')
local menu=lang.table('tth_menu').TEX_TEXT_CACHE
local min,max,floor=math.min,math.max,math.floor
local pale,gold,light,muted=0xffefda,0xfff6a0,0xfffbf4,0xe5cedc
local bg='script/thc/image/system/logobg.png'
local portrait='player/thc_marisa/image/select.png'
local ornament='lib/thccl/image/other/spell_line.png'
local names={'Easy','Normal','Hard','Lunatic'}
local captions={'Stage Select','Spell Select','Level Select'}
local kinds={'星符','光符','魔符','恋符'}
local shot=lang.zh and {'诱导型','广范围攻击型','集中火力型','贯通型'}
    or {'ホーミングタイプ','広範囲攻撃タイプ','狭指向強力タイプ','貫通タイプ'}
if lang.ships then
    for i,ship in ipairs(lang.ships)do kinds[i],shot[i]=ship[1],ship[2] end
end
local function center(text,x,y,size,gap,a,c,k)
    k=k or 1
    T.print(text,x-(T.width(text,size,gap)-lang.glyph(text:match('^[%z\1-\127\194-\244][\128-\191]*'),size)[4])*k*.5,
        y,size,gap,a,c,k)
end
-- Measure actual cached glyph advances, including the Japanese/Latin gap.
local widths={}
local function extent(id,gap)
    local row=menu[id+1]
    if not row or not row[1]or #row[1]==0 then return 0,0 end
    local key=100*id+gap
    if not widths[key]then
        local span,left,lines=0,0,1
        for i=1,#row[1]do
            local u,w=row[2][i],row[4][i]
            if u==-2 then left=0;lines=lines+1
            else
                if i>1 and row[1][i]==-1 and row[1][i-1]~=-1 then left=left+4 end
                span=max(span,left+w*.5)
                left=left+max(0,w*(u==-1 and 1 or .5)+(row[4][i+1]or 0)*.5-row[6][i]+gap)
            end
        end
        widths[key]={span+row[4][1]*.5,lines}
    end
    return unpack(widths[key])
end
local function label(id,x,y,width,alpha,color,scale,gap)
    gap=gap or -2
    local w=extent(id,gap)
    if w<=0 then return end
    local k=min(scale or 1,width/w)
    T.label(id,x+menu[id+1][4][1]*k*.5,y,gap,alpha,color,k)
end
local function pointed(x,y,a,clock)
    R.pic('builtin/shot.png',x,y,376,133,32,30,a,clock*1.8,.53,.53)
end
local function stageName(st)
    if st.label=='SCC' then return 'Another LW' end
    return st.label=='LW' and 'Last Word' or 'Stage '..st.label
end
local function range(count,current,rows)
    local start=max(1,min(current-floor(rows/2),count-rows+1))
    return start,min(count,start+rows-1)
end
local function line(x,y,w,a)
    R.pic(ornament,x+w*.5,y,84,27,424,7,a,0,w/424,.25,R.rgb(a,0xfffaff),1)
end
-- The select portrait is cut off at the left and bottom edges in its
-- original sheet. Feather those two edges into the 2.01 title backdrop.
local function drawPortrait(x,a)
    local texture=R.load(portrait)
    local function v(u,y,alpha)
        return {x+u*.875,481-y*.875,.5,u,y,R.rgba(a*alpha)}
    end
    local ys={0,320,392,464,512}
    local fade={1,1,.66,.12,0}
    for i=1,#ys-1 do
        local y,z=ys[i],ys[i+1]
        local c,d=fade[i],fade[i+1]
        local tl,tr,br,bl=v(40,y,c),v(384,y,c),v(384,z,d),v(40,z,d)
        lstg.RenderTexture(texture,'',v(0,y,0),tl,bl,v(0,z,0))
        lstg.RenderTexture(texture,'',tl,tr,br,bl)
    end
end
local function player(p,clock,k)
    local shift=max(0,1-(p.shipAge or 30)/9)
    local x=541+20*(1-k)
    drawPortrait(x-131+shift*6,255*k)
    center('Marisa Kirisame',x-8,376,24,-2,255*k,light,.92)
    local a=k*(200+55*math.cos(.08*clock))
    center('<',x-66,405,24,-1,a,gold)
    center('>',x+66,405,24,-1,a,gold)
    T.print(string.char(64+p.ship),x-30,404,32,-2,255*k,gold)
    T.print(kinds[p.ship],x-3,404,16,-1,255*k,gold,1.16)
    center(shot[p.ship],x,433,16,-1,244*k,light)
end
local function drawStages(u,p,s,k)
    local first,last=range(#p.stages,p.stage,9)
    T.print('STAGE',30,85,16,-1,255*k,pale)
    T.print('BOSS',146,85,16,-1,255*k,pale)
    center('Get/Open/All',365,85,16,-1,255*k,pale)
    line(20,97,411,188*k)
    for i=first,last do
        local st=p.stages[i]
        local y=120+(i-first)*35
        local focus=i==p.stage
        local c=focus and gold or st.open==0 and muted or light
        local a=(focus and 255 or st.open==0 and 120 or 207)*k
        if focus then
            R.fill(18,y-15,412,30,112*k,0x5f1231)
            pointed(26,y,255*k,u.clock)
        end
        T.print(stageName(st),focus and 47 or 41,y,24,-2,a,c,st.label=='LW' and .91 or 1)
        if st.label=='LW'then
            T.print('All',161,y,24,-2,a,c)
        elseif st.open==0 then
            T.print('???',147,y,16,-1,a,c)
        else
            label(s.CL_TTHBASE_BOSS_NAME_JAPANESE+st.boss,140,y,155,a,c)
        end
        center(tostring(st.got),319,y,24,-2,a,st.got>0 and gold or c,.91)
        center('/',342,y,16,-1,a,muted)
        center(tostring(st.open),364,y,24,-2,a,c,.91)
        center('/',386,y,16,-1,a,muted)
        center(tostring(st.total),409,y,24,-2,a,c,.91)
    end
    line(20,423,411,170*k)
    if SCC.cards then
        T.print('C   Another LW',34,445,16,-1,255*k,gold)
        T.print('SCC R'..SCC.version,331,445,16,-1,220*k,pale)
    end
    center(('%02d/%02d'):format(p.stage,#p.stages),221,445,16,-1,220*k,pale)
end
local function details(p,s,st,g,j,y,k,clock)
    local row=g.slots[j]
    local enabled=row and row.open
    local active=enabled and j==p.rank
    local focus=active and p.depth==3
    local color=active and gold or light
    local a=k*(active and 255 or enabled and 210 or 127)
    if focus then
        R.fill(158,y-14,272,62,123*k,0x58132b)
        pointed(167,y,255*k,clock)
    end
    T.print(names[j],focus and 187 or 177,y,24,-2,a,color)
    if not row then
        T.print('-----',183,y+22,16,-1,a,muted)
        return
    end
    T.print(('No.%03d'):format(row.id+1),372,y,16,-1,a,color)
    if not enabled then
        T.print('?????',183,y+22,16,-1,a,muted)
        return
    end
    label(s.CL_TTHBASE_SPELL_NAME+row.id,172,y+19,263,a,color)
    local score=('%010d'):format(row.score)
    T.print('Hi '..score,177,y+38,16,-1,a,active and light or muted,.91)
    local rec=('%d/%d'):format(row.got,row.tried)
    local fit=min(.92,118/T.width(rec,16,-1))
    T.print(rec,426-T.width(rec,16,-1)*fit,y+38,16,-1,a,row.got>0 and gold or (active and light or muted),fit)
end
local function singleList(u,p,s,st,k)
    local first,last=range(#st.groups,p.card,6)
    for i=first,last do
        local group=st.groups[i]
        local row=group.slots[1]
        local focus=i==p.card
        local y=112+44*(i-first)
        local a=k*(focus and 255 or row.open and 211 or 107)
        local c=focus and gold or light
        if focus then
            R.fill(17,y-12,414,40,125*k,0x58132b)
            pointed(25,y,255*k,u.clock)
        end
        local extra=row.scc
        T.print(('No.%03d'):format(extra and extra.number or row.id+1),focus and 46 or 36,y,16,-1,a,c)
        if row.open then
            if extra then
                local scale=min(1,312/extra.width)
                T.ttc(extra.bitmap,110+extra.bitmap[4][1]*scale*.5,y,-2,a,c,scale)
                local first=s.CL_TTHBASE_BOSS_NAME_JAPANESE+extra.actors[1]
                if extra.actors[2] then
                    local second=s.CL_TTHBASE_BOSS_NAME_JAPANESE+extra.actors[2]
                    local left,right=extent(first,-2),extent(second,-2)
                    local scale=min(.92,141/(left+right))
                    local x=41+left*scale
                    label(first,41,y+17,157,a,muted,scale)
                    T.print('+',x+8,y+17,16,-1,a,muted,.86)
                    label(second,x+16,y+17,157,a,muted,scale)
                else
                    label(first,41,y+17,157,a,muted,.92)
                end
            else
                label(s.CL_TTHBASE_SPELL_NAME+row.id,110,y,312,a,c)
                label(s.CL_TTHBASE_BOSS_NAME_JAPANESE+group.actor,41,y+17,157,a,muted,.92)
            end
            T.print(('Hi %010d'):format(row.score),215,y+17,16,-1,a,muted,.93)
            local rec=('%d/%d'):format(row.got,row.tried)
            local fit=min(.91,88/T.width(rec,16,-1))
            T.print(rec,424-T.width(rec,16,-1)*fit,y+17,16,-1,a,row.got>0 and gold or muted,fit)
        else T.print('?????',121,y,16,-1,a,muted)end
    end
end
local function drawCards(u,p,s,k)
    local st=P.current(p)
    local group=st.groups[p.card]
    local first,last=range(#st.groups,p.card,7)
    T.print(stageName(st),30,83,24,-2,250*k,gold)
    if not st.single then T.print('Level',179,83,24,-2,250*k,pale)end
    center(('%02d/%02d'):format(p.card,#st.groups),383,84,16,-1,228*k,pale)
    line(20,97,412,192*k)
    if st.single then
        singleList(u,p,s,st,k)
    else
        for i=first,last do
            local y=115+(i-first)*38
            local g=st.groups[i]
            local selected=i==p.card
            local a=(selected and 255 or g.open==0 and 117 or 196)*k
            local c=selected and gold or light
            if selected then
                R.fill(16,y-12,137,35,(p.depth==2 and 135 or 78)*k,0x591432)
                if p.depth==2 then pointed(24,y,255*k,u.clock)end
            end
            T.print(('Spell Card %d'):format(i),selected and 42 or 33,y,16,-1,a,c)
            if g.open>0 then label(s.CL_TTHBASE_BOSS_NAME_JAPANESE+g.actor,29,y+15,118,a,c,.83)
            else T.print('???',33,y+15,16,-1,a,muted)end
        end
        for j=1,4 do
            details(p,s,st,group,j,114+(j-1)*67,k,u.clock)
        end
    end
    local row=P.row(p)
    line(20,369,412,185*k)
    if row and row.scc then
        local y=389
        for text in row.scc.description:gmatch('[^\n]+') do
            local scale=min(1,395/T.width(text,16,-1))
            T.print(text,32,y,16,-1,255*k,pale,scale)
            y=y+22
        end
    elseif row and row.open and (s.m_anMenuSpellRelease[row.id+1]or 0)>=s.CL_SPELL_HISTORY_RELEASE_LEVEL_COMMENT then
        local id=s.CL_TTHBASE_SPELL_DESCRIPTION+row.id
        local _,lines=extent(id,-1)
        label(id,23,389,411,255*k,pale,min(1,82/(max(1,lines)*22)),-1)
    elseif not row or not row.open then
        local progress=row and s.m_anMenuSpellLWReleaseProgress[row.id-s.CL_TTH_SPELL_LASTWORD+1]
        T.print(progress and ('???   '..progress..'%') or '???',30,398,24,-1,230*k,muted)
    end
end
return function(u)
    local p,s=u.spells,u.world.stage
    local k=min(1,.38+p.age/15)
    R.pic(bg,320,240,0,0,640,480,255,0,1,1,R.rgb(255,0x835e72))
    player(p,u.clock,k)
    T.print('Spell Practice',41,38,48,-3,255*k,gold)
    center(captions[p.depth],358,46,24,-2,255*k,pale)
    local opacity=k*min(1,.64+p.slide/10)
    if p.depth==1 then drawStages(u,p,s,opacity)
    else drawCards(u,p,s,opacity)end
end
