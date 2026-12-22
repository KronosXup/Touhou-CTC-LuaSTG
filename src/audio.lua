local L=lstg
local B=require('bridge')
local media=require('media')
local S={}
local bus=require('shortsound')
function S.init()bus.init()end
function S.close()bus.close()end
local active,paused=nil,false
local carry
local music,sounds,missing,played={},{},{},{}
local menu='lib/thccl/se/'
local aliases={
    ['@select']=menu..'select00.wav',['@accept']=menu..'ok00.wav',['@cancel']=menu..'cancel00.wav',
    ['@extend']='builtin/se1up.wav',['@spell']='builtin/seusespellcard.wav',
    ['@capture']='builtin/segetspellcardbonus.wav',['@hit']=menu..'damage00.wav',['@low']=menu..'damage01.wav',
    ['@destroy']='se/seenemyexplode01.wav',['@miss']='builtin/seplayercollision.wav',['@graze']='se/segraze.wav',['@bomb']='builtin/seplayerspellcard.wav',
    ['@count']=menu..'timeout.wav',['@count2']=menu..'timeout02.wav',['@score']='se/sescore.wav'
}
local base=.36
local function resolve(file)
    if type(file)~='string'then return end
    local path=aliases[file]or B.norm(file)
    if not media[path]and media['builtin/'..path:match('[^/]+$')]then path='builtin/'..path:match('[^/]+$')end
    if media[path]then return path end
    if not missing[path]then print('CTC missing audio: '..file);missing[path]=true end
end
-- Compare with CTC's own mix. PlayerShot is already quiet in the WAV.
-- The original fan of enemy shots and the damage sounds are mono.
local levels={
    ['playershot.wav']=.50,['powerup.wav']=.35,['segraze.wav']=.45,
    ['seplayercollision.wav']=.32,['seplayerspellcard.wav']=.37,
    ['damage00.wav']=.41,['damage01.wav']=.32,['seenemyexplode01.wav']=.40,
    ['tan00.wav']=.46,['tan01.wav']=.46,['tan02.wav']=.46,
    ['sescore.wav']=.29,['lazer00_.wav']=.22,['power0.wav']=.30,
    ['ok00.wav']=.36,['cancel00.wav']=.36,['select00.wav']=.36
}
local function fallback(path)
    if sounds[path]~='evo' then
        local ok,err=pcall(L.LoadSound,path,path)
        if not ok then
            if not missing[path] then print('CTC decode failed: '..tostring(err));missing[path]=true end
            return false
        end
        sounds[path]='evo'
    end
    return true
end
function S.load(file)
    local path=resolve(file)
    if not path then return end
    if not sounds[path] then
        if bus.load(path,path)then sounds[path]='short'
        elseif not fallback(path)then return end
    end
    return path
end
function S.sound(w,file)
    if w.storage.config and w.storage.config.CONFIG_SE==false then return end
    local name=S.load(file)
    if not name then return end
    local delta=w.tick-(played[name]or -1000)
    if delta>=0 and delta<2 then return end
    local leaf=name:match('[^/]+$')
    local vol=levels[leaf]or .355
    if sounds[name]~='short' or not bus.play(name,vol) then
        if not fallback(name)then return end
        L.PlaySound(name,vol,0)
    end
    played[name]=w.tick
end
function S.respond(w)
    local f=w and w.feedback
    if not f or f.audible then return end
    f.audible=true
    if f.volley then S.sound(w,w.player.SE_SHOT)end
    if f.guard then S.sound(w,'@bomb')end
    if f.orb and #f.allies>0 then S.sound(w,menu..'tan02.wav')end
end
function S.prepare(file)
    local path=resolve(file)
    if not path then return end
    if music[path]==nil then music[path]=pcall(L.LoadMusic,path,path,0,0,false)end
    if music[path]then return path end
end
function S.reset(keepMusic)
    bus.silence()
    played={}
    carry=keepMusic and active
    if carry then S.pause(false);return end
    if active then L.StopMusic(active)end
    active=nil;paused=false
end
function S.music(w,file,early)
    local track
    if file~=0 and w.storage.config.CONFIG_BGM~=false then track=S.prepare(file)end
    -- Only the next scripted cue may inherit this playback position.
    local same=track and track==active and track==carry
    carry=early and track
    if same and (not L.GetMusicState or L.GetMusicState(track)=='playing')then return end
    if active then L.StopMusic(active)end
    active=track;paused=false
    if active then L.PlayMusic(active,base)end
end
function S.tick(w)
    if not active or paused then return end
    if w.fade then
        local q=math.max(0,1-(w.tick-w.fadeStart)/w.fade)
        L.SetBGMVolume(active,base*q)
        if q<=0 then L.StopMusic(active);active=nil end
    end
end
function S.pause(b)
    if b then bus.silence()end
    if active and b~=paused then
        if b then L.PauseMusic(active)else L.ResumeMusic(active)end
        paused=b
    end
end
return S
