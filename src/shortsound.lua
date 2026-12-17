-- Load existing PCM assets through Evo's archive reader, keeping sound
-- effect playback on short blocks. Fall back to Evo when SDL2 is absent.
local F={clips={}}
local L=lstg
local ffi,lib,bus
local function open()
    ffi=require('ffi')
    ffi.cdef[[
        typedef struct CTC_Mixer CTC_Mixer;
        CTC_Mixer *ctc_sfx_open(void);
        int ctc_sfx_add(CTC_Mixer*,const void*,int);
        int ctc_sfx_play(CTC_Mixer*,int,float);
        void ctc_sfx_silence(CTC_Mixer*);
        int ctc_sfx_size(CTC_Mixer*);
        void ctc_sfx_close(CTC_Mixer*);
    ]]
    lib=ffi.load(ffi.os=='Windows' and './runtime/ctc-sfx.dll' or './runtime/libctc-sfx.so')
    local p=lib.ctc_sfx_open()
    if p==nil then return end
    bus=ffi.gc(p,function(ptr)lib.ctc_sfx_close(ptr)end)
    print('CTC SFX 48000 Hz / '..lib.ctc_sfx_size(bus)..' samples')
end
function F.init()
    if bus or os.getenv('CTC_SFX')=='evo' or os.getenv('SDL_AUDIODRIVER')=='disk' then return end
    local ok,err=pcall(open)
    if not ok then print('CTC audio fallback: '..tostring(err)) end
end
function F.load(key,file)
    if not bus then return false end
    if F.clips[key]~=nil then return F.clips[key]>=0 end
    local ok,data=pcall(L.LoadTextFile,file)
    local id=-1
    if ok and type(data)=='string' and data:sub(1,4)=='RIFF' then id=lib.ctc_sfx_add(bus,data,#data) end
    F.clips[key]=id
    return id>=0
end
function F.play(key,gain)
    local id=F.clips[key]
    return bus~=nil and id~=nil and id>=0 and lib.ctc_sfx_play(bus,id,gain)~=0
end
function F.silence()if bus then lib.ctc_sfx_silence(bus)end end
function F.close()
    if bus then
        lib.ctc_sfx_close(ffi.gc(bus,nil));bus=nil
    end
    F.clips={}
end
return F
