-- Derive the practice list from the build under test.
package.path='src/?.lua;'..package.path
local u=require('session').new{}
local s=u.world.stage
local seen=0
for _,stage in ipairs(require('spellmenu').build(s,u.storage))do
    for id=stage.first,stage.stop-1 do
        print(id,s.SPELL_PRACTICE_LEVEL_LIST[id+1],stage.route)
        seen=seen+1
    end
end
assert(seen==388)
u:close()
