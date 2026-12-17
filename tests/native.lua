if os.getenv('CTC_TEST_MATRIX')then return require('tests.matrix')end
-- Drive the actual Evo renderer with synthetic masks on an isolated display.
local M={}
local dir=assert(os.getenv('CTC_TEST_DIR'))
local frames,keys={},{}
local at,n=1,0
local function param(k,def)return tonumber(os.getenv('CTC_TEST_'..k))or def end
function M.options(o)
    for v in os.getenv('CTC_TEST_FRAMES'):gmatch('%d+')do frames[#frames+1]=tonumber(v)end
    for start,key,duration in (os.getenv('CTC_TEST_INPUT')or''):gmatch('(%d+):(%d+):(%d+)')do
        for i=tonumber(start),tonumber(start)+tonumber(duration)-1 do keys[i]=tonumber(key)end
    end
    o.testing={safe=not os.getenv('CTC_TEST_RISK')}
    o.path=nil
    o.seed=param('SEED',897201)
    o.stage=param('STAGE')
    o.title=os.getenv('CTC_TEST_STAGE')=='menu'
    o.player=param('PLAYER')
    o.route=param('ROUTE',0);o.level=param('LEVEL',1);o.spell=param('SPELL',2)
    if os.getenv('CTC_TEST_MUTE')then o.audio=nil end
end
function M.step(s)
    if not frames[at]then return true end
    local mask=param('KEY',0)
    repeat
        n=n+1
        s:advance(keys[n] or mask,1)
        if s.exit then return true end
    until n>=frames[at]
    return false
end
function M.rendered(s)
    if frames[at]and n>=frames[at]then
        local w=s.world
        lstg.Snapshot(dir..'/'..n..'.png')
        print('CTC captured',n,s.scene,s.cursor,w and w.tick,w and #w.shots,w and #w.enemies,w and #w.objects)
        at=at+1
    end
end
return M
