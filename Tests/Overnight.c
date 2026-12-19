#include "../Nocturne/Tide.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>

// Run the full sample count with the screen, speaker and real-time clock bypassed.
int main(void) {
    Tide *d=tideCreate();
    tideSet(d,.85,0,.14,.60,.30,.82);
    float l[4410],r[4410];
    double sum=0,peak=0;
    for(int i=0;i<288000;i++) {
        float x=fmaxf(0,(i-279000)/9000.f);
        tideWake(d,x*x*(3-2*x));
        float s=fminf(1,i/18000.f);
        tideGuide(d,s*s*(3-2*s),0);
        tideRender(d,l,r,4410);
        for(int j=0;j<4410;j++) {
            assert(isfinite(l[j]) && isfinite(r[j]));
            peak=fmax(peak,fmax(fabs(l[j]),fabs(r[j])));
            sum+=l[j]*l[j]+r[j]*r[j];
        }
        if((i+1)%600==0) {
            double rms=sqrt(sum/(2.*600*4410));
            assert(rms>.001 && peak<.95);
            if ((i+1)%36000==0 || i>279000) {
                printf("minute %d RMS %.5f peak %.5f\n",(i+1)/600,rms,peak);
                fflush(stdout);
            }
            sum=peak=0;
        }
    }
    tideDestroy(d);
}
