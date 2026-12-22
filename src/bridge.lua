-- Runtime for the statically compiled 2.01 scripts. State is local to an actor.
local B={api={},units=require('compiled.packages'),cache={}}
local A=B.api
local Key=require('keys')
local language=require('language')
local floor,ceil,min,max,abs=math.floor,math.ceil,math.min,math.max,math.abs
-- Script numbers are single precision. Repeated fractional increments
-- affect the heading on later bounces (notably Chen's Last Word).
local function makeSingle()
    local ffi=require('ffi')
    -- Keep compiled hot paths through dense volleys. Avoid compiling
    -- short-lived script branches at every change of attack.
    if jit and jit.status() and jit.opt and ffi.new and
        pcall(jit.opt.start,'maxmcode=12288','maxtrace=6144','hotloop=384','hotexit=96') then
        -- Nothing can yield between the store and load. The slot is
        -- local to this VM and no boxed float escapes into game state.
        local f=ffi.new('float[1]')
        return function(n)f[0]=n;return f[0]end
    end
    -- Interpreter and browser adapter.
    local float=ffi.typeof('float')
    return function(n)return tonumber(float(n))end
end
local single=makeSingle()
B.single=single
-- 2.01 converts headings differently in the movement controller and
-- in script expressions. One rounding here matters after many rebounds.
local radiansPerDegree=single(math.pi/180)
function B.radians(v)return single(single(v)*radiansPerDegree)end
function B.bearing(dx,dy)
    return single(single(math.atan2(single(dy),single(dx))*180)/3.14)
end
function B.translate(x,y,v,a)
    a=B.radians(a);v=single(v)
    return single(single(x)+single(v*math.cos(a))),single(single(y)+single(v*math.sin(a)))
end
local function trunc(n)return n<0 and ceil(n) or floor(n)end
B.trunc=trunc
B.mod=math.fmod
function B.nextSeed(seed)
    return (1664525 * seed + 1013904223) % 4294967296
end

-- Keep surviving actors and shots in creation order.
function B.compact(list)
    local count = 0
    for i = 1, #list do
        local item = list[i]
        if not item.dead then
            count = count + 1
            list[count] = item
        end
    end
    for i = #list, count + 1, -1 do list[i] = nil end
end

function B.truth(a) return a~=nil and a~=false and a~=0 end
local function num(a)
 if a==true then return 1 elseif a==false then return 0 elseif type(a)=='string' then return string.byte(a) or 0 end
 return a
end
B.num=num
function B.add(a,b)
 if type(a)=='table' then local t={};for i=1,#a do t[i]=B.add(a[i],b[i])end;return t end
 return single(single(num(a))+single(num(b)))
end
function B.sub(a,b)
 if type(a)=='table' then local t={};for i=1,#a do t[i]=B.sub(a[i],b[i])end;return t end
 return single(single(num(a))-single(num(b)))
end
local function utf(s)
    local ret={}
    for ch in s:gmatch('[%z\1-\127\194-\244][\128-\191]*') do ret[#ret+1]=ch end
    return ret
end
B.utf=utf
local function idx(i)
    if i==true then return 2 elseif i==false then return 1 end
    return trunc(i)+1
end
function B.at(a,i)
    local k=idx(i)
    if type(a)=='string' then return utf(a)[k] or '' end
    local val=a[k]
    if val==nil then error('Index '..tostring(k-1)..' outside array of '..#a..' items',2) end
    return val
end
function B.put(a,v,i,...)
    local k=idx(i)
    if type(a)=='string' then local s=utf(a);s[k]=v;return table.concat(s) end
    local b={}
    for j=1,#a do b[j]=a[j] end
    if select('#',...)>0 then b[k]=B.put(a[k],v,...) else b[k]=v end
    return b
end
function B.slice(a,x,y)
    local isText=type(a)=='string'
    if isText then a=utf(a) end
    local ret={}
    for j=max(1,idx(x)),min(#a,trunc(y)) do ret[#ret+1]=a[j] end
    if isText then return table.concat(ret) end
    return ret
end
function B.cat(a,b)
    if type(a)=='string' or type(b)=='string' then
        if type(a)=='table' then a=table.concat(a) end
        if type(b)=='table' then b=table.concat(b) end
        return a..b
    end
    local out={}
    for i=1,#a do out[i]=a[i] end
    for i=1,#b do out[#out+1]=b[i] end
    return out
end
function B.eq(a,b)
    if type(a)~='table' or type(b)~='table' then return a==b end
    if #a~=#b then return false end
    for i=1,#a do if not B.eq(a[i],b[i])then return false end end
    return true
end
local function norm(file)
    return (file:lower():gsub('\\','/'):gsub('/+','/'):gsub('^/',''):gsub('^%./',''):gsub('%./%./','../'))
end
B.norm=norm
local function incname(src,path)
    path=path:lower():gsub('\\','/')
    if path:sub(1,2)=='./'then path=src:match('^.*/')..path:sub(3)end
    return norm(path)
end
function B.include(e,path)
    local unit=e.closure.inc[path]
    if e.seen[unit]then return end
    e.seen[unit]=true;unit.init(e)
end
function B.link(path,sub)
    path=norm(path);sub=sub or ''
    local key=path..'#'..sub
    local cached=B.cache[key]
    if cached then return cached end
    local record=assert(B.units[path],'script not found '..path)
    local main=assert(record[sub],'missing script '..key)
    local F=setmetatable({},{__index=A})
    local incmap,seen={},{}
    local function merge(slot)
        local k=slot[1]
        if seen[k]then return seen[k] end
        local unit=require('compiled.'..k)
        seen[k]=unit
        for _,name in ipairs(unit.inc)do
            local p=incname(path,name)
            local t=assert(B.units[p],'missing include '..p)
            incmap[name]=merge(t[''])
        end
        for n,fn in pairs(unit.F)do F[n]=fn end
        return unit
    end
    local top=merge(main)
    if F.__CreateTexTextCache then for k,f in pairs(require("typecache"))do F[k]=f end end
    F.__Wait=function(e,n) if n>0 then coroutine.yield(ceil(n))end end
    local ret={path=path,kind=main[2],sub=sub,entry=top,inc=incmap,mt={__index=F},F=F}
    B.cache[key]=ret
    return ret
end
local function resume(e,task,...)
    local ok,delay=coroutine.resume(task.co,...)
    if not ok then
        local trace=debug and debug.traceback and debug.traceback(task.co,tostring(delay)) or tostring(delay)
        error(('%s:%s tick %s age %s [%s]'):format(e.path,e.sub,e.w.tick,e.age,trace),0)
    end
    task.at=e.w.tick+(delay or 1)
    return coroutine.status(task.co)~='dead'
end
function B.spawn(e,fn,...)
    local task={co=coroutine.create(fn)}
    if resume(e,task,e,...) then e.tasks[#e.tasks+1]=task end
end
-- Initialize runs synchronously. The first yield of its tasks is
-- resumed in the same tick by a newly spawned actor's MainLoop.
function B.activate(e,first)
    for i=first or 1,#e.tasks do
        local task=e.tasks[i]
        task.at=task.at-1
    end
end
function B.delay(e)
    for _,t in ipairs(e.tasks)do t.at=t.at+1 end
end
function B.tasks(e)
    local q=e.tasks
    if #q==0 then return end
    -- Yielding work started during a task resumes ahead of that task on the next tick.
    -- This lets the resource-loading task return before its caller leaves phase 32767.
    local nextq=e.spareTasks or {}
    e.tasks=nextq
    for i=1,#q do
        local t=q[i];q[i]=nil
        if t.at>e.w.tick or resume(e,t)then nextq[#nextq+1]=t end
    end
    e.spareTasks=q
end
function B.new(w,path,sub,x,y,speed,angle,arg,parent)
    local def=B.link(path,sub)
    local e=setmetatable({w=w,path=def.path,kind=def.kind,sub=def.sub,closure=def,seen={},tasks={},
        x=x or 224,y=y or 400,speed=speed or 0,angle=angle or 0,arg=arg or 0,parent=parent,age=0,hp=1,rate=1,brate=1,
        inv=0,delay=0,show=true,auto=true,limit=-1,bonus=0,lifeEnd=0,hitCount=0,circles={},targets={},visual={},draw={},incCount=0},def.mt)
    def.entry.init(e)
    language.apply(e)
    e.seen=nil
    return e
end
function B.final(e)
    if e.final then return end
    e.final=true
    if e.Finalize then e:Finalize()end
end
function B.playerKeys(e,keys)
    e.m_bFlanKeyShot=Key.held(keys,Key.SHOT)
    e.m_bFlanKeySlow=Key.held(keys,Key.SLOW)
    e.m_bFlanKeyUser=Key.held(keys,Key.USER)
end

-- Keep a separate clock for the player. The legacy session primes its
-- tasks once and injects the live keys before the callback.
function B.playerFrame(e,event)
    if e.dead then return end
    local first=1
    if e.age==0 and not e.w.jp201 then
        B.tasks(e)
    else
        first=#e.tasks+1
    end
    e.age=e.age+1
    -- In 2.01 MainLoop sees the previous key coroutine and the last
    -- completed position. The tasks then poll this tick's physical keys.
    if not e.w.jp201 or e.w.options.direct then B.playerKeys(e,e.w.keys)end
    e[event](e)
    -- Only first yields from the callback can resume this frame.
    -- Existing tasks, particularly delayed explosions, keep their deadlines.
    B.activate(e,first)
    B.tasks(e)
end
function B.frame(e,event)
    if e.dead then return end
    e.age=e.age+1
    -- An enemy registers its circles before this tick's tasks change
    -- its shadow mode, invulnerability or damage rates.
    if e.w.jp201 and (e.kind=='script_enemy' or e.kind=='script_enemy_main') then
        local f=e[event or 'MainLoop']
        if f then f(e)end
        if not e.dead then B.tasks(e)end
        return
    end
    B.tasks(e)
    if not e.dead then
        local f=e[event or 'MainLoop']
        if f then f(e)end
    end
end
function B.mixin(module)require(module)(B,A)end
-- Values used by common scripts. Object constants are private to this runtime.
for i,n in ipairs({'OBJ_EFFECT','OBJ_SHOT','OBJ_LASER','OBJ_SINUATE_LASER','OBJ_SPELL','SHOT','ALL','ALPHA','ADD','SUBTRACT',
                  'PRIMITIVE_TRIANGLELIST','PRIMITIVE_TRIANGLESTRIP','PRIMITIVE_TRIANGLEFAN','ENEMY_X','ENEMY_Y','MOVE_NORMAL','MOVE_SLOW',
                  'PLAYER_SPEED_HIGH','USER_PLAYER','PLAYER','COODINATE_TYPE_PARENT','ABSOLUTE','CHILD','BACK','FRONT','LEFT','RIGHT','TEXT_RED',
                  'ITEM_1UP','ITEM_BOMB','ITEM_SCORE'}) do A[n]=i end
-- Named engine shots are distinct from the numeric user sheet. For
-- example, WHITE05 and user graphic 40 have different charge colours.
B.builtinShotBase=65536
for j,color in ipairs({'RED','ORANGE','YELLOW','GREEN','AQUA','BLUE','PURPLE','WHITE'})do
    for i=1,5 do A[color..'0'..i]=B.builtinShotBase+(i-1)*8+j end
end
-- The shot planner treats NULL as "keep this value". Negative unit
-- speeds and angles are valid shot parameters, so -1 cannot be NULL.
A.NULL=-1000000000
A.KEY_FREE=0;A.KEY_PUSH=1;A.KEY_HOLD=2;A.KEY_PULL=3
A.VK_LEFT,A.VK_RIGHT,A.VK_UP,A.VK_DOWN=Key.LEFT,Key.RIGHT,Key.UP,Key.DOWN
A.VK_SLOWMOVE,A.VK_SHOT,A.VK_BOMB=Key.SLOW,Key.SHOT,Key.BOMB
A.VK_USER,A.VK_SKIP=Key.USER,Key.SKIP
function A:absolute(n)return abs(n)end
function A:ceil(n)return ceil(n) end
-- Native function arguments are single precision. In Eirin's geometry
-- spell a computed length just short of 160 otherwise loses a whole lane.
function A:trunc(n)return trunc(single(n)) end
A.int=A.trunc;A.truncate=A.trunc
-- Script trig rounds its argument after multiplying by the stored pi.
local fpi=single(math.pi)
local function angle(v)return single(single(v)*fpi/180)end
function A:sin(v)return math.sin(angle(v)) end
function A:cos(v)return math.cos(angle(v)) end
function A:tan(v)return math.tan(angle(v)) end
function A:atan(v)return single(math.atan(v)*180/fpi)end
function A:atan2(y,x)return single(math.atan2(y,x)*180/fpi)end
function A:log(n)return math.log(n)end
function A:rand(a,b)return a+(b-a)*self.w:random()end
function A:rand_int(a,b)if a>b then a,b=b,a end;return floor(a)+floor(self.w:random()*(floor(b)-floor(a)+1)) end
function A:length(a)
    if type(a)=='table'then return #a end
    if type(a)=='string'then local _,count=a:gsub('[\128-\191]','');return #a-count end
    return 0
end
function A:erase(a,i)
    local t=B.slice(a,0,self:length(a));if type(t)=='string'then t=utf(t);table.remove(t,idx(i));return table.concat(t)end
    table.remove(t,idx(i));return t
end
function A:ToString(x)
    if type(x)=='number'then return string.format('%.6f',x)end
    if type(x)=='table'then return table.concat(x)end
    return tostring(x)
end
function A:RaiseError(s)error('CTC: '..tostring(s),2)end
function A:GetCurrentScriptDirectory()return self.path:match('^.*/') end
function A:GetClipMinX()return 32 end
function A:GetClipMinY()return 16 end
function A:GetClipMaxX()return 416 end
function A:GetClipMaxY()return 464 end
function A:GetCenterX()return 224 end
function A:GetCenterY()return 240 end
function A:GetTime()return self.w.tick*1000/60 end
function A:GetFps()return 60 end
function A:IsReplay()return false end
function A:UsedDebugKey()return false end
function A:Continued()return self.w.continued end
function A:GetKeyState(k)
    local now=Key.held(self.w.keys,k)
    local before=Key.held(self.w.oldkeys,k)
    if now then return before and A.KEY_HOLD or A.KEY_PUSH end
    return before and A.KEY_PULL or A.KEY_FREE
end
local function bucket(e,name)
    local data=e.w.data
    if not data[name] then data[name]={} end
    return data[name]
end
function A:CreateCommonDataArea(name)bucket(self,name)end
function A:SetCommonData(k,v)bucket(self,'')[k]=v end
function A:SetCommonDataEx(name,k,v)
    local t=bucket(self,name)
    t[k]=v
    if self.kind=='script_player_main' and k==self.CL_CD_PLAYER_INYAN_GAUGE then
        self.seenHakurei=t[self.CL_CD_ITEM_HAKUREI]or 0
    end
end
function A:GetCommonData(k)return self:GetCommonDataDefaultEx('',k,'NoData')end
function A:DeleteCommonData(k)self:DeleteCommonDataEx('',k)end
function A:GetCommonDataDefault(k,d)return self:GetCommonDataDefaultEx('',k,d) end
function A:GetCommonDataEx(name,k)return self:GetCommonDataDefaultEx(name,k,0)end
function A:GetCommonDataDefaultEx(name,k,d)
    local v=bucket(self,name)[k]
    if v==nil then return d end
    return v
end
function A:DeleteCommonDataEx(name,k)bucket(self,name)[k]=nil end
function A:ClearCommonData()self.w.data['']={} end
function A:ClearCommonDataEx(name)self.w.data[name]={} end
function A:LoadCommonDataEx(name,path)
    local k=norm(path):match('([^/]+)%.dat$')
    local source=self.w.storage[k]
    if not source then source=language.table(k)end
    local t={}
    for key,v in pairs(source)do t[key]=v end
    self.w.data[name]=t;return true
end
function A:SaveCommonDataEx(name,path)
    local k=norm(path):match('([^/]+)%.dat$')
    local t={}
    for key,v in pairs(bucket(self,name))do t[key]=v end
    self.w.storage[k]=t;self.w.dirty=true;return true
end
function A:SaveCommonDataInReplayFile()self.w.savedCommon=bucket(self,'')end
function A:LoadCommonDataFromReplayFile()self.w.data['']=self.w.savedCommon or {}end
return B
