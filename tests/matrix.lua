-- Replay sample points from every entry in the shipped practice table through OpenGL.
local M={}
local index=tonumber(os.getenv('CTC_TEST_FIRST'))or 0
local latest=tonumber(os.getenv('CTC_TEST_LAST'))or 387
local frames={230,342,716,1140,1721,2520}
local part=1
local frame
function M.options(o)
    o.testing={safe=true};o.path=nil;o.seed=45917
    o.stage=7;o.spell=index;o.level=1
    if os.getenv('CTC_TEST_MUTE')then o.audio=nil end
end
function M.step(s)
    if index>latest then return true end
    if part==1 then
        s.player=index%4+1
        s:enter({stage=7,level=s.world.stage.SPELL_PRACTICE_LEVEL_LIST[index+1],spell=index})
        print('CTC begin card',index)
    end
    frame=frames[part]
    while s.world.tick<frame do
        s:advance(0,1)
        if s.scene~='play'then error('Unexpected scene on card '..index)end
    end
    return false
end
function M.rendered(s)
    if index>latest then return end
    print('CTC rendered',index,frame,#s.world.shots,#s.world.objects)
    part=part+1
    if part>#frames then part=1;index=index+1 end
end
return M
