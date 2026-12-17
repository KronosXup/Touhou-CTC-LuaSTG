-- The replica saves only its own progress and settings. No Lua chunks are evaluated.
local ReplayName=require('replayname')
local P={}
local sections={'result','config','selection'}
local function pack(value,out)
    local t=type(value)
    if t=='table'then
        out[#out+1]='['
        for i=1,#value do pack(value[i],out)end
        out[#out+1]=']'
    elseif t=='number'then out[#out+1]=string.format('%.17g',value)
    elseif t=='boolean'then out[#out+1]=value and 't' or 'f'
    elseif t=='string'then out[#out+1]='!'..value:gsub('.',function(c)return string.format('%02x',c:byte())end)
    else error('Unsupported record type: '..t)end
end
local function unpackValue(tokens,depth)
    assert(depth<=24)
    local t=assert(tokens())
    if t=='['then
        local a={}
        while true do
            local v=unpackValue(tokens,depth+1)
            if v==nil then return a end
            a[#a+1]=v
            assert(#a<=1048576)
        end
    elseif t==']'then return nil
    elseif t=='f'then return false
    elseif t=='t'then return true
    elseif t:sub(1,1)=='!'then
        assert(#t%2==1 and t:match('^!%x*$'))
        return (t:sub(2):gsub('..',function(s)return string.char(tonumber(s,16))end))
    end
    local n=assert(tonumber(t))
    assert(n==n and math.abs(n)<1e35)
    return n
end
local files=require('savefile')
local maxBytes=32*1024*1024
local header='CTC2-LSTG 1\n'
local marker='selection _ctcCheck '
-- Keep the v1 grammar so older builds can read the gameplay fields.
-- Size and Adler-32 also catch truncation at a complete line boundary.
local function check(s)
    local a,b=1,0
    for i=1,#s do
        a=(a+s:byte(i))%65521
        b=(b+a)%65521
    end
    return marker..'[ '..#s..' '..(b*65536+a)..' ]\n'
end
local function decode(bytes)
    assert(bytes:sub(1,#header)==header and bytes:sub(-1)=='\n')
    local body=bytes:sub(#header+1)
    if body:sub(1,#marker)==marker then
        local pos=assert(body:find('\n',1,true))
        local digest=body:sub(1,pos)
        body=body:sub(pos+1)
        assert(digest==check(body))
    end
    local saved={}
    for line in body:gmatch('([^\n]*)\n')do
        local tokens=line:gmatch('%S+')
        local s,k=tokens(),tokens()
        assert(s=='result'or s=='config'or s=='selection')
        assert(k and k:match('^[%w_%.%-]+$') and k~='_ctcCheck')
        saved[s]=saved[s]or{}
        assert(saved[s][k]==nil)
        local value=unpackValue(tokens,1)
        assert(value~=nil and not tokens())
        saved[s][k]=value
    end
    -- All releases end with the selection section, including new profiles.
    local sel=assert(saved.selection)
    assert(type(sel.player)=='number' and sel.player>=1 and sel.player<=4 and sel.player%1==0)
    if sel.spell~=nil then assert(type(sel.spell)=='number'and sel.spell%1==0 and sel.spell>=1 and sel.spell<=388)end
    if sel.replayName~=nil then assert(ReplayName.valid(sel.replayName))end
    local result=saved.result or{}
    for _,k in ipairs{'HISTORY_BGM','SPELL_HISTORY_COUNT_GET','SPELL_HISTORY_COUNT_TRY',
                      'SPELL_HISTORY_HISCORE','SPELL_HISTORY_RELEASE'}do
        if result[k]~=nil then
            local list=result[k]
            assert(type(list)=='table' and #list==(k=='HISTORY_BGM' and 40 or 400))
            for i=1,#list do assert(type(list[i])=='number')end
        end
    end
    for _,k in ipairs{'HISTORY_STAGE_TRY','HISTORY_STAGE_CLEAR'}do
        if result[k]~=nil then
            local rows=result[k]
            assert(type(rows)=='table')
            for i=1,#rows do
                local row=rows[i]
                assert(type(row)=='table'and #row==(k=='HISTORY_STAGE_TRY' and 5 or 7))
                for j=1,#row do assert(type(row[j])=='number')end
            end
        end
    end
    if result.HISTORY_COUNT_TOTAL~=nil then assert(type(result.HISTORY_COUNT_TOTAL)=='number')end
    return saved
end
local function readBytes(path)
    local f,_,err=io.open(path,'rb')
    if not f then return nil,err==2 and 'missing' or 'unreadable' end
    local one,why=f:read(1)
    if not one then f:close();return nil,why and 'unreadable' or 'corrupt' end
    local size=f:seek('end')
    if not size or not f:seek('set',0)then f:close();return nil,'unreadable'end
    if size>maxBytes then f:close();return nil,'corrupt'end
    local bytes=f:read(size)
    local closed=f:close()
    if not closed or not bytes or #bytes~=size then return nil,'unreadable'end
    return bytes
end
local function read(path)
    local bytes,err=readBytes(path)
    if not bytes then return nil,err end
    local ok,t=pcall(decode,bytes)
    if not ok then return nil,'corrupt'end
    return t,nil,bytes
end
function P.load(path)
    local saved,err,bytes=read(path)
    if saved then return saved,{status='ok',original=bytes}end
    local fallback,why=read(path..'.bak')
    if err=='missing' and why=='missing' then return {},{status='new'}end
    if err=='missing'then err=fallback and 'backup' or 'orphan' end
    print('CTC progress protected',err,fallback and 'using backup' or 'no readable backup')
    return fallback or {},{status=err,lock=err,backup=fallback~=nil}
end
local function encode(storage)
    local lines={}
    for _,section in ipairs(sections)do
        local source=storage[section]or{}
        local keys={}
        for k in pairs(source)do keys[#keys+1]=k end
        table.sort(keys)
        for _,k in ipairs(keys)do
            if k~='RESUME_ENABLE' and k~='_ctcCheck' then
                local out={section,k}
                pack(source[k],out)
                lines[#lines+1]=table.concat(out,' ')
            end
        end
    end
    local body=table.concat(lines,'\n')..'\n'
    local data=header..check(body)..body
    assert(#data<=maxBytes)
    decode(data)
    return data
end
local function stage(path,bytes)
    local tmp=path..'.tmp'
    -- Leave a failed previous transaction, a directory or a file still
    -- held by another process alone. Never truncate an existing .tmp.
    local present,_,why=io.open(tmp,'rb')
    if present then present:close();return false end
    if why~=2 then return false end
    local f=io.open(tmp,'wb')
    if not f then return false end
    local ok=f:write(bytes)
    local closed=f:close()
    if ok and closed and readBytes(tmp)==bytes then return true end
    os.remove(tmp)
    return false
end
local function replace(path)
    if files.commit(path)then return true end
    os.remove(path..'.tmp')
    return false
end
function P.save(path,storage,state)
    if not state then local _,m=P.load(path);state=m end
    if state.lock then return false end
    local current,err=readBytes(path)
    -- A second instance, cloud sync or external damage must not turn
    -- the next auto-save into an overwrite of an unfamiliar file.
    if current~=state.original or err and err~='missing' then
        if err=='unreadable'then return false end
        state.lock='changed'
        return false
    end
    local data=encode(storage)
    local bak=path..'.bak'
    local good,why=read(bak)
    if why=='unreadable'then return false end
    if not current and why~='missing' and not state.seeded then
        state.lock='changed'
        return false
    end
    if current==data then
        if good then return true end
        return stage(bak,data) and replace(bak)
    end
    if not stage(path,data)then return false end
    -- Only ever rotate the validated bytes read at load / last commit.
    -- Seed a first backup from the verified pending record on a new game.
    local previous=current or data
    if not stage(bak,previous)or not replace(bak)then
        os.remove(path..'.tmp')
        return false
    end
    if not current then state.seeded=true end
    local after,reason=readBytes(path)
    if after~=current or reason and reason~='missing' then
        os.remove(path..'.tmp')
        if reason~='unreadable' then state.lock='changed' end
        return false
    end
    if not replace(path)then return false end
    state.original=data
    state.status='ok'
    return true
end
return P
