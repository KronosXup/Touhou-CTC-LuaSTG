-- Validate the translated script literals against both rendering paths.
package.path='src/?.lua;'..package.path
local language=require('language')
local W=require('world')
local pages=language.numerals and 22 or language.zh and 9 or 3
local expected=os.getenv('CTC_EXPECT_LOCALE')
if expected then assert(language.zh==(expected=='zh'),'unexpected language')end
local function check(row,alternate)
    for _,v in ipairs(row[1])do
        if v>=0 and v~=21 then assert((v>=12)==alternate)end
    end
end
if language.numerals then
    local menu=language.table('tth_menu').TEX_TEXT_CACHE
    local spell=language.table('tth_spell').TEX_TEXT_CACHE
    local function count(rows)
        local n=0
        for _,row in ipairs(rows)do
            for _,v in ipairs(row[1])do if v==21 then n=n+1 end end
        end
        return n
    end
    assert(language.files[22]=='art/zh/numerals.png')
    assert(count(menu)==40)
    assert(count(language.table('tth_ed').TEX_TEXT_CACHE)==10)
    local function mixed(text,expected)
        local list={}
        for c in text:gmatch('[%z\1-\127\194-\244][\128-\191]*')do
            list[#list+1]=language.glyph(c,16)
        end
        language.numerals.line(list,language.isHan)
        local n=0
        for _,entry in ipairs(list)do
            if entry[1]==21 then
                n=n+1
                assert(language.forms.dialogue[entry][1]==21)
            end
        end
        assert(n==expected,text)
    end
    mixed('共29张',2)
    mixed('保存失败  F5 重试',0)
    mixed('1P 观战 2P 回放',0)
    mixed('No.123',0)
    mixed('17:58',0)
    mixed('F12 还有10秒',2)
    mixed('魔理沙120%的实力',3)
    for j=501,538 do check(menu[j+1],false)end
    for j=641,678 do check(menu[j+1],true)end
    for j=707,1150 do check(menu[j+1],true)end
    for j=1151,#menu-1 do check(menu[j+1],false)end
    for _,row in ipairs(language.table('tth_ed').TEX_TEXT_CACHE)do check(row,false)end
    for tag,start in pairs{kouma=788,eiya=785,kaei=785,lotus=782,exph=619}do
        local rows=language.table('tth_'..tag).TEX_TEXT_CACHE
        for j=start,start+(tag=='exph' and 1 or 5)do check(rows[j+1],true)end
        for j=501,538 do check(rows[j+1],true)end
    end
    for _,card in ipairs(require('scc').cards or {})do check(card.bitmap,true)end
end
local tables=0
for _,name in ipairs{'menu','spell','kouma','eiya','kaei','lotus','exph','ed'}do
    local key='tth_'..name
    local cache=language.table(key).TEX_TEXT_CACHE
    assert(#cache==#require('compiled.'..key).TEX_TEXT_CACHE)
    for i,row in ipairs(cache)do
        for k=1,7 do assert(#row[k]==#row[1],key..'/'..i)end
        for _,page in ipairs(row[1])do
            assert(page==-1 or page>=0 and page<pages)
        end
    end
    tables=tables+1
end
if language.zh then
    local menu=language.table('tth_menu').TEX_TEXT_CACHE
    local spell=language.table('tth_spell').TEX_TEXT_CACHE
    for i=1,388 do
        local a,b=menu[763+i],spell[669+i]
        assert(b and #a[1]==#b[1],i)
        for j=1,3 do
            for k=1,#a[j]do assert(a[j][k]==b[j][k],i)end
        end
    end
    assert(#menu[1012][1]==#menu[1011][1]+3)
end
-- Every supported character must have an actual cell at each dialogue size.
if language.forms then
    local db=require('zh.font')
    local used={}
    local function slot(cell,w,h)
        local page,x,y,width,height=unpack(cell)
        assert(width==w and height==h and page>=0 and page<9)
        assert(x>=0 and x+w<=1024 and y>=0 and y+h<=1024)
        local key=table.concat({page,x,y},'/')
        assert(not used[key],key)
        used[key]=true
    end
    local n=0
    for ch,cell in pairs(db)do
        if ch~='_forms'then
            assert(language.glyph(ch,16)==cell,ch)
            slot(cell,20,21)
            slot(assert(language.forms.dialogue[cell],ch),18,19)
            slot(assert(language.forms.caption[cell],ch),16,16)
            n=n+1
        end
    end
    assert(n>1500)
    for code=32,126 do
        local cell=assert(language.inline[string.char(code)])
        slot(cell,cell[4],27)
        local dialogue=assert(language.forms.dialogue[cell])
        slot(dialogue,dialogue[4],24)
    end
    local languageTable=language.table('tth_menu').TEX_TEXT_CACHE
    local ct=languageTable[1160]
    for i=#ct[1]-8,#ct[1]do
        assert(ct[1][i]>=0 and ct[5][i]==27)
    end
    for i,ship in ipairs(language.ships)do
        local translated=require('zh.lines')['player/thc_marisa/'..i..'.dnh']
        local seen={}
        for _,cn in pairs(translated)do seen[cn]=true end
        for j=3,4 do assert(seen[ship[1]..'「'..ship[j]..'」'])end
    end
    local f=io.open('art/zh/stage_5.png','rb')
    if f then f:close();error('Stage 5 should use the original English heading')end
end
local files,lines,count=0,0,0
if language.zh then
    for path,entry in pairs(require('zh.lines'))do
        files=files+1
        for key,value in pairs(entry)do
            local translated=language.text({path=path},key)
            assert(translated==(language.zh and value or key),path)
            for ch in value:gmatch('[%z\1-\127\194-\244][\128-\191]*')do
                if ch:byte()>=128 then assert(require('zh.font')[ch],ch)end
            end
            lines=lines+1
        end
    end
    assert(files==43 and lines>=490)
else
    assert(not package.loaded['zh.lines'] and not package.loaded['zh.font'])
    assert(language.text({path='test'},'日本語')=='日本語')
end
for n=1,4 do
    local w=W.new{stage=-1,player=n,level=1,route=n-1}
    local actor=w.player
    assert(#w.stage.IMAGE_CL_FONT_SJIS16==pages)
    for _,skill in ipairs{actor.PLAYER_SPELL_NAME_FASTMOVE,actor.PLAYER_SPELL_NAME_SLOWMOVE}do
        if language.zh then
            local found=false
            for _,translated in pairs(require('zh.lines')[actor.path])do
                if skill==translated then found=true end
            end
            assert(found,skill)
        else
            assert(skill:match('^.+符「.+」$') and language.text(actor,skill)==skill,skill)
            for ch in skill:gmatch('[%z\1-\127\194-\244][\128-\191]*')do
                assert(language.glyph(ch,16)~=language.glyph('?',16),ch)
            end
        end
        count=count+1
    end
end
local w=W.new{stage=-1,route=2,level=1,player=3,testing={safe=true}}
for tick=1,8900 do
    w:step(32)
    if w.dialog and w.dialog.text then
        local line=w.dialog.text
        assert(line:find(language.zh and '春天' or '春だ',1,true),line)
        assert(line:find('\\c[BLUE]',1,true),line)
        print('PASS',language.zh and 'zh' or 'ja',tables,'tables',files,'scripts',lines,'translations',count,'player spells and 1C dialogue')
        return
    end
end
error('no 1C dialogue')
