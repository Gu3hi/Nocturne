#include "Tide.h"
#include <math.h>
#include <stdatomic.h>
#include <stdlib.h>

#define rate 44100
#define tableSize 4096
#define voices 18
#define params 9

typedef struct { float rain, surf, wind, floor, dc; } Air;
typedef struct { float line[8192], damp; unsigned count, cursor; } Room;
struct Tide {
    _Atomic(float) goal[params], phaseForDisplay, power;
    float gain[7], sine[tableSize+1];
    double phase[voices], step[voices], seconds, breath, drift, depth, pace;
    Air air[2];
    Room room[4];
    uint32_t seed;
};

Tide *tideCreate(void) {
    Tide *d = calloc(1, sizeof(Tide));
    if (!d) return NULL;
    atomic_init(&d->phaseForDisplay,0);
    atomic_init(&d->power,0);
    for (int i=0; i<params; i++) atomic_init(&d->goal[i],0);
    for (int i=0; i<=tableSize; i++) d->sine[i] = sin(2*M_PI*i/tableSize);
    // Open fifths underneath two overlapping, gently detuned upper registers.
    const double hz[] = {73.416, 110, 146.832, 146.55, 220, 220.41, 293.66, 292.84,
                         369.99, 370.63, 440, 441.19, 329.63, 246.94, 554.37, 659.26, 739.99, 880};
    for (int i=0;i<voices;i++) d->step[i] = hz[i]*tableSize/rate;
    unsigned lengths[] = {2579, 3547, 4783, 6679};
    for(int j=0;j<4;j++) d->room[j].count=lengths[j];
    d->seed = 935171;
    return d;
}
float tidePower(Tide *d) { return atomic_load_explicit(&d->power,memory_order_relaxed); }
float tideBreath(Tide *d) { return atomic_load_explicit(&d->phaseForDisplay,memory_order_relaxed); }
void tideDestroy(Tide *d) { free(d); }
void tideSet(Tide *d, float sea, float rain, float wind, float pad, float night, float morning) {
    const float targets[] = {sea, rain, wind, pad, night, morning};
    for (int i=0;i<6;i++) atomic_store_explicit(&d->goal[i],targets[i],memory_order_relaxed);
}
void tideWake(Tide *d, float fraction) { atomic_store_explicit(&d->goal[6], fraction, memory_order_relaxed); }
void tideGuide(Tide *d, float depth, float pace) {
    atomic_store_explicit(&d->goal[7],depth,memory_order_relaxed);
    atomic_store_explicit(&d->goal[8],pace,memory_order_relaxed);
}

static inline float texture(Tide *d, Air *a, float sea, float rain, float wind) {
    uint32_t x=d->seed;
    x ^= x << 13; x ^= x >> 17; x ^= x << 5;
    d->seed = x;
    float v=(float)(int32_t)x / 2147483648.f;
    a->rain += .22f*(v-a->rain);
    a->surf += .066f*(a->rain-a->surf);
    a->wind += .025f*(a->surf-a->wind);
    a->floor += .011f*(a->wind-a->floor);
    a->dc += .0045f*(a->floor-a->dc);
    return rain*(.11f*a->rain+.29f*a->surf)
         + sea*(.24f*a->surf+.51f*a->wind+.59f*a->floor)
         + wind*(1.7f*a->floor-a->dc);
}

static inline float wave(Tide *d, int i, double step) {
    double p = d->phase[i] + step;
    if (p >= tableSize) p -= tableSize;
    d->phase[i] = p;
    int k = (int)p;
    return d->sine[k] + (float)(p-k)*(d->sine[k+1]-d->sine[k]);
}

static inline float diffuse(Room *r,float input) {
    float delay=r->line[r->cursor];
    r->damp += .16f*(delay-r->damp);
    r->line[r->cursor]=input+.72f*r->damp;
    if (++r->cursor==r->count) r->cursor=0;
    return delay;
}

