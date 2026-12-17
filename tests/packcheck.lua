package.path='src/?.lua;'..package.path
local check=require('packcheck')
local open=io.open
local pack=open('ctc-full.pack','rb')
assert(pack);pack:close()
local png='\137PNG\13\10\26\10'
local engine={LoadPack=function(s)assert(s=='ctc-full.pack')end,
              LoadTextFile=function(s)assert(s=='lib/thccl/image/other/black.png');return png end}
check(engine)
local function fail()
    local ok,err=pcall(check,engine)
    assert(not ok and tostring(err):find('ctc-full.pack',1,true))
end
io.open=function()return nil end
fail()
io.open=function()
    return {seek=function()return 30 end,read=function(_,n)return n==4 and 'PK\3\4' or 'incomplete'end,close=function()end}
end
fail()
io.open=open
engine.LoadTextFile=function()return ''end;fail()
engine.LoadPack=function()return false end;fail()
print('PASS: pack missing, truncated, unreadable and good first texture')
