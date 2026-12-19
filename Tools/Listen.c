// Stereo 16-bit PCM at 44100 Hz. Modes: opening, arc, morning.
#include "../Nocturne/Tide.h"
#include <stdio.h>
#include <math.h>
#include <string.h>
static float ease(float x) {
    x=fmaxf(0,fminf(1,x));
    return x*x*(3-2*x);
}
int main(int argc, char **argv) {
    int morning=argc>1&&!strcmp(argv[1],"morning");
    int arc=argc>1&&!strcmp(argv[1],"arc");
    int length=morning?20:(arc?120:60);
    Tide *d=tideCreate();
    tideSet(d,.85,0,.14,.60,.30,.82);
    for(int j=0;j<length*100;j++){
        float t=j*.01f;
        float depth=ease(t/(arc?70:1800));
        tideGuide(d,depth,depth*.45f);
        if(morning) tideWake(d,ease((t-1)/16));
        float l[441],r[441]; short b[882];
        tideRender(d,l,r,441);
        for(int k=0;k<441;k++){
            float gain=32767*ease((length-t-k/44100.f)/(morning?0.35:3));
            b[k*2]=gain*l[k]; b[k*2+1]=gain*r[k];
        }
        fwrite(b,sizeof(b),1,stdout);
    }
    tideDestroy(d);
}
