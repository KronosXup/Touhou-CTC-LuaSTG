-- Compare a recording in one build with playback in another.
package.path='src/?.lua;'..package.path
local ffi=require('ffi')
local U=require('session')
local R=require('replay')
local W=require('world')
ffi.cdef('unsigned long long XXH3_64bits(const void*, size_t);')
local xx=ffi.load('libxxhash.so.0')
local data=ffi.new('double[?]',480000)
local signatures=ffi.new('uint64_t[?]',250000)
local readback=ffi.new('uint64_t[?]',250000)
local function append(list,i)
 data[i]=#list;i=i+1
 for j=1,#list do
  local v=list[j]
  data[i]=v.x or 0;data[i+1]=v.y or 0
  data[i+2]=v.hp or 0;data[i+3]=v.speed or 0
  data[i+4]=v.angle or 0;data[i+5]=v.delay or 0
  data[i+6]=v.id or 0;data[i+7]=(v.dead and 1 or 0)+(v.grazed and 2 or 0)+(v.hit and 4 or 0)
  i=i+8
 end
 return i
end
local function stamp(w)
 local p,s=w.p,w.stage
 local a=w.data[s.FLAN_CDNS]
 data[0]=w.tick;data[1]=w.seed;data[2]=w.score;data[3]=w.points;data[4]=w.graze
 data[5]=w.misses;data[6]=p.x;data[7]=p.y;data[8]=p.lives;data[9]=p.bombs
 data[10]=p.inv;data[11]=p.respawn;data[12]=p.death;data[13]=w.player.m_nInYanGauge or 0
 data[14]=a and a[s.FLAN_CD_PLAYER_POWER]or 0;data[15]=w.data.__THC_TEMP and w.data.__THC_TEMP.ITEM_HAKUREI or 0
 data[16]=s:GetPhase();data[17]=w.boss and w.boss.hp or 0;data[18]=s.m_nScenario
 data[19]=w.slow;data[20]=w.keys;data[21]=w.oldkeys;data[22]=w.nextID
 data[23]=w.boss and w.boss:GetTimer() or 0
 assert(#w.enemies+#w.shots+#w.allies+#w.objects+#w.items<59000)
 local i=append(w.enemies,24);i=append(w.shots,i);i=append(w.allies,i);i=append(w.objects,i);i=append(w.items,i)
 return xx.XXH3_64bits(data,i*8)
end
local function idleDraw(w)
 local s=w.stage
 s:BackGround();s:DrawBottomObject()
 for _,e in ipairs(w.enemies)do
    if e.BackGround then e:BackGround()end
    if e.DrawLoop then e:DrawLoop()end
 end
 if w.player.DrawLoop then w.player:DrawLoop()end
 if w.bomb and w.bomb.DrawLoop then w.bomb:DrawLoop()end
 s:DrawTopObject()
end
local folder=arg[2]
local testing={safe=not os.getenv('RISK')}
local signatureFile=folder..'/signature.dat'
if arg[1]=='record'then
 local stage,level,route,player,spell=tonumber(arg[3]),tonumber(arg[4]),tonumber(arg[5]),tonumber(arg[6]),tonumber(arg[7])
 local opts={stage=stage,level=level,route=route,player=player,spell=spell,replayDir=folder,seed=738492,testing=testing}
 if os.getenv('CTC_TAPE_F9') then
    opts.reference,opts.direct,opts.wholeStep=true,true,true
    opts.enhancedPickup,opts.shortVolley=true,true
    opts.clearPlus,opts.cutMissLaser,opts.fixReentry=true,true,true
 end
 local u=U.new(opts)
 local w=u.world
 for j=1,198000 do
  local key=288
  if j%781==0 then key=key+128 end
  if j%2903==0 then key=key+64 end
  if j%512<39 then key=key+1 elseif j%512<78 then key=key+2 end
  if j%250>=175 then key=key+16 end
  local before=w.tick
  u:advance(key,1)
  assert(u.world==w and w.tick<250000)
  if w.tick~=before then signatures[w.tick-1]=stamp(w) end
  if w.ended or stage==7 and w.stage.m_nSpellPracticeRetryTime>=0 then break end
  if j%39==0 then idleDraw(w)end
 end
 assert(w.ended or stage==7 and w.stage.m_nSpellPracticeRetryTime>=0)
 local rec=u.recording
 assert(R.prepare(rec,w) and R.save(folder,1,'QA',rec))
 assert(rec.count==w.tick)
 local f=assert(io.open(signatureFile,'wb'));assert(f:write(ffi.string(signatures,w.tick*8)));assert(f:close())
 print('TAPE',w.tick,w.score,w.misses,tonumber(rec.h.settings))
else
 local t=assert(R.load(folder,1,true))
 local w=W.new(R.options(t,{},testing))
 local f=assert(io.open(signatureFile,'rb'));local s=f:read('*a');f:close()
 assert(#s==t.h.count*8);ffi.copy(readback,s,#s)
 local mismatch=0
 local r
 for j=1,t.h.count do
  r=R.step(t,w)
  assert(w.tick==j)
  signatures[j-1]=stamp(w)
  if signatures[j-1]~=readback[j-1] then
    if mismatch<2 then print('DIFF',j,w.score,w.misses,#w.shots,#w.objects)end
    mismatch=mismatch+1
  end
  if j%39==0 and not r then idleDraw(w)end
  if r then break end
 end
 print('CHECK',w.tick,w.score,w.misses,r,mismatch)
 assert(r=='end' and mismatch==0)
end
