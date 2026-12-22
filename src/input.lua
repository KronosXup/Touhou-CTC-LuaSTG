local Key=require('keys')
local L,K=lstg,lstg.Input.Keyboard
local mask={}
local function bind(n,...)
    for i=1,select('#',...)do
        local code=select(i,...)
        if code then mask[code]=n end
    end
end
bind(Key.LEFT,K.Left);bind(Key.RIGHT,K.Right)
bind(Key.UP,K.Up);bind(Key.DOWN,K.Down)
bind(Key.SLOW,K.LeftShift,K.RightShift)
bind(Key.SHOT,K.Z,K.Enter,K.NumPadEnter)
bind(Key.BOMB,K.X);bind(Key.USER,K.C)
bind(Key.SKIP,K.LeftControl,K.RightControl)
bind(Key.PAUSE,K.Escape,K.P,K.Space)
bind(Key.RETRY,K.R);bind(Key.QUIT,K.Q)
bind(Key.WINDOW,K.F);bind(Key.FULLSCREEN,K.F11)
local M={}
-- SDL text input is off, but Microsoft Pinyin can still consume Z/X/C
-- on Win11. Detach the IME only from the game thread's active window.
local win=jit and jit.os=='Windows'
local user,imm,waiting
if win then
    local ok,err=pcall(function()
        local ffi=require('ffi')
        ffi.cdef[[
            void* __stdcall GetActiveWindow(void);
            void* __stdcall ImmAssociateContext(void*,void*);
        ]]
        user=ffi.load('user32')
        imm=ffi.load('imm32')
    end)
    if not ok then print('CTC window input unavailable',err)end
end
function M.focus()
    if not imm then return end
    local window=user.GetActiveWindow()
    waiting=window==nil
    if not waiting then
        imm.ImmAssociateContext(window,nil)
        print('CTC game window IME detached')
    end
end
local previous=0
function M.reset()previous=0 end
function M.sample(reference,fine,wholeStep)
    if waiting then M.focus()end
    local keys=0
    for code,flag in pairs(mask)do if K.GetKeyState(code)then keys=bit.bor(keys,flag)end end
    -- A complete press and release can arrive in the same SDL event batch.
    local key=L.GetLastKey and mask[L.GetLastKey()]
    local output=keys
    if key and bit.band(previous,key)==0 and (not reference or key>Key.GAMEPLAY)
        and not ((fine or wholeStep) and key<=Key.SLOW) then
        output=bit.bor(output,key)
    end
    previous=keys
    if not fine then return output end
    local raw=bit.band(keys,Key.DIRECTIONS)
    if K.GetKeyState(K.LeftShift)then raw=raw+16 end
    if K.GetKeyState(K.RightShift)then raw=raw+32 end
    return output,raw
end
return M