void tideRender(Tide *d, float *left, float *right, uint32_t frames) {
    float goal[params];
    double energy=0;
    for (int i=0;i<params;i++) goal[i] = atomic_load_explicit(&d->goal[i],memory_order_relaxed);
    for (int start=0; start<frames; start+=128) {
        int n = (int)frames-start;
        if (n>128) n=128;
        double t=d->seconds, dt=(double)n/rate;
        d->seconds+=dt;
        // Smooth over tens of seconds, even on abrupt sensor updates.
        d->depth+=(goal[7]-d->depth)*dt/28;
        d->pace+=(goal[8]-d->pace)*dt/38;
        float dawn=d->gain[6];
        double depth=d->depth*(1-dawn);
        double period=7.8+4.8*depth+2.4*d->pace*(1-dawn)-1.4*dawn;
        d->breath+=dt*2*M_PI/period;
        d->drift+=dt*(1-.53*depth-.16*d->pace*(1-dawn));
        double u=d->drift;
        double cycle=d->breath+.22*sin(.07*u);
        float swell=-cos(cycle);
        atomic_store_explicit(&d->phaseForDisplay,(float)fmod(cycle/M_PI,2),memory_order_relaxed);
        float sea=.53+.14*swell+.05*sin(.18*u);
        float breeze=.69+.11*sin(.207*u+sin(.047*u))+.055*swell;
        float air=.56+.17*depth+.15*dawn;
        float bloom=1+(.19-.15*depth)*swell;
        float light=(1-depth)*(1-depth);
        float fade=1-exp(-t/3.1);
        float gain[voices], step[voices];
        // Soft overlapping phrases rather than repeated attacks. Shrink the
        // voicing from a wide, slowly shifting chord to a quiet, low interval.
        const float weights[] = {.072,.029,.081,.052,.058,.045,.175,.115,
                                 .127,.085,.074,.069,.071,.049,.044,.040,.037,.034};
        for (int j=0;j<voices;j++) {
            double arch=.5+.5*cos((.139+.011*(j/2))*u+1.72*(j/2)+.58*sin(.061*u+j));
            float motion = j<6 ? .72+.25*arch : .23+.72*arch;
            if(j==12 || j==13) motion*=arch*arch;
            if(j>=14) {
                double bell=.5+.5*sin(t*(.51+.024*j)+j*3.37);
                motion=bell*bell*bell;
            }
            float color=j<6 ? (1-.36*depth) : (j<14 ? light : dawn);
            gain[j]=weights[j]*motion*color;
            step[j]=d->step[j]*(1+(.0017+.001*(j>=6))*sin(u*(.39+.032*j)+j*1.263)
                                   +.0011*sin(.16*u+j*.73));
        }
        for (int k=start;k<start+n;k++) {
            float *g=d->gain;
            for (int j=0;j<7;j++) g[j]+=(goal[j]-g[j])*.000077f;
            float level=g[4]+(g[5]-g[4])*g[6];
            float odd=0,even=0;
            for (int j=0;j<voices;j++) {
                float voice=wave(d,j,step[j])*gain[j];
                if(j%2) odd+=voice; else even+=voice;
            }
            float a=odd+.56f*even,b=even+.56f*odd;
            float wetL=diffuse(&d->room[0],a)+diffuse(&d->room[1],b);
            float wetR=diffuse(&d->room[2],b)+diffuse(&d->room[3],a);
            float tone=(1.50f-.43f*dawn)*level*bloom*(g[3]*(1-.32f*dawn)+.48f*dawn);
            float bed=(g[4]+.16f*(level-g[4]))*air;
            float l=texture(d,&d->air[0],g[0]*sea,g[1]*(1+.06*swell),g[2]*breeze);
            float r=texture(d,&d->air[1],g[0]*sea,g[1]*(1+.06*swell),g[2]*breeze);
            float L=fade*(bed*(l+.25f*r)+tone*(.84f*a+.25f*wetL));
            float R=fade*(bed*(r+.25f*l)+tone*(.84f*b+.25f*wetR));
            left[k]=L/sqrtf(1+L*L);
            right[k]=R/sqrtf(1+R*R);
            energy+=left[k]*left[k]+right[k]*right[k];
        }
    }
    if (frames) {
        float previous=tidePower(d);
        float power=energy/(2.0*frames);
        float next=previous+(power-previous)*(1-exp(-(double)frames/(rate*1.5)));
        atomic_store_explicit(&d->power,next,memory_order_relaxed);
    }
}
