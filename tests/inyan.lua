-- 2.01 traces. Each row describes one C launch over the same 23x23 field.
-- name, clip margins (0 = engine default), input mask, second press or 0,
-- launch x/y, flight ticks, burst x/y, circle queries, removed pellets,
-- queued Hakurei items, and hits for each registered enemy.
package.path='src/?.lua;'..package.path
local W=require('world')
local cases={
    {"orb1",{32,64,32,32},128,0,224.0,400.0,124,224.0,-48.0000114440918,960,5,3,{}},
    {"orb2",{32,64,32,32},128,16,224.0,400.0,16,224.0,314.1999816894531,2112,444,353,{}},
    {"orb3",{32,64,32,32},132,25,224.0,392.20001220703125,25,224.0,170.6000213623047,1920,515,422,{}},
    {"orb4",{32,64,32,32},148,25,224.0,392.6999816894531,25,224.0,215.42002868652344,1920,515,433,{}},
    {"orb5",{32,64,32,32},136,0,224.0,411.6999816894531,10,224.0,499.2999572753906,2304,256,190,{}},
    {"angles1",{32,32,32,32},128,0,224.0,400.0,108,224.0,-16.000011444091797,960,19,13,{}},
    {"angles2",{32,32,32,32},136,0,224.0,411.6999816894531,10,224.0,499.2999572753906,2304,256,190,{}},
    {"angles3",{32,32,32,32},132,0,224.0,392.20001220703125,50,224.0,-19.39996337890625,1408,121,103,{}},
    {"angles4",{32,32,32,32},129,0,212.30001831054688,400.0,24,-0.8333473205566406,400.0,1920,126,111,{}},
    {"angles5",{32,32,32,32},130,0,235.69998168945312,400.0,24,448.8332824707031,400.0,1920,126,117,{}},
    {"angles6",{64,64,64,64},129,0,212.30001831054688,400.0,28,-34.300010681152344,400.0,1792,75,65,{}},
    {"angles7",{64,64,64,64},136,0,224.0,407.79998779296875,14,224.0,532.5999755859375,2176,171,130,{}},
    {"angles8",{32,100,50,50},128,0,224.0,400.0,142,224.0,-84.00001525878906,960,0,0,{}},
    {"angles9",{32,32,32,32},128,88,224.0,400.0,88,224.0,27.63998794555664,1024,49,45,{}},
    {"angles10",{32,32,32,32},136,0,224.0,411.6999816894531,10,224.0,499.2999572753906,2304,256,190,{}},
    {"diag1",{32,32,32,32},134,13,235.03253173828125,381.16754150390625,13,316.7740783691406,299.4259948730469,2176,460,355,{}},
    {"diag2",{32,32,32,32},153,9,213.67465209960938,418.12530517578125,9,169.4757537841797,462.3241882324219,2304,305,229,{}},
    {"diag3",{32,32,32,32},149,0,212.47238159179688,384.5723876953125,45,-0.7532968521118164,171.3467254638672,1472,114,84,{}},
    {"diag4",{32,32,32,32},138,0,235.03253173828125,414.9324951171875,13,316.7740783691406,496.6740417480469,2176,198,153,{}},
    {"diag5",{32,32,32,32},146,18,240.2999725341797,400.0,18,369.0466613769531,400.0,2048,235,200,{}},
    {"enemy1",{32,32,32,32},128,0,224.0,400.0,27,224.0,257.0,1856,446,367,{299}},
    {"enemy2",{32,32,32,32},128,0,224.0,400.0,29,224.0,247.1199951171875,1792,442,385,{124}},
    {"enemy3",{32,32,32,32},128,0,224.0,400.0,108,224.0,-16.000011444091797,960,19,13,{8}},
    {"enemy4",{32,32,32,32},128,0,224.0,400.0,27,224.0,257.0,1856,446,367,{299}},
    {"enemy5",{32,32,32,32},128,0,224.0,400.0,27,224.0,257.0,1856,446,367,{299}},
    {"stack1",{32,32,32,32},128,0,224.0,400.0,27,224.0,257.0,1856,446,367,{299,0,0}},
    {"stack2",{32,32,32,32},128,0,224.0,400.0,22,224.0,282.3999938964844,1984,455,376,{283,103,51}},
    {"stack3",{32,32,32,32},128,0,224.0,400.0,27,224.0,257.0,1856,446,367,{205}},
    {"stack4",{32,32,32,32},128,0,224.0,400.0,27,224.0,257.0,1856,446,367,{299}},
    {"stack5",{32,32,32,32},128,21,224.0,400.0,21,224.0,287.6000061035156,1984,457,379,{137}},
    {"default1",{0,0,0,0},128,0,224.0,400.0,124,224.0,-48.0000114440918,960,5,3,{}},
    {"default2",{0,0,0,0},136,0,224.0,411.6999816894531,14,224.0,536.4999389648438,2176,160,127,{}},
    {"default3",{0,0,0,0},129,0,216.20001220703125,400.0,29,-38.60000228881836,400.0,1792,70,53,{}},
}
-- This route intersects one pellet before the shock wave. Reproduce the
-- movement to avoid treating that pellet as an extra orb reward.
local diagonal={{235.032531738,381.167541504},{237.790664673,378.409423828},{240.548797607,375.651306152},{243.306930542,372.893188477},{246.065063477,370.135070801},{248.823196411,367.376953125},{251.581329346,364.618835449},{254.33946228,361.860717773},{257.097595215,359.102600098},{259.855712891,356.344482422},{262.613830566,353.586364746},{265.371948242,350.82824707},{268.130065918,348.070129395},{270.888183594,345.312011719},{273.64630127,342.553894043},{276.404418945,339.795776367},{279.162536621,337.037658691},{281.920654297,334.279541016},{284.678771973,331.52142334},{284.678771973,327.621429443},{284.678771973,327.621429443},{284.678771973,327.621429443}}
local function test(row)
    local label,clip,mask,manual,x,y,flight,burstX,burstY,calls,erased,items,hits=unpack(row)
    local w=W.new{stage=-1,route=0,level=0,player=1,seed=897201,testing={safe=true}}
    local s,p,e=w.stage,w.p,w.player
    s.Stage1A=function()end
    for i=1,185 do w:step(0)end
    if clip[1]>0 then s:SetShotAutoDeleteClip(unpack(clip))end
    s:SetCommonDataEx(s.CL_CDNS_TEMP,s.CL_CD_ITEM_HAKUREI,1000)
    s:SetCommonDataEx(s.CL_CDNS_TEMP,s.CL_CD_PLAYER_INYAN_GAUGE_DEFAULT,255)
    for i=1,18 do w:step(0)end
    p.x,p.y=x,y
    w:step(0)
    for ix=0,22 do
        for iy=0,22 do s:CreateShot01(48+16*ix,16*iy,0,90,17,0) end
    end
    local function target(x0,y0,speed,inv)
        local id=s:CreateEnemyFromFile(s.z_s_07,x0,y0,speed,0,1)
        local a=w.lookup[id]
        a.tasks={};a.born=w.tick
        a.x,a.y,a.hp,a.inv=x0,y0,1000,inv
        function a:MainLoop()self:SetCollisionA(self.x,self.y,13)end
    end
    if #hits>0 then
        local tx=label=='enemy2' and 254 or label=='enemy3' and 265 or 224
        local inv=(label=='enemy5' or label=='stack4') and 400 or 0
        if label=='stack3'then target(199,260,1.5,0)
        elseif label=='stack2' then
            for i=1,3 do target(224,320-30*i,0,0)end
        elseif label=='stack1' or label=='enemy4' then
            for i=1,3 do target(224,260,0,0)end
        else target(tx,260,0,inv)end
    end
    local query,queue,wave=e.GetEnemyShotCountEx,e.SetItemQueue,e.InYanShockWave
    local count,generated,bursts=0,0,0
    function e:GetEnemyShotCountEx(...)
        count=count+1
        return query(self,...)
    end
    function e:SetItemQueue(kind,...)
        if kind==self.ITEMEX_HAKUREI and select(3,...)==3 and select(4,...)==270 then generated=generated+1 end
        return queue(self,kind,...)
    end
    function e:InYanShockWave(xx,yy,n)
        assert(n==flight and math.abs(xx-burstX)<.002 and math.abs(yy-burstY)<.002,
            label..' flight '..n..' '..xx..','..yy)
        bursts=bursts+1
        return wave(self,xx,yy,n)
    end
    local actual={0,0,0}
    for tick=0,flight+85 do
        local key=tick==0 and mask or manual>0 and tick==manual and 128 or 0
        if label=='diag1' then
            p.x,p.y=unpack(diagonal[math.min(tick+1,#diagonal)])
            w:step(key,true)
        else w:step(key)end
        if tick==0 then
            assert(s:GetCommonDataEx(s.CL_CDNS_TEMP,s.CL_CD_ITEM_HAKUREI)==990,label..' H cost')
            assert(w.orbUsed and e.m_nInYanGauge==32,label..' launch')
        end
        for j,a in ipairs(w.enemies)do
            actual[j]=actual[j]+a.hitCount
            if a.inv>0 then assert(a.hp==1000,label..' invincible damage')end
        end
        assert(w.pulseGrid==nil)
    end
    assert(bursts==1 and calls==count,label..' queries '..count)
    assert(529-#w.shots==erased,label..' erased '..(529-#w.shots))
    assert(generated==items,label..' drops '..generated)
    for j,n in ipairs(hits)do assert(n==actual[j],label..' hits '..j..': '..actual[j])end
end
for _,row in ipairs(cases)do test(row)end
print('PASS: '..#cases..' orb traces from 2.01')
