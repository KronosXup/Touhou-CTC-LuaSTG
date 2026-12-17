// Short, overlapping sound effects for LuaSTG Evo on Linux and Windows. Music stays on
// Evo's streaming channel. Neither the audio callback nor the new thread
// calls into Lua. All decoding and allocation happen on the game thread.
#include <SDL.h>
#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#define CTC_EXPORT __declspec(dllexport)
#else
#define CTC_EXPORT
#endif

#define MAX_CLIPS 96
#define VOICES 48
#define TAIL 96
typedef struct { float *data; int frames; } Clip;
typedef struct { const Clip *clip; int pos,fade; float gain; } Voice;
typedef struct {
    SDL_AudioDeviceID device;
    SDL_AudioSpec spec;
    int count;
    Clip clips[MAX_CLIPS];
    Voice voices[VOICES];
} Mixer;

static void mix(void *opaque, Uint8 *out, int length)
{
    Mixer *m = opaque;
    float *dst=(float *)out;
    const int frames=length/(2*(int)sizeof(float));
    memset(dst,0,(size_t)length);
    for (int i=0;i<VOICES;i++) {
        Voice *v=&m->voices[i];
        if (!v->clip) continue;
        int n=SDL_min(v->clip->frames-v->pos,frames);
        if (v->fade>0) n=SDL_min(n,v->fade);
        const float *src=v->clip->data+2*v->pos;
        const int tail=v->fade;
        for (int j=0;j<n;j++) {
            const float gain=tail?v->gain*(float)(tail-j)/TAIL:v->gain;
            dst[j*2]+=src[j*2]*gain;
            dst[j*2+1]+=src[j*2+1]*gain;
        }
        v->pos+=n;
        if (tail) v->fade-=n;
        if (v->pos>=v->clip->frames || (tail && v->fade<=0)) v->clip=NULL;
    }
    // Leave headroom for the music stream. Only compress very loud peaks.
    for (int i=0;i<frames*2;i++) {
        const float level=fabsf(dst[i]);
        if (level>.54f) {
            const float delta=level-.54f;
            dst[i]=copysignf(.54f+.13f*delta/(.13f+delta),dst[i]);
        }
    }
}
CTC_EXPORT Mixer *ctc_sfx_open(void)
{
    Mixer *m=calloc(1,sizeof *m);
    if (!m) return NULL;
    if (SDL_InitSubSystem(SDL_INIT_AUDIO)!=0) { free(m);return NULL; }
    SDL_AudioSpec want={0};
    want.freq=48000;want.format=AUDIO_F32SYS;want.channels=2;want.samples=256;
    want.callback=mix;want.userdata=m;
    m->device=SDL_OpenAudioDevice(NULL,0,&want,&m->spec,0);
    if (!m->device) { SDL_QuitSubSystem(SDL_INIT_AUDIO);free(m);return NULL; }
    SDL_PauseAudioDevice(m->device,0);
    return m;
}
CTC_EXPORT int ctc_sfx_add(Mixer *m,const void *bytes,int len)
{
    if (!m || m->count>=MAX_CLIPS || !bytes || len<=0 || len>16*1024*1024) return -1;
    SDL_AudioSpec src;
    Uint8 *raw=NULL;
    Uint32 size=0;
    SDL_RWops *rw=SDL_RWFromConstMem(bytes,len);
    if (!rw || !SDL_LoadWAV_RW(rw,1,&src,&raw,&size)) return -1;
    SDL_AudioCVT cvt;
    int result=SDL_BuildAudioCVT(&cvt,src.format,src.channels,src.freq,AUDIO_F32SYS,2,m->spec.freq);
    if (result<0 || !size || size>16*1024*1024u || cvt.len_mult<=0 ||
        (uint64_t)size*(uint32_t)cvt.len_mult>64000000u) {
        SDL_FreeWAV(raw);return -1;
    }
    cvt.buf=malloc((size_t)size*(size_t)cvt.len_mult);
    if (!cvt.buf) { SDL_FreeWAV(raw);return -1; }
    memcpy(cvt.buf,raw,size);SDL_FreeWAV(raw);
    cvt.len=(int)size;
    if (!result) cvt.len_cvt=cvt.len;
    else if (SDL_ConvertAudio(&cvt)<0) { free(cvt.buf);return -1; }
    if (cvt.len_cvt<8) { free(cvt.buf);return -1; }
    int index=m->count++;
    m->clips[index].data=(float*)cvt.buf;
    m->clips[index].frames=cvt.len_cvt/8;
    return index;
}
CTC_EXPORT int ctc_sfx_play(Mixer *m,int clip,float gain)
{
    if (!m || clip<0 || clip>=m->count ||
        SDL_GetAudioDeviceStatus(m->device)!=SDL_AUDIO_PLAYING) return 0;
    SDL_LockAudioDevice(m->device);
    Voice *slot=NULL,*old=NULL;
    for (int i=0;i<VOICES;i++) {
        Voice *v=m->voices+i;
        if (!v->clip) { if (!slot) slot=v;continue; }
        if (v->clip==m->clips+clip && !v->fade) v->fade=TAIL;
        if (!old || v->pos>old->pos) old=v;
    }
    if (!slot) slot=old;
    *slot=(Voice){m->clips+clip,0,0,gain};
    SDL_UnlockAudioDevice(m->device);
    return 1;
}
CTC_EXPORT void ctc_sfx_silence(Mixer *m)
{
    if (!m) return;
    SDL_LockAudioDevice(m->device);
    for(int i=0;i<VOICES;i++) if (m->voices[i].clip) m->voices[i].fade=TAIL;
    SDL_UnlockAudioDevice(m->device);
}
CTC_EXPORT int ctc_sfx_size(Mixer *m){return m?m->spec.samples:0;}
CTC_EXPORT void ctc_sfx_close(Mixer *m)
{
    if (!m) return;
    SDL_CloseAudioDevice(m->device);
    for(int i=0;i<m->count;i++) free(m->clips[i].data);
    SDL_QuitSubSystem(SDL_INIT_AUDIO);
    free(m);
}
