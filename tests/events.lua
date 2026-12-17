package.path='src/?.lua;'..package.path
local W=require('world')
local function make(route)
    local cues={}
    local audio={load=function()end,prepare=function()end,music=function()end}
    function audio.sound(w,name)
        name=name:lower():gsub('\\','/'):match('[^/]+$')
        cues[name]=(cues[name]or 0)+1
    end
    local w=W.new({stage=-1,level=1,route=route,player=route+1,audio=audio,testing={safe=true}})
    return w,cues
end
do
    local w,events=make(2)
    for i=1,180 do w:step(0)end
    local function enemy()
        local id=w:enemy('script/thc/g_04.dnh','',192,130,0,0,0,nil,false)
        local e=w.lookup[id];e.inv=0;e.rate=1
        return e
    end
    local vanish=enemy();vanish:VanishEnemy();w:finishEnemy(vanish)
    local scripted=enemy();scripted.hp=0;w:finishEnemy(scripted)
    assert(not events['@destroy'])
    local killed=enemy();w:damage(killed,1000,false);w:finishEnemy(killed);w:finishEnemy(killed)
    assert(events['@destroy']==1)
    for i=1,2 do w.stage:CreateShot01(234,400,0,0,17,0);w:step(0)end
    assert(events['@graze']==2)
end
for _,route in ipairs({0,2})do
    local w,events=make(route)
    for i=1,18500 do
        if i>2600 then
            w.data.__THC_TEMP.ITEM_HAKUREI=400
            local b=w.boss
            if b and b.age>320 and b.hp>0 and not w.dialog and b.maxhp and b.maxhp>1 then
                w:damage(b,19000,false)
            end
        end
        w:step(288)
        if w.stage:GetCommonDataDefaultEx(w.stage.FLAN_CDNS,w.stage.FLAN_CD_STAGE,0)==2 then break end
    end
    assert(events['@destroy']>0 and events['@graze']>0)
    assert(events['@spell']==3 and events['@capture']==3 and events['enep01.wav']==2)
    assert(events['damage00.wav']>0 and not events['@hit']and not events['@low'])
end
print('PASS: actor vanishing, destruction, odd/even graze, 1A and 1C card and boss sound events')
