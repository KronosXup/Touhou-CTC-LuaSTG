-- The reference rows were observed inside 2.01. Only the ED presentation
-- following the original branch selection was bypassed for this probe.
package.path='src/?.lua;'..package.path
local W=require('world')
local w=W.new{stage=-1,level=1,player=1,route=0,storage={}}
local s=w.stage
local function nothing()end
s.EndingInitialize=nothing
s.EndingMainTask=nothing
local function record(route,good)
    s:SetCommonDataEx(s.CL_CDNS_RESULT,s.CL_CD_STAGE_SCENARIO,route)
    s:SetClearHistoryFinal(6,good)
    s:Ending(good)
    local routes=0
    for k=0,3 do
        if s:GetClearHistory({},{k},{6},{},0,0,0)>0 then routes=routes+1 end
    end
    return routes,s:GetClearHistory({},{},{6},{},0,0,0),s.m_nEndingID
end
local rows={{0,0,0,0,0},{0,1,1,1,1},{0,1,1,2,1},{1,1,2,3,2},{1,1,2,4,2},
    {2,1,3,5,1},{3,1,4,6,1},{3,1,4,7,2},{1,1,4,8,1},{2,0,4,8,0}}
for i,row in ipairs(rows)do
    local distinct,total,id=record(row[1],row[2]==1)
    assert(distinct==row[3]and total==row[4]and id==row[5],table.concat({i,distinct,total,id},'/'))
end
-- Neither practice nor a continued run adds another valid route.
s:SetCommonDataEx(s.CL_CDNS_RESULT,s.CL_CD_HISTORY_CLEAR,{})
record(0,true)
w.continued=true
local n,t,id=record(1,true)
assert(n==1 and t==1 and id==1)
w.continued=false;s.m_bStagePractice=true
n,t=record(1,true)
assert(n==1 and t==1)
-- A fresh in-memory session can see only the current clear.
for route=0,3 do
    w=W.new{stage=-1,level=1,player=2,route=route,storage={}}
    s=w.stage;s.EndingInitialize=nothing;s.EndingMainTask=nothing
    n,t,id=record(route,true)
    assert(n==1 and t==1 and id==1)
end
print('PASS: 10 recorded 2.01 ending branches, continue, practice, four fresh histories')
