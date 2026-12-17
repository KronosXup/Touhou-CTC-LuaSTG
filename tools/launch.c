// Resolve relative scripts, assets, and the save folder next to this executable.
#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
static int fail(const char *what)
{
    int error=errno;
    char message[1200];
    snprintf(message,sizeof message,"Touhou CTC Modern\n%s\n%s",what,strerror(error));
    fprintf(stderr,"%s\n",message);
    if (!isatty(STDERR_FILENO) && !access("/usr/bin/kdialog",X_OK))
        execl("/usr/bin/kdialog","kdialog","--error",message,(char*)0);
    return 1;
}
int main(int argc,char **argv)
{
    (void)argc;
    char path[PATH_MAX+1];
    ssize_t n=readlink("/proc/self/exe",path,PATH_MAX);
    if(n<0)return fail("/proc/self/exe");
    if(n==PATH_MAX){errno=ENAMETOOLONG;return fail("/proc/self/exe");}
    path[n]=0;
    char *end=strrchr(path,'/');
    if(!end){errno=EINVAL;return fail(path);}
    *end=0;
    if(chdir(path))return fail(path);
    const char *files[]={"launch","src/main.lua","src/bridge.lua","src/world.lua","src/compiled/packages.lua",
       "art/labels.png","art/reward.png","ctc-full.pack",NULL};
    for(int i=0;files[i];++i)if(access(files[i],R_OK))return fail(files[i]);
    if(mkdir("save",0700)&&errno!=EEXIST)return fail("save");
    /* Match the .desktop file on both Wayland and X11. */
    setenv("SDL_VIDEO_WAYLAND_WMCLASS","ctc-full-replica",1);
    setenv("SDL_VIDEO_X11_WMCLASS","ctc-full-replica",1);
    execv("./runtime/LuaSTG",argv);
    return fail("./runtime/LuaSTG");
}
