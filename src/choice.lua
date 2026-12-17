-- The four 2.01 shot types share Marisa's selection portrait and menu type.
local R,T=require('gfx'),require('text')
local min,max,cos=math.min,math.max,math.cos
local lang=require('language')
local zh=lang.zh
local modes=lang.ships or zh and {
    {'星符','诱导型','超新星','陨石'},
    {'光符','广范围攻击型','地球光','卫星射线'},
    {'魔符','集中火力型','星尘狂欢','银河'},
    {'恋符','贯通型','非定向激光','Master Spark'},
}or {
    {'星符','ホーミングタイプ','スーパーノヴァ','メテオライト'},
    {'光符','広範囲攻撃タイプ','アースライトレイ','サテライトレイ'},
    {'魔符','狭指向強力タイプ','スターダストレヴァリエ','ミルキーウェイ'},
    {'恋符','貫通タイプ','ノンディレクショナルレーザー','マスタースパーク'},
}
local levels={'Easy','Normal','Hard','Lunatic'}
local function context(sel)
    if not sel then return '' end
    if sel.mode=='spell' then return ('Spell  %03d'):format(sel.spell+1) end
    if sel.mode=='extra' then return sel.stage==10 and 'Extra' or 'Phantasm' end
    if sel.mode=='stage' then return ('Stage %d   %s'):format(sel.stage+1,levels[sel.level+1])end
    return levels[sel.level+1]
end
local function draw(u)
    local intro=min(1,(u.selectAge or 30)/18)
    local move=(1-intro)^2
    local turn=min(1,(u.changeAge or 30)/8)
    local linger=(1-turn)^2
    local cursor=u.cursor
    local time=u.clock or 0
    local glow=cos(time*.074)
    local f=min(1,.55+intro)
    R.pic('script/thc/image/system/logobg.png',320,240,0,0,640,480,255,0,1,1,R.rgb(255,0xb19aab))
    R.pic('player/thc_marisa/image/select.png',234-52*move,245,0,0,512,512,255*f)
    local right=350+58*move
    T.print('Player Select',right+24,38,48,-3,252*f,0xfff9dc,.89)
    T.print(zh and '雾雨 魔理沙'or '霧雨 魔理沙',right+68,93,16,-1,255*f,0xffffff,1.42)
    T.print('Marisa Kirisame',right+60,119,24,-1,228*f,0xffddde)
    for i,v in ipairs(modes) do
        local sel=i==cursor
        local power=sel and 1-linger or i==u.lastCursor and linger or 0
        local x=right+14-17*power
        local y=162+40*(i-1)
        local color=sel and 0xffffac or 0xf0dafa
        local a=(135+120*power)*f
        T.print(string.char(64+i),x,y,32,-2,a,color)
        T.print(v[1],x+33,y-1,16,-1,a,color,1.18+.10*power)
        T.print(v[2],x+88,y,16,-1,a,color)
    end
    local v=modes[cursor]
    local x=right+9*linger
    T.print('Spell Card',x,332,24,-1,235*f,0xffeab5)
    for i=1,2 do
        T.print(i==1 and '高速' or '低速',x,341+i*25,16,-2,255*f,0xffc5e4)
        T.print('「'..v[i+2]..'」',x+36,341+i*25,16,-1,255*f,0xfff5dd)
    end
    T.print(context(u.selection),right+89,449,24,-1,(220+15*glow)*f,0xffe6cd)
end
return draw
