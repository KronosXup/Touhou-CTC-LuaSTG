-- Capture timing at normal, full-gauge and last-life hits. The 2.01
-- collision cue plays during the initial double ring, before a life is lost.
package.path='src/?.lua;'..package.path
local Session=require('session')
local function run(full,canContinue,rescue)
    local sounds,paused={},false
    local function noop()end
    local audio={reset=noop,prepare=noop,load=noop,tick=noop,music=noop}
    function audio.sound(w,id)
        if id=='@miss'then sounds[#sounds+1]=w.tick end
    end
    function audio.pause(b)paused=b end
    local u=Session.new{stage=-1,player=1,level=1,route=0,audio=audio}
    local w=u.world
    local p,s=w.p,w.stage
    function s:Stage1A()
        self:SetCommonDataEx(self.FLAN_CDNS,self.FLAN_CD_PLAYER_POWER,64)
        self:SetCommonDataEx(self.CL_CDNS_TEMP,self.CL_CD_ITEM_HAKUREI,100)
        if full then self:SetCommonDataEx(self.CL_CDNS_TEMP,self.CL_CD_PLAYER_INYAN_GAUGE_DEFAULT,255)end
    end
    for i=1,311 do u:advance(16,1)end
    local grace=full and 60 or 16
    assert(p.grace==grace)
    p.lives=1;p.x,p.y=148,328
    w.continueLimit=canContinue and 1 or 0
    u:advance(16,1)
    s:CreateShot01(72,120,.5,90,17,0)
    local old=w.shots[#w.shots]
    s:CreateShot01(p.x,p.y,0,0,17,0)
    u:advance(16,1)
    local hit=w.tick
    assert(p.death==grace and p.lives==1 and #sounds==1 and sounds[1]==hit)
    if rescue then
        u:advance(16,5);u:advance(80,1);u:advance(16,135)
        assert(p.lives==1 and w.misses==0 and #sounds==1 and u.scene=='play')
        return
    end
    for i=1,grace+59 do
        u:advance(16,1)
        assert(u.scene=='play' and not paused and not w.ended and p.x==148)
        if i<grace then assert(p.lives==1)
        else
            assert(p.lives==0 and p.respawn==60+grace-i)
            if i==grace+30 then assert(old.missAlpha>0 and old.missAlpha<.7)end
        end
    end
    u:advance(16,1)
    assert(u.scene=='lost' and paused and p.hit==0 and p.lives==0 and #sounds==1)
    assert(u.lostAt==u.clock and w.tick==hit+grace+60 and old.missAlpha<.1)
    u:advance(0,40)
    assert(w.tick==hit+grace+60 and u.clock-u.lostAt==40)
    if canContinue then
        u:advance(32,.25)
        assert(u.world==w and u.scene=='play' and not paused and w.continued)
        assert(p.lives==w.initialLives and p.bombs==w.normBomb and p.inv>=120)
        assert(p.x==224 and p.y==400 and p.respawn==0 and not w.ended)
        u:advance(0,1)
        assert(p.hit==.5 and not w.player.m_bPlayerMissed)
    else
        u:advance(8,.25);u:advance(32,.25)
        assert(u.scene=='title' and u.world~=w)
    end
end
for _,full in ipairs{false,true}do
    run(full,true,true)
    run(full,true,false)
    run(full,false,false)
end
print('PASS: collision sound, deathbomb, last-life sweep, freeze, continue and title')
