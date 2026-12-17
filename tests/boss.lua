package.path='src/?.lua;'..package.path
local Session=require('session')
local B=require('bridge')
local A=B.api
local function probe(path)
    local u=Session.new({stage=-1,player=1,route=0,level=1,seed=3312,testing={safe=true}})
    local w=u.world
    for i=1,154 do w:step(0)end
    B.spawn(w.stage,function(e)
        coroutine.yield(1)
        w.data.__THC_TEMP.ITEM_HAKUREI=190
        e:SetCommonDataEx(e.FLAN_CDNS,e.FLAN_CD_PLAYER_POWER,128)
        e:SetCommonDataEx(e.CL_CDNS_TEMP,e.CL_CD_PLAYER_INYAN_GAUGE_DEFAULT,255)
        w:enemy('script/thc/'..(path or 'meirin2s')..'.dnh','',224,120,0,0,0,nil,true)
    end)
    for i=155,202 do w:step(0)end
    return w,w.boss
end
do
    local w,b=probe()
    for _,want in ipairs({2043983,2043418,2042852,2042286})do
        assert(w.player:GetSpellCardBonusScore()==want,w.player:GetSpellCardBonusScore())
        w:step(0)
    end
    while w.tick<301 do w:step(0)end
    assert(b:GetSpellCardBonusScore()==1987991)
    w:step(64)
    assert(w.p.bombs==2 and b:GetSpellCardBonusScore()==0)
    assert(w.data.__THC_TEMP.ITEM_HAKUREI==184 and w.player.m_nInYanGauge==204)
end
do
    local w,b=probe()
    w.options.testing.safe=false
    w:die()
    assert(w.p.death==60 and w.p.lives==3)
    for i=1,119 do
        w:step(0)
        assert(b:GetSpellCardBonusScore()>0,'bonus cleared before respawn')
        assert(w.p.lives==(i>=60 and 2 or 3),'life deducted at wrong frame')
    end
    w:step(0)
    assert(w.p.respawn==0 and b:GetSpellCardBonusScore()==0)
end
for _,path in ipairs({'meirin2s','meirinl'})do
    local w,b=probe(path)
    while w.tick<517 do w:step(0)end
    w:clearShots('erase')
    local value=b:GetSpellCardBonusScore()
    if path=='meirin2s'then assert(value==1865827,value)end
    b.hp=0
    w.stage:CreateShot01(69,76,1,0,17,0)
    local shot=w.shots[#w.shots]
    for i=1,59 do
        w:step(0)
        assert(shot.x==69+i and not shot.dead)
        assert(not b.captured and b:GetSpellCardBonusScore()==value)
    end
    w:step(0)
    assert(shot.dead and #w.items>=1 and b.captured and w.score>=value)
    for i=1,24 do
        w:step(0)
        assert(w.boss==b and w.player:GetSpellCardBonusScore()==value)
    end
    w:step(0)
    assert(b.final and not w.boss and w.player:GetSpellCardBonusScore()==0)
    local small=0
    for _,it in ipairs(w.data.__THC_TEMP.ITEM_QUEUE_CREATE or{})do
        if it[1]==w.stage.ITEMEX_HAKUREI then small=small+1 end
    end
    assert(small==50,'expected 50 H items, got '..small)
end
do
    local w,b=probe()
    w:clearShots('erase')
    w.options.testing.safe=false
    b.hp=0
    w.stage:CreateShot01(w.p.x-23,w.p.y,2,0,17,0)
    for i=1,12 do w:step(0)end
    assert(w.p.death>0 and w.graze==1)
end
do
    local w,b=probe('meirin1s')
    b.hp=0;w:step(0)
    assert(b.postEnd==w.tick+25 and not b.final)
    for i=1,25 do w:step(0)end
    assert(b.final and not w.boss)
    local u=Session.new({stage=7,level=1,spell=7,testing={safe=true}})
    w=u.world
    for i=1,320 do w:step(0)end
    b=assert(w.boss)
    b.hp=0;w:step(0)
    assert(b.postEnd==w.tick+25 and not b.final)
    for i=1,25 do w:step(0)end
    assert(b.final and not w.boss)
end
do
    local w=probe()
    for _,v in ipairs({{0,300},{39,300},{40,310},{79,310},{80,320},{119,320},{120,330},{239,350},{240,360},{500,420}})do
        w.graze=v[1];w.score=0
        w.stage:CreateShot01(w.p.x,w.p.y,0,0,17,0)
        w.stage:DeleteEnemyShotToItem(A.ALL)
        w:stepCombat()
        assert(w.score==v[2],w.score)
    end
end
do
    local w=probe()
    for _,case in ipairs({
        {24,0},{27,0},{28,0},{28.125,0},{31,0},{32,1},{33,1},{35.875,1},{36,1},{36.125,1},{37,1},{38,1},{39,1},
        {40,2},{43.875,2},{44,2},{44.125,2},{52,3},{60,4},{64,5},{68,5},{76,6},{80,7},{84,7},{96,9},{108,10},
        {128,13},{160,17},{200,22},{260,29},{330,38}
    })do
        w.score=0;w.graze=0
        w.stage:CreateShot01(w.p.x,w.p.y-case[1],0,0,17,0)
        w.stage:DeleteEnemyShotToItem(A.ALL)
        w.graze=40
        for i=0,case[2]-1 do w:stepCombat();assert(w.score==0)end
        w:stepCombat();assert(w.score==300,'conversion d='..case[1])
    end
end
do
    local u=Session.new({stage=-1,level=1,testing={safe=true}})
    local w=u.world
    for i=1,179 do u:advance(0,1)end
    w.stage:CreateShot01(170,90,1,0,17,0)
    local shot=w.shots[#w.shots]
    local x=w.p.x
    w.stage:TimeStop(60,1,1,1)
    for i=1,60 do u:advance(2,1)end
    assert(w.p.x==x and shot.x==170)
    u:advance(2,1)
    assert(w.p.x==x+3.9 and shot.x==171)
    local old=w.tick
    w.stage:Slow(1)
    for i=1,60 do u:advance(0,1)end
    assert(w.tick==old+30)
    w.stage:Slow(0)
    for i=1,60 do u:advance(0,1)end
    assert(w.tick==old+90)
end
print('PASS: bonus timing, misses, life effects, item values, time stop and scripted slow motion')
