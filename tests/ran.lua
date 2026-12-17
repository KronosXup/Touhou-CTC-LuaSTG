-- Last Word 382 can time out as the fourth barrier creates its shadows.
-- Keep the real 2.01 tasks and vary the attack, including short shifts.
package.path='src/?.lua;'..package.path
local W=require('world')
local level=W.new({}).stage.SPELL_PRACTICE_LEVEL_LIST[382]
local function run(ship,keys,seed)
    local w=W.new{stage=7,level=level,route=0,player=ship,spell=381,seed=seed,testing={safe=true}}
    local stage=w.stage
    local boss,hold,closing
    for tick=1,7000 do
        if tick%17==0 or tick==2 or tick==3 then
            stage:BackGround();stage:DrawBottomObject()
            for _,e in ipairs(w.enemies)do
                if e.BackGround then e:BackGround()end
                if e.DrawLoop then e:DrawLoop()end
            end
            w.player:DrawLoop()
            for _,b in ipairs(w.shots)do
                if b.script and b.DrawLoop then b:DrawLoop()end
            end
            stage:DrawTopObject()
        end
        w:step(keys==-1 and (tick%113<25 and 48 or 32) or keys)
        local b=w.boss
        if b then
            boss=b
            if b.postEnd and not hold then hold=w.tick;closing=b.postEnd end
        elseif hold then
            assert(boss.final and w.tick==closing and closing-hold==25)
            assert(#w.shots==0 and not w.lookup[boss.id])
            return
        end
    end
    error('Ran never released the boss slot')
end
if arg[1] then
    run(tonumber(arg[1]),tonumber(arg[2]),tonumber(arg[3]))
else
    for _,k in ipairs{32,0,48,-1}do run(2,k,897201)end
end
print('PASS: Ran shadow order, phase transition and final release')
