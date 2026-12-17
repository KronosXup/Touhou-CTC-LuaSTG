-- A partial extraction otherwise fails much later on the first texture.
local name='ctc-full.pack'
local first='lib/thccl/image/other/black.png'
local zh=require('language').zh
local help=zh and '请确认构建完成，程序和资源包位于同一文件夹。' or 'ビルドを確認し、実行ファイルと同じ場所に配置してください。'
local function mount(L)
    local f=io.open(name,'rb')
    if not f then error(name..(zh and ' 无法读取' or ' を読み込めません')..'\n'..help,0)end
    local size=f:seek('end')
    local valid=false
    if size and size>=22 then
        f:seek('set',0)
        local prefix=f:read(4)
        f:seek('set',math.max(0,size-65557))
        local tail=f:read('*a')
        valid=prefix=='PK\3\4' and tail and tail:find('PK\5\6',1,true)
    end
    f:close()
    if not valid then error(name..(zh and ' 格式有误' or ' の形式が正しくありません')..'\n'..help,0)end
    local ok,result=pcall(L.LoadPack,name)
    if not ok or result==false then
        print('CTC resource mount error',result)
        error(name..(zh and ' 无法加载' or ' を開けません')..'\n'..help,0)
    end
    local read,asset=pcall(L.LoadTextFile,first)
    if not read or type(asset)~='string'or asset:sub(1,8)~='\137PNG\13\10\26\10' then
        error(name..(zh and ' 中的基础图像读取失败' or ' の画像を読み込めません')..'',0)
    end
    print('CTC resource pack ready',size)
end
return mount
