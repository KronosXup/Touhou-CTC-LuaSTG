-- A failed write must leave the last complete save intact.
-- The game uses relative UTF-8 names. Windows' C runtime rename cannot
-- replace an existing file, so commit in the same directory with Win32.
local M={}
if package.config:sub(1,1)~='\\' then
    local ffi=require('ffi')
    ffi.cdef[[int mkdir(const char*, unsigned int);]]
    function M.mkdir(path)ffi.C.mkdir(path,493)end
    function M.prepare()end -- the Linux launcher creates save/
    function M.commit(path)return os.rename(path..'.tmp',path)end
    return M
end
local ffi=require('ffi')
ffi.cdef[[
int __stdcall MultiByteToWideChar(unsigned int, unsigned long, const char*, int, unsigned short*, int);
int __stdcall MoveFileExW(const unsigned short*, const unsigned short*, unsigned long);
int __stdcall CreateDirectoryW(const unsigned short*, void*);
unsigned long __stdcall GetLastError(void);
]]
local win=ffi.load('kernel32')
local function wide(s)
    local n=win.MultiByteToWideChar(65001,8,s,-1,nil,0)
    if n==0 then error('Invalid UTF-8 path')end
    local buf=ffi.new('unsigned short[?]',n)
    assert(win.MultiByteToWideChar(65001,8,s,-1,buf,n)==n)
    return buf
end
function M.mkdir(path)
    if win.CreateDirectoryW(wide(path),nil)==0 then
        local code=win.GetLastError()
        if code~=183 then print('CTC save folder error',code)end
    end
end
function M.prepare()M.mkdir('save')end
function M.commit(path)
    if win.MoveFileExW(wide(path..'.tmp'),wide(path),1)==0 then
        return nil,'MoveFileExW: '..tonumber(win.GetLastError())
    end
    return true
end
return M
